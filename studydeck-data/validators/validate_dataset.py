#!/usr/bin/env python3
"""Offline StudyDeck contract and closed-world validators. No DB, Git or network writes."""
import argparse, collections, csv, hashlib, json, math, pathlib, re, subprocess, sys, unicodedata
from datetime import datetime, date
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError
from urllib.parse import urlparse
from uuid import UUID
from jsonschema import Draft202012Validator, FormatChecker
from referencing import Registry, Resource

BASE='https://schemas.studydeck.invalid/v1/'
ENTITY_ID_FIELDS={'curriculum/lesson_content':'lesson_id','vocabulary/vocabulary_sense':'sense_id','grammar/grammar_concept':'grammar_id','activities/learning_activity':'activity_id','assessment/assessment':'assessment_id','assessment/question_public':'question_id','assessment/answer_key_private':'question_id','assessment/rubric':'rubric_id','skills/reading':'reading_id','skills/listening':'listening_id','skills/writing':'writing_id','skills/speaking':'speaking_id','recommendation/lesson_features':'lesson_id','recommendation/interaction_event':'event_id','rag/knowledge_document':'document_id','rag/knowledge_chunk':'chunk_id','rag/citation':'citation_id','agent/study_plan':'plan_id','agent/learning_rule':'rule_id','agent/agent_scenario':'scenario_id','governance/content_source':'source_id','governance/content_license':'license_id','governance/content_review':'review_id','evaluation/recommendation_eval_case':'case_id','evaluation/rag_eval_case':'case_id','evaluation/agent_eval_case':'case_id'}
CATALOG={'courses':('course_id','course_catalog'),'levels':('level_id','level_catalog'),'units':('unit_id','unit_catalog'),'lessons':('lesson_id','lesson_outline_catalog'),'learning_objectives':('objective_id','learning_objective_catalog'),'knowledge_tags':('tag_id','knowledge_tag_catalog'),'assessment_blueprints':('assessment_id','assessment_blueprint_catalog')}
BLOCKED_SOURCES={'tid'}
HASH=lambda s: hashlib.sha256(s).hexdigest()
LATEST='1.0.0'
SENSITIVE=re.compile(r'(?im)-----BEGIN [A-Z ]*PRIVATE KEY-----|gh[pousr]_[a-z0-9]{30,}|github_pat_[a-z0-9_]{45,}|sk-(?:proj-)?[a-z0-9_-]{24,}|AKIA[A-Z0-9]{16}|eyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}|(?:api[_-]?key|password|secret)\s*[:=]\s*["\x27][^"\x27\r\n]{12,}["\x27]')
PRIVATE_FIELDS={'email','password','access_token','refresh_token','api_key','auth_token','phone','phone_number','full_name','home_address','date_of_birth','private_key','service_role_key','student_id_number'}
def read(p):
    def pairs(x):
        d=dict(x)
        if len(x)!=len(d):raise ValueError('duplicate JSON key')
        return d
    return json.loads(p.read_text(encoding='utf-8-sig'),object_pairs_hook=pairs,parse_constant=lambda x:(_ for _ in ()).throw(ValueError('non-finite '+x)))
def walk(v,path='$'):
    if isinstance(v,dict):
        for k,val in v.items():
            q=f'{path}.{k}'
            yield k,val,q
            yield from walk(val,q)
    elif isinstance(v,list):
        for i,val in enumerate(v):
            yield from walk(val,f'{path}[{i}]')
def sha(s):
    return HASH(s.encode('utf-8'))
RFC3339=re.compile(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$')
def strict_utc(s):
    return datetime.fromisoformat(s.replace('Z','+00:00'))
FM=FormatChecker()
@FM.checks('date-time',raises=(ValueError,TypeError))
def chk_dt(s):
    return not isinstance(s,str) or bool(RFC3339.fullmatch(s) and strict_utc(s).utcoffset() is not None)
@FM.checks('date',raises=ValueError)
def chk_date(s):
    return not isinstance(s,str) or bool(re.fullmatch(r'\d{4}-\d{2}-\d{2}',s) and date.fromisoformat(s))
@FM.checks('uri',raises=ValueError)
def chk_uri(s):
    if not isinstance(s,str):return True
    p=urlparse(s)
    return bool(p.scheme and p.hostname and not p.username and not p.password and not re.search(r'\s',s))
@FM.checks('uuid',raises=ValueError)
def chk_uuid(s):
    return not isinstance(s,str) or str(UUID(s))==s
def record_checksum(d):
    shadow={**d,'metadata':{k:v for k,v in d['metadata'].items() if k!='checksum'}}
    return sha(json.dumps(shadow,ensure_ascii=False,sort_keys=True,separators=(',',':'),allow_nan=False))
def flatten_errors(h):
    if not h.context:return [h]
    return [n for a in h.context for n in flatten_errors(a)]
def messages(errs):
    return list(dict.fromkeys(errs))
class Engine:
    def __init__(self,root):
        self.root=pathlib.Path(root)
        self.sch={}
        rr=[]
        for p in sorted((self.root/'schemas').rglob('*.schema.json')):
            n=p.relative_to(self.root/'schemas').as_posix().removesuffix('.schema.json')
            s=read(p)
            if s['$id']!=BASE+n+'.schema.json':raise ValueError(n)
            Draft202012Validator.check_schema(s)
            self.sch[n]=s
            rr.append((s['$id'],Resource.from_contents(s)))
        self.registry=Registry().with_resources(rr)
        for name,s in self.sch.items():
            for k,val,_ in walk(s):
                if k=='$ref':
                    if not val.startswith(BASE) or val.removeprefix(BASE).removesuffix('.schema.json') not in self.sch:raise ValueError('unresolved $ref '+val)
        self.cat={};self.catalog_ids={}
        for f,(key,_) in CATALOG.items():
            rows=read(self.root/f'curriculum/{f}.json')
            idx={x[key]:x for x in rows}
            if len(idx)!=len(rows):raise ValueError('duplicate '+f)
            self.cat[f]=idx;self.catalog_ids.update(idx)
        self.catalog_ids.update({a['activity_id']:a for l in self.cat['lessons'].values() for a in l['activities']})
        with (self.root/'research/SOURCE_REGISTRY.csv').open(encoding='utf-8-sig',newline='') as f:
            self.source_registry={r['source_id']:r['status'] for r in csv.DictReader(f)}
        self.source_registry['studydeck_original']='APPROVED_SOURCE'
    def structural(self,name,obj):
        v=Draft202012Validator(self.sch[name],registry=self.registry,format_checker=FM)
        es=sorted(v.iter_errors(obj),key=lambda e:(list(map(str,e.absolute_path)),str(e.validator)))
        return ['SCHEMA:'+('.'.join(map(str,e.absolute_path)) or '$')+':'+e.message for e in es[:12]]
    def semantic(self,n,d,ctx,mode='fixture'):
        E=[]
        def err(c,x):E.append(c+':'+str(x))
        def known(arr,idx,code='BAD_REFERENCE'):
            for x in arr:
                if x not in idx:err(code,x)
        def unique(a,code='DUPLICATE_ID'):
            if len(set(a))!=len(a):err(code,a)
        for k,v,p in walk(d):
            if k in PRIVATE_FIELDS and mode in ('fixture','repository'):err('SENSITIVE_FIELD',p)
            if k=='user_id' and isinstance(v,str) and mode in ('fixture','repository') and not v.startswith('user.synthetic.'):err('REAL_USER_ID',p)
            if isinstance(v,str) and SENSITIVE.search(v):err('SECRET_PATTERN',p)
            if isinstance(v,str) and re.search(r'https?://(?:www\.)?theieltsdictionary\.com(?:[/?:]|$)',v,re.I):err('BLOCKED_SOURCE',p)
            if k in ('source_id','reference_source','authorship_source') and isinstance(v,str):known([v],self.source_registry,'UNKNOWN_SOURCE')
            if k in ('source_id','reference_source','authorship_source') and v in BLOCKED_SOURCES:err('BLOCKED_SOURCE',p)
            if k=='source_ids' and isinstance(v,list):
                known(v,self.source_registry,'UNKNOWN_SOURCE')
                if set(v)&BLOCKED_SOURCES:err('BLOCKED_SOURCE',p)
        def refs(rr):
            for s in rr:
                sid=s['source_id'];op=s['usage'];status=self.source_registry.get(sid)
                if op=='ORIGINAL' and sid!='studydeck_original':err('SOURCE_SCOPE',sid)
                if op in ('ASSET','ADAPTED') and status!='APPROVED_SOURCE':err('SOURCE_SCOPE',sid)
                if op in ('ASSET','ADAPTED') and sid=='cefrj_wordlist' and mode in ('production','repository'):err('CEFRJ_STAGING_ONLY',sid)
                if op in ('ASSET','ADAPTED') and mode=='production':
                    license=ctx.get('governance/content_license',{}).get(s['license_id'])
                    if not license or license['decision']!='ALLOWED' or license.get('revoked_at') or 'APPLICATION' not in license['allowed_surfaces']:err('LICENSE_GATE',s['license_id'])
        if isinstance(d,dict) and 'metadata' in d:
            m=d['metadata'];rr=d['source_references']
            refs(rr)
            if record_checksum(d)!=m['checksum']:err('RECORD_CHECKSUM',m['id'])
            if set(m['source_ids'])!={s['source_id'] for s in rr}:err('SOURCE_PARITY',m['id'])
            if not any(s['license_id']==m['license_id'] and s['usage'] in ('ORIGINAL','ASSET','ADAPTED') for s in rr):err('LICENSE_SCOPE',m['license_id'])
            if strict_utc(m['created_at'])>strict_utc(m['updated_at']):err('TIME_ORDER',m['id'])
            if m['reviewed_at'] and strict_utc(m['reviewed_at'])<strict_utc(m['created_at']):err('TIME_ORDER',m['id'])
            k=ENTITY_ID_FIELDS.get(n)
            if k and d[k]!=m['external_id']:err('EXTERNAL_ID',d[k])
            if mode=='production':
                if not m['is_active'] or m['review_status']!='APPROVED' or m['content_origin'] in ('SYNTHETIC_TEST','REFERENCE_ONLY'):err('RELEASE_GATE',m['id'])
                license=ctx.get('governance/content_license',{}).get(m['license_id'])
                surface='RAG' if n.startswith('rag/') else 'APPLICATION'
                if not license or license['decision']!='ALLOWED' or surface not in license['allowed_surfaces'] or license.get('revoked_at'):err('LICENSE_GATE',m['license_id'])
                row=ctx.get('governance/content_review',{}).get(m.get('review_evidence_id'))
                if (not row or row['review_type']!='PRODUCTION_RELEASE' or row['decision']!='APPROVED' or row['record_id']!=m['external_id'] or row['content_version']!=m['content_version'] or row['reviewer_id']!=m['reviewer_id']):err('REVIEW_EVIDENCE',m['id'])
        # Each non-baseline public record resolves its declared catalogue IDs.
        if not isinstance(d,dict):return messages(E)
        for k,idx in [('lesson_id','lessons'),('unit_id','units'),('course_id','courses'),('level_id','levels'),('current_level','levels')]:
            if d.get(k) is not None:known([d[k]],self.cat[idx])
        for k,idx in [('lesson_ids','lessons'),('lesson_references','lessons'),('completed_lessons','lessons'),('prerequisite_ids','lessons'),('objective_ids','learning_objectives'),('learning_objective_ids','learning_objectives'),('related_lesson_ids','lessons'),('knowledge_tags','knowledge_tags'),('related_knowledge_tags','knowledge_tags'),('topic_ids','knowledge_tags')]:
            if k in d and isinstance(d[k],list) and not(n=='grammar/grammar_concept' and k=='prerequisite_ids'):known(d[k],self.cat[idx])
        if n=='curriculum/learning_graph':
            nodes={x['node_id']:x['type'] for x in d['nodes']}
            unique([x['node_id'] for x in d['nodes']])
            deps={x:[] for x,t in nodes.items() if t=='lesson'}
            covered=set()
            for edge in d['edges']:
                a,b,k=edge['from_id'],edge['to_id'],edge['relation']
                known([a,b],nodes)
                if a==b:err('SELF_REFERENCE',a)
                if k=='REQUIRES':
                    if a not in deps or b not in deps:err('PREREQUISITE_ENDPOINT',a)
                    else:deps[a].append(b)
                if k=='ASSESSES':
                    if nodes.get(a)!='assessment' or nodes.get(b)!='objective':err('ASSESSMENT_ENDPOINT',a)
                    else:covered.add(b)
            pending=set(deps)
            while pending:
                remove={x for x in pending if not set(deps[x])&pending}
                if not remove:
                    err('PREREQUISITE_CYCLE',sorted(pending));break
                pending-=remove
            known([k for k,t in nodes.items() if t=='objective'],covered,'OBJECTIVE_UNASSESSED')
        if n=='vocabulary/vocabulary_sense':
            if d['normalized_lemma']!=unicodedata.normalize('NFKC',' '.join(d['lemma'].split())).casefold():err('LEMMA_NORMALIZATION',d['lemma'])
            if d['definition_vi'] and 'definition_sources' not in d:err('TRANSLATION_PROVENANCE',d['sense_id'])
            if 'definition_sources' in d:refs(d['definition_sources'])
            for x in d['example_sentences']:
                refs(x['source_references'])
                if 'translation_sources' in x:refs(x['translation_sources'])
            for col in d.get('collocations',[]):refs(col['source_references'])
        if n in ('assessment/question_public','activities/learning_activity'):
            p=d.get('question_payload',d.get('payload',{}))
            for k in ('options','items','prompts','choices'):
                if k in p:unique([x['option_id'] for x in p[k]])
            if 'slots' in p:unique([x['slot_id'] for x in p['slots']])
            if 'min_select' in p and not 1<=p['min_select']<=p['max_select']<=len(p['options']):err('ANSWER_SELECTION_BOUNDS',p['stem'])
            if 'rows' in p and any(len(r)!=len(p.get('columns',[])) for r in p['rows']):err('TABLE_WIDTH',p['rows'])
        if n=='assessment/answer_key_private':
            q=ctx.get('assessment/question_public',{}).get(d['question_id'])
            if q is None:err('MISSING_QUESTION',d['question_id'])
            else:
                t=d['question_type'];p=q['question_payload'];a=d['answer_payload']
                if t!=q['question_type']:err('ANSWER_TYPE_MISMATCH',d['question_id'])
                elif t=='MULTIPLE_CHOICE':
                    known(a['correct_option_ids'],{x['option_id'] for x in p['options']},'INVALID_ANSWER_ID')
                    if not p['min_select']<=len(a['correct_option_ids'])<=p['max_select']:err('INVALID_ANSWER_COUNT',d['question_id'])
                elif t=='TRUE_FALSE':
                    opts={'TRUE_FALSE':{'TRUE','FALSE'},'TRUE_FALSE_NOT_GIVEN':{'TRUE','FALSE','NOT_GIVEN'},'YES_NO_NOT_GIVEN':{'YES','NO','NOT_GIVEN'}}[p['mode']]
                    known([a['verdict']],opts,'INVALID_VERDICT')
                    if a['verdict']=='NOT_GIVEN' and ({x['kind'] for x in d['evidence']}!={'ABSENCE_SCOPE'}):err('NOT_GIVEN_EVIDENCE',d['question_id'])
                    if a['verdict'] in ('FALSE','NO') and not any(x['kind']=='CONTRADICTION' for x in d['evidence']):err('CONTRADICTION_MISSING',d['question_id'])
                elif t=='FILL_IN_THE_BLANK':
                    got=[x['slot_id'] for x in a['slot_answers']];unique(got)
                    if set(got)!={z['slot_id'] for z in p['slots']}:err('ANSWER_SLOT_MISMATCH',d['question_id'])
                elif t=='MATCHING':
                    aa=[z['prompt_id'] for z in a['pairings']];bb=[z['choice_id'] for z in a['pairings']];unique(aa)
                    if set(aa)!={z['option_id'] for z in p['prompts']}:err('MATCHING_COVERAGE',d['question_id'])
                    known(bb,{z['option_id'] for z in p['choices']},'INVALID_ANSWER_ID')
                    if not p['allow_choice_reuse']:unique(bb,'MATCHING_REUSE')
                elif t=='SENTENCE_ORDERING' and set(a['correct_item_ids'])!={z['option_id'] for z in p['items']}:err('ORDERING_NOT_PERMUTATION',d['question_id'])
                elif t in ('WRITING','SPEAKING','PRONUNCIATION'):
                    rub=ctx.get('assessment/rubric',{}).get(a['rubric_id'])
                    if not rub or rub['skill']!=t:err('RUBRIC_SKILL',a['rubric_id'])
        if n=='assessment/rubric':
            unique([c['criterion_id'] for c in d['criteria']])
            if not math.isclose(sum(c['weight'] for c in d['criteria']),1,abs_tol=.0001):err('RUBRIC_WEIGHTS',d['rubric_id'])
            for c in d['criteria']:
                scores=[x['score'] for x in c['descriptors']];unique(scores)
                if min(scores)!=0 or max(scores)!=c['max_points']:err('RUBRIC_SCALE',c['criterion_id'])
        if n=='skills/reading':
            blocks={x['block_id']:x['text'] for x in d['passage_blocks']};unique([x['block_id'] for x in d['passage_blocks']])
            if sum(len(s.split()) for s in blocks.values())!=d['word_count']:err('WORD_COUNT',d['reading_id'])
            for ev in d['answer_evidence']:
                if not 0<=ev['start_offset']<ev['end_offset']<=len(blocks.get(ev['block_id'],'')):err('EVIDENCE_OFFSETS',ev['block_id'])
            known([x['question_id'] for x in d['answer_evidence']+d['explanations']],d['question_ids'])
        if n=='skills/listening':
            ids={x['speaker_id'] for x in d['speakers']};unique([x['speaker_id'] for x in d['speakers']]);last={};unique([x['segment_id'] for x in d['transcript_segments']])
            for t in d['transcript_segments']:
                who=t['speaker_id'];known([who],ids)
                if not last.get(who,0)<=t['start_ms']<t['end_ms']<=d['duration_ms']:err('TIMESTAMP_RANGE',t['segment_id'])
                last[who]=t['end_ms']
            asset=d['audio_asset']
            if asset['asset_type']!='AUDIO':err('ASSET_TYPE',asset['asset_id'])
            if asset['availability']=='AVAILABLE' and ('duration_seconds' not in asset or abs(asset['duration_seconds']*1000-d['duration_ms'])>100):err('AUDIO_DURATION',d['listening_id'])
            if mode=='production' and asset['availability']!='AVAILABLE':err('MISSING_AUDIO',asset['asset_id'])
            if asset['availability']=='AVAILABLE':refs(asset['source_references'])
        if n in ('skills/speaking','skills/writing'):
            rub=ctx.get('assessment/rubric',{}).get(d['rubric_id'])
            if rub and rub['skill']!=n.rsplit('/',1)[1].upper():err('RUBRIC_SKILL',d['rubric_id'])
            if not rub and mode=='production':err('RUBRIC_MISSING',d['rubric_id'])
        if n=='skills/writing':
            cc=d['constraints']
            if cc['min_words']>cc['max_words']:err('WORD_LIMIT_RANGE',d['writing_id'])
            if d['task_type']=='ACADEMIC_TASK_1' and not d.get('visual_assets'):err('TASK_1_VISUAL_REQUIRED',d['writing_id'])
        if n=='skills/speaking':
            known([x['followup_to'] for x in d['prompts'] if 'followup_to' in x],[x['prompt_id'] for x in d['prompts']])
            unique([x['prompt_id'] for x in d['prompts']])
            if d['part']=='PART_2' and (not d.get('cue_points') or d['preparation_seconds']!=60):err('PART_2_CUE',d['speaking_id'])
        if n in ('skills/reading','skills/listening','assessment/assessment'):known(d['question_ids'],ctx.get('assessment/question_public',{}),'QUESTION_REFERENCE')
        if n=='curriculum/lesson_content':
            if mode=='production' and d['readiness'] not in ('CONTENT_APPROVED','PUBLISHED'):err('READINESS_GATE',d['lesson_id'])
            known(d['activity_ids'],{**self.catalog_ids,**ctx.get('activities/learning_activity',{})})
        if n in ('rag/knowledge_document','rag/knowledge_chunk'):
            rid=d['metadata']['external_id']
            m=d['metadata']
            if sha(d['content'])!=d['content_hash']:err('CONTENT_HASH',d['content_hash'])
            for field,code in (
                ('review_status','RAG_REVIEW_STATUS'),('content_version','RAG_CONTENT_VERSION'),
                ('language','RAG_METADATA_LANGUAGE'),('license_id','RAG_METADATA_LICENSE')):
                if d[field]!=m[field]:err(code,rid)
            if d['source_id'] not in m['source_ids']:err('RAG_SOURCE_METADATA',rid)
            if d['topic'] not in self.cat['knowledge_tags']:err('RAG_TOPIC_UNKNOWN',d['topic'])
            if d['topic'] not in d['knowledge_tags']:err('RAG_TOPIC_MEMBERSHIP',d['topic'])
            if d['status']=='WITHDRAWN' or d['review_status'] in ('ARCHIVED','REJECTED'):
                err('RAG_WITHDRAWN',rid)
            if d['status']=='ACTIVE' and (not m['is_active'] or d['review_status']!='APPROVED'):
                err('RAG_ACTIVE_REVIEW',rid)
            if d['status']=='DRAFT' and m['is_active']:err('RAG_DRAFT_ACTIVE',rid)
            forbidden={'correct_answer','accepted_answers','answer_key','answer_key_private',
                       'private_rubric','raw_answers','private_transcript','scoring_evidence'}
            private_schemas={'assessment/answer_key_private','assessment/rubric'}
            for k,_,path in walk(d):
                if k in forbidden:err('RAG_SCORER_ONLY',path)
            # Provenance boundary, not a classifier for copied free text. Reserved source
            # namespaces and resolved scorer-store IDs must never enter a shared bundle.
            for ref in d['source_references']:
                item=ref.get('source_item_id','')
                if (item.startswith(('scorer.','answerkey.','placement.private.','rubric.private.'))
                    or any(item in ctx.get(schema,{}) for schema in private_schemas)):
                    err('RAG_SCORER_ONLY',item)
            license=ctx.get('governance/content_license',{}).get(d['license_id'])
            if license and (license['decision'] in ('RESTRICTED','REJECTED','REFERENCE_ONLY') or license.get('revoked_at')):
                err('RAG_RIGHTS',rid)
            if d['status']=='ACTIVE' and (not license or license['decision']!='ALLOWED'
                 or 'RAG' not in license['allowed_surfaces'] or self.source_registry.get(d['source_id'])!='APPROVED_SOURCE'):
                err('RAG_ACTIVE_RIGHTS',rid)
            if n.endswith('document') and (d['rights_state'] in ('RESTRICTED','REFERENCE_ONLY','REJECTED')
                or (d['status']=='ACTIVE' and d['rights_state']!='ALLOWED')):
                err('RAG_RIGHTS',rid)
            if mode=='production' and (d['status']!='ACTIVE' or (n.endswith('document') and d['rights_state']!='ALLOWED')):err('RAG_PUBLICATION_GATE',d['source_id'])
            if n.endswith('chunk'):
                doc=ctx.get('rag/knowledge_document',{}).get(d['document_id'])
                if not doc:err('UNKNOWN_DOCUMENT',d['document_id'])
                else:
                    pid=d['document_id']
                    if d['content_version']!=doc['content_version']:err('RAG_PARENT_VERSION',pid)
                    if any(d[k]!=doc[k] for k in ('source_id','source_url')):err('RAG_PARENT_SOURCE',pid)
                    if d['license_id']!=doc['license_id']:err('RAG_PARENT_LICENSE',pid)
                    if d['language']!=doc['language']:err('RAG_PARENT_LANGUAGE',pid)
                    if d['review_status']!=doc['review_status']:err('RAG_PARENT_REVIEW',pid)
                    if d['topic']!=doc['topic'] or not set(d['knowledge_tags']).issubset(doc['knowledge_tags']):
                        err('RAG_PARENT_TOPIC',pid)
                    if doc['status']=='WITHDRAWN' or (d['status']=='ACTIVE' and doc['status']!='ACTIVE'):
                        err('RAG_PARENT_LIFECYCLE',pid)
                    if doc['rights_state'] in ('RESTRICTED','REFERENCE_ONLY','REJECTED') or (
                        d['status']=='ACTIVE' and doc['rights_state']!='ALLOWED'):
                        err('RAG_PARENT_RIGHTS',pid)
        if n=='rag/citation':
            ch=ctx.get('rag/knowledge_chunk',{}).get(d['chunk_id'])
            if not ch:err('UNKNOWN_CHUNK',d['chunk_id'])
            elif any(ch[k]!=d[k] for k in ('document_id','source_url','source_id','license_id','section_locator','content_hash')):err('CITATION_LINEAGE',d['chunk_id'])
        if n=='recommendation/lesson_features':
            l=self.cat['lessons'].get(d['lesson_id'])
            if l and set(l['prerequisite_lesson_ids'])!=set(d['prerequisite_ids']):err('PREREQUISITE_DRIFT',d['lesson_id'])
            if mode=='production' and (d['content_readiness']!='PUBLISHED' or d['review_status']!='APPROVED'):err('READINESS_GATE',d['lesson_id'])
        if n=='recommendation/user_features':
            known([z['objective_id'] for z in d['due_reviews']+d['knowledge_mastery']],self.cat['learning_objectives'])
            known([z['assessment_id'] for z in d['assessment_history']],self.cat['assessment_blueprints'])
            for z in d['learning_goals']:known([z['track_id']],self.cat['courses'])
        if n=='recommendation/recommendation_result':
            unique([x['lesson_id'] for x in d['candidates']]);known([x['lesson_id'] for x in d['candidates']],self.cat['lessons'])
            if [x['rank'] for x in d['candidates']]!=list(range(1,len(d['candidates'])+1)):err('RANK_ORDER',d['request_id'])
        if n=='agent/study_plan':
            try:ZoneInfo(d['timezone'])
            except ZoneInfoNotFoundError:err('TIMEZONE',d['timezone'])
            grouped=collections.defaultdict(list)
            seen=set()
            for task in d['daily_tasks']:
                if task['task_id'] in seen:err('DUPLICATE_ID',task['task_id'])
                seen.add(task['task_id']);grouped[task['date']].append(task)
                known([task['lesson_id']],self.cat['lessons'])
                if task['lesson_id'] not in d['lesson_references']:err('PLAN_LESSON_REFERENCES',task['lesson_id'])
                lesson=self.cat['lessons'].get(task['lesson_id'])
                if lesson and task['kind']=='LEARN':
                    if not set(lesson['prerequisite_lesson_ids']).issubset(set(task['requires_pass_before'])):err('PREREQUISITE_GATE',task['task_id'])
                    if mode=='production' and lesson['review_status']!='APPROVED' and not (task['lesson_id'] in ctx.get('curriculum/lesson_content',{}) and ctx['curriculum/lesson_content'][task['lesson_id']]['readiness']=='PUBLISHED'):err('READINESS_GATE',task['lesson_id'])
                if 'objective_ids' in task:known(task['objective_ids'],self.cat['learning_objectives'])
                if 'activity_ids' in task and lesson:known(task['activity_ids'],{x['activity_id'] for x in lesson['activities']})
                if 'assessment_id' in task:known([task['assessment_id']],self.cat['assessment_blueprints'])
                if d['target_date'] is not None and task['date']>d['target_date']:err('TARGET_DATE',task['task_id'])
            for day,rs in grouped.items():
                if sum(t['minutes'] for t in rs)>d['available_minutes']:err('PLAN_BUDGET',day)
                if [t['sequence'] for t in rs]!=list(range(1,len(rs)+1)):err('PLAN_SEQUENCE',day)
            for kind,kk in [('REVIEW','review_task_ids'),('ASSESS','assessment_task_ids')]:
                if {t['task_id'] for t in d['daily_tasks'] if t['kind']==kind}!=set(d[kk]):err('PLAN_TASK_REFS',kk)
        if n=='agent/agent_tool_call':
            z=d['arguments'];t=d['tool_name']
            if t=='update_study_plan' and z['plan_id']!=z['replacement']['plan_id']:err('PLAN_ID_MISMATCH',z['plan_id'])
            if t in ('create_study_plan','update_study_plan'):
                E.extend(self.semantic('agent/study_plan',z.get('plan',z.get('replacement')),ctx,mode))
        if n=='recommendation/recommendation_request':
            E.extend(self.semantic('recommendation/user_features',d['profile'],ctx,mode))
        if n=='agent/agent_tool_result' and d['ok'] and d['tool_name'] in ('create_study_plan','update_study_plan'):
            E.extend(self.semantic('agent/study_plan',d['result'],ctx,mode))
        if n.startswith('evaluation/'):
            if d['ground_truth_status']=='EXPERT_VERIFIED' and d['is_synthetic'] and d['reviewer_id'].startswith('synthetic'):err('UNVERIFIED_GOLD',d['case_id'])
            if d['kind']=='RECOMMENDATION':
                z=d['expected_output']
                if set(z['must_include_lesson_ids'])&set(z['must_not_include_lesson_ids']):err('EVAL_CONTRADICTION',d['case_id'])
                known(z['must_include_lesson_ids']+z['must_not_include_lesson_ids'],self.cat['lessons'])
            if d['kind']=='RAG' and d['expected_output']['status']=='ANSWERED' and not(d['expected_output']['relevant_chunk_ids'] and d['expected_output']['required_facts']):err('EVAL_MISSING_EVIDENCE',d['case_id'])
        return messages(E)
    def bundle(self, records, mode='fixture'):
        errs=[];ctx=collections.defaultdict(dict);valid_rows=[]
        for i,x in enumerate(records):
            n,d=x['schema'],x['record']
            if n not in self.sch:errs.append('UNKNOWN_SCHEMA:'+n);continue
            ee=self.structural(n,d)
            if ee:errs.extend(ee);continue
            valid_rows.append((n,d));key=ENTITY_ID_FIELDS.get(n)
            if key:
                item=d[key]
                if item in ctx[n]:errs.append('DUPLICATE_ID:'+item)
                ctx[n][item]=d
        for n,d in valid_rows:errs.extend(self.semantic(n,d,ctx,mode))
        split={};ordinals=set(); sensekeys=set()
        for n,d in valid_rows:
            if n.startswith('evaluation/'):
                for g in (('fixture',d['fixture_group_id']),('source',d['source_group_id'])):
                    if g in split and split[g]!=d['dataset_split']:errs.append('EVAL_SPLIT_LEAKAGE:'+g[1])
                    split[g]=d['dataset_split']
            if n=='rag/knowledge_chunk':
                k=(d['document_id'],d['chunk_index'],d['content_version'])
                if k in ordinals:errs.append('DUPLICATE_CHUNK_ORDINAL:'+str(k))
                ordinals.add(k)
            if n=='vocabulary/vocabulary_sense':
                k=(d['normalized_lemma'],d['part_of_speech'],d['sense_id'])
                if k in sensekeys:errs.append('DUPLICATE_SENSE:'+str(k))
                sensekeys.add(k)
        return messages(errs)
    def baseline(self):
        for f,(key,s) in CATALOG.items():
            rows=list(self.cat[f].values());errs=self.structural('curriculum/'+s,rows)
            if errs:raise ValueError((f,errs[:4]))
        for f,n in [('learning_graph','learning_graph'),('prerequisites','prerequisites')]:
            errs=self.structural('curriculum/'+n,read(self.root/f'learning_graph/{f}.json'))
            if errs:raise ValueError((f,errs[:4]))
        for n,h in read(self.root/'quality_reports/PHASE_1_2_BASELINE_SHA256.json').items():
            if HASH((self.root/n).read_bytes())!=h:raise ValueError('BASELINE_CHECKSUM:'+n)
        run=subprocess.check_output([sys.executable,str(self.root/'validators/validate_phase_2.py'),str(self.root)],text=True)
        return json.loads(run)['counts']
    def manifest(self):
        m=read(self.root/'DATASET_MANIFEST.json')
        es=self.structural('governance/dataset_manifest',m)
        if es:raise ValueError(es)
        if set(m['file_paths'])!=set(m['file_checksums']):raise ValueError('MANIFEST_PATHS')
        for n,h in m['file_checksums'].items():
            p=(self.root/n).resolve()
            if not p.is_relative_to(self.root.resolve()) or not p.is_file() or HASH(p.read_bytes())!=h:raise ValueError('MANIFEST_CHECKSUM:'+n)
        ignored={'DATASET_MANIFEST.json','quality_reports/PHASE_3_VALIDATION_REPORT.md','quality_reports/PHASE_3_VALIDATION_REPORT.json'}
        expected={p.relative_to(self.root).as_posix() for p in self.root.rglob('*') if p.is_file() and '__pycache__' not in p.parts}-ignored
        if set(m['file_paths'])!=expected:raise ValueError('MANIFEST_COVERAGE')
        for k in ('schema_version','dataset_version','curriculum_version','source_registry_version'):
            if m[k]!=LATEST:raise ValueError('VERSION:'+k)
        return len(expected)
def run_cases(e):
    out={}
    for folder in ('valid','invalid'):
        for p in sorted((e.root/'examples'/folder).glob('*.json')):
            for c in read(p):
                errors=e.bundle(c['records'],c.get('mode','fixture'))
                expected=c.get('errors',[])
                ok=(not errors) if not expected else all(any(a.startswith(s+':') for a in errors) for s in expected)
                if c['case_id'] in out:raise ValueError(c['case_id'])
                out[c['case_id']]={'passed':ok,'error_codes':sorted({a.split(':')[0] for a in errors})}
    return out
def main():
    p=argparse.ArgumentParser()
    p.add_argument('--root',default=pathlib.Path(__file__).resolve().parents[1],type=pathlib.Path)
    p.add_argument('--skip-manifest',action='store_true',help='Only for local authoring before manifest generation')
    ns=p.parse_args()
    e=Engine(ns.root);b=e.baseline();cases=run_cases(e)
    manifest_count=None if ns.skip_manifest else e.manifest()
    failed=[k for k,v in cases.items() if not v['passed']]
    print(json.dumps({'status':'FAIL' if failed else 'PASS','schema_count':len(e.sch),'baseline_counts':b,'manifest_file_count':manifest_count,'fixture_tests':len(cases),'fixture_pass':len(cases)-len(failed),'fixture_fail':len(failed),'failed_cases':failed,'cases':cases},ensure_ascii=False,indent=2))
    return 1 if failed else 0
if __name__=='__main__':raise SystemExit(main())

