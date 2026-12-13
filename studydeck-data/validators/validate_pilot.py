#!/usr/bin/env python3
"""Validate the bounded offline authoring pack, without database/cloud/provider use."""
import argparse
import collections
import json
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(HERE/'validators'))
from validate_dataset import Engine, ENTITY_ID_FIELDS, HASH, SENSITIVE, record_checksum, read, walk

PILOT = 'datasets/pilot/'
DATA = [
    PILOT+name+'.json' for name in ('license_inventory','vocabulary','grammar','lesson_content',
    'four_skills','practice_questions','practice_answer_fixtures','practice_assessments')
] + [
    'recommendation/pilot_lesson_features.json','evaluation/pilot_recommendation_cases.json',
    'rag/pilot_shared_corpus.json','evaluation/pilot_rag_cases.json',
    'agent/pilot_scenarios.json','evaluation/pilot_agent_cases.json',
]
SIDECARS = [
    PILOT+name+'.json' for name in ('vocabulary_lesson_links','grammar_practice_review','lesson_scope',
    'public_question_dto','skills_authoring_notes','lesson_practice_links')
] + ['recommendation/pilot_case_policy.json']
UNIT_IDS = ('unit.a1.first-meeting','unit.if.campus-registration')
STEPS = ('about','warmup','input','focus','guided','application','independent','assessment','feedback','review','facilitator')
PROTECTED = {'correct_answer','accepted_answers','correct_option_ids','answer_payload','answer_explanation',
             'private_rubric','raw_answers','scoring_evidence','private_transcript','transcript_segments',
             'answer_evidence','sample_answers','original_sample_answers'}
PROPOSED_TOOLS = {'get_knowledge_mastery','get_assessment_results'}
DOC = 'rag/knowledge_document'
CHUNK = 'rag/knowledge_chunk'
DRAFT_LICENSE = 'license.studydeck-pilot-draft'

def require(ok, msg):
    if not ok: raise ValueError(msg)

def validate(root):
    e=Engine(root)
    data=[r for n in DATA for r in read(root/n)]
    errs=e.bundle(data,mode='repository')
    require(not errs,errs[:20])
    by=collections.defaultdict(dict)
    all_ids=set(e.catalog_ids)
    for row in data:
        n,r=row['schema'],row['record']
        field=ENTITY_ID_FIELDS[n]
        by[n][r[field]]=r
        all_ids.add(r[field])
    known_l={lid for u in UNIT_IDS for lid in e.cat['units'][u]['lesson_ids']}
    contents=by['curriculum/lesson_content']
    require(len(known_l)==10 and set(contents)==known_l,'Slice IDs changed')
    scope={x['lesson_id']:x for x in read(root/(PILOT+'lesson_scope.json'))}
    require(len(scope)==10 and set(scope)==known_l,'Scope sidecar')
    links=read(root/(PILOT+'lesson_practice_links.json'))
    require(set(links)==known_l,'Practice links')
    all_blocks=set()
    for lid,r in contents.items():
        l=e.cat['lessons'][lid];s=scope[lid]
        require(r['readiness']=='CONTENT_DRAFT' and not s['serving_eligible'],'Serving gate')
        require(r['objective_ids']==l['learning_objective_ids'] and
                r['activity_ids']==[a['activity_id'] for a in l['activities']] and
                s['prerequisite_ids']==l['prerequisite_lesson_ids'] and
                s['estimated_minutes']==l['estimated_minutes'] and
                s['knowledge_tags']==l['knowledge_tags'] and s['unit_id']==l['unit_id'],'Outline linkage '+lid)
        b=[x['block_id'].rsplit('.',1)[-1] for x in r['content_blocks']]
        require(tuple(b)==STEPS,'Missing content stage '+lid)
        for block in r['content_blocks']:
            require(block['block_id'] not in all_blocks and len(block['text'].strip())>=30,'Duplicate/empty authored block')
            all_blocks.add(block['block_id'])
        a=by['assessment/assessment'][links[lid]['assessment_blueprint_id']]
        require(a['lesson_ids']==[lid] and a['question_ids']==links[lid]['offline_practice_question_ids'],
                'Assessment linkage '+lid)
        require(a['visibility']=='PRACTICE' and a['max_score']==len(a['question_ids']),'Practice score metadata')
        require(set(a['objective_ids'])<=set(l['learning_objective_ids']),'Assessment objectives')
        for sk in links[lid]['skill_record_ids']: require(sk in all_ids,'Missing skill material '+sk)
    vocab=by['vocabulary/vocabulary_sense']
    vlinks=read(root/(PILOT+'vocabulary_lesson_links.json'))
    require(set(vlinks)==set(vocab) and all(set(lids)<=known_l for lids in vlinks.values()),'Vocab→lesson')
    require(len({(r['normalized_lemma'],r['part_of_speech']) for r in vocab.values()})==len(vocab),'Duplicate lemma/POS')
    exs={ex['sentence_en'] for v in vocab.values() for ex in v['example_sentences']}
    require(len(vocab)==50 and len(exs)==100,'Vocab coverage')
    for u in UNIT_IDS:
        r=e.cat['units'][u]; lemmas={vocab[sid]['normalized_lemma'] for sid,lids in vlinks.items() if lids==[r['lesson_ids'][0]]}
        require({v.casefold() for v in r['vocabulary_plan']}<=lemmas,'Missing target words')
    require(len(by['grammar/grammar_concept'])==5,'Grammar coverage')
    qs=by['assessment/question_public'];ans=by['assessment/answer_key_private']
    dto=read(root/(PILOT+'public_question_dto.json'))
    require(len(qs)==len(ans)==len(dto) and set(qs)==set(ans)=={p['question_id'] for p in dto},'Question/key/DTO parity')
    require(len({x['question_text'].strip().casefold() for x in qs.values()})==len(qs),'Duplicate question stem')
    for public in dto:
        require(set(public)=={'question_id','question_type','question_text','question_options','display_metadata'},'DTO top-level exposure')
        require(all(k not in PROTECTED for k,_,_ in walk(public)),'DTO nested exposure')
        q=qs[public['question_id']]
        require(public['question_text']==q['question_text'] and public['question_type']==q['question_type'] and
                public['question_options']==q['question_payload'].get('options',[]),'DTO projection')
    for qid,r in ans.items():
        require(r['visibility']=='SCORER_ONLY' and r['metadata']['content_origin']=='SYNTHETIC_TEST' and
                qs[qid]['purpose']=='PRACTICE','Misclassified answer material')
        for ev in r['evidence']:
            require(ev['entity_id'] in all_ids,'Dangling answer evidence source')
            tracks=by['skills/reading'].get(ev['entity_id']) or by['skills/listening'].get(ev['entity_id'])
            if tracks:
                blocks=tracks.get('passage_blocks',tracks.get('transcript_segments',[]))
                target=next((x['text'] for x in blocks if x.get('block_id',x.get('segment_id'))==ev['block_or_segment_id']),'')
                require(0<=ev['start_offset']<ev['end_offset']<=len(target),'Scorer source evidence offset')
    counts=collections.Counter()
    for skill in ('reading','listening','speaking','writing'):
        for rid,r in by['skills/'+skill].items():
            counts[skill]+=1
            require(r['lesson_id'] in known_l,'Skill out of slice')
            l=e.cat['lessons'][r['lesson_id']]
            require(l['primary_skill']==skill and r['learning_objective_ids']==l['learning_objective_ids'],'Skill objective linkage')
            if skill=='listening':
                a=r['audio_asset'];require(a['availability']=='NOT_PRODUCED' and
                    set(a)=={'asset_id','asset_type','availability','reason'},'Fake asset availability')
                require('estimate' in a['reason'],'Timing is not measured')
            if skill in ('speaking','writing'):
                rub=by['assessment/rubric'][r['rubric_id']]
                require(rub['score_scope']=='STUDYDECK_LOCAL' and rub['official_band'] is False,'Official scoring claim')
                if skill=='writing':
                    for sample in r.get('original_sample_answers',[]):
                        require(r['constraints']['min_words']<=len(sample.split())<=r['constraints']['max_words'],'Writing model length')
    for n in (DOC,CHUNK):
        for r in by[n].values():
            require(set(r['lesson_ids'])<=known_l and r['status']=='DRAFT' and r['license_id']==DRAFT_LICENSE,'RAG isolation')
            require('embedding_metadata' not in r and all(k not in PROTECTED for k,_,_ in walk(r)),'RAG embeddings/scorer exposure')
            require(all(not rr['source_item_id'].startswith(('question.','listening.','reading.','scorer.')) for rr in r['source_references']), 'RAG practice source contamination')
            if n==CHUNK:
                require(r['content'] in by[DOC][r['document_id']]['content'],'Chunk not a literal source excerpt')
    for r in by['recommendation/lesson_features'].values():
        l=e.cat['lessons'][r['lesson_id']]
        require(r['lesson_id'] in known_l and r['mastery_threshold']==l['mastery_threshold'] and r['content_readiness']=='CONTENT_DRAFT','Recommendation eligibility metadata')
    rec_policy=read(root/'recommendation/pilot_case_policy.json')
    base_profiles=read(root/'recommendation/synthetic_profiles.json')
    require({p['profile_id'] for p in base_profiles}<={r['profile_id'] for r in rec_policy.values()},'Not all 12 profiles covered')
    scenarios=by['agent/agent_scenario']
    for r in scenarios.values():
        require(r['synthetic'] and not any(c['tool_name'] in PROPOSED_TOOLS|{'create_study_plan','update_study_plan'}
                    for c in r['expected_tool_calls']),'Agent proposal/runtime leak')
        require(all(i in by['agent/learning_rule'] for i in r['rule_ids']),'Missing Agent rule')
    for kind in ('recommendation','rag','agent'):
        for cid,r in by[f'evaluation/{kind}_eval_case'].items():
            require(r['dataset_split']=='DEVELOPMENT' and r['is_synthetic'] and r['ground_truth_status']=='FIXTURE_ONLY' and r['reviewer_status']=='DRAFT','Evaluation lifecycle/leakage')
            require(set(r['expected_relevant_ids'])<=all_ids and all(ev['entity_id'] in all_ids for ev in r['evidence']),'Evaluation references')
            o=r['expected_output'];p=r['input']
            if kind=='recommendation':
                require(not e.semantic('recommendation/user_features',p['profile'],{},'repository'),'Recommendation fixture profile')
                pp=p['profile'];budget=o['max_minutes'];allowed=rec_policy[cid.split('.',3)[-1]]['offline_candidates']
                require(not rec_policy[cid.split('.',3)[-1]]['learner_serving_eligible'],'Serving candidates present')
                require(set(o['must_include_lesson_ids'])<=set(allowed) and (
                        set(o['must_not_include_lesson_ids'])|set(allowed))==known_l,'Recommendation decision coverage')
                passed_oids={row['objective_id'] for row in pp['knowledge_mastery'] if row['state']=='PASS' and row['observations']>0}
                for lid in allowed:
                    l=e.cat['lessons'][lid]
                    for dep in l['prerequisite_lesson_ids']:
                        require(dep in pp['completed_lessons'] and set(e.cat['lessons'][dep]['learning_objective_ids'])<=passed_oids,'Recommendation prerequisite bypass')
                    require(lid not in pp['completed_lessons'] and l['level_id']==pp['current_level'] and
                        l['estimated_minutes']+sum(x['estimated_minutes'] for x in pp['due_reviews'])<=budget,'Recommendation budget/level bypass')
            if kind=='rag':
                require(set(o['relevant_chunk_ids'])<=by[CHUNK].keys(),'RAG expected citation not found')
                require((o['status']=='ANSWERED')==bool(o['relevant_chunk_ids'] and o['required_facts']),'RAG abstention/evidence inconsistency')
                require(all(p['lesson_id'] in by[CHUNK][ch]['lesson_ids'] for ch in o['relevant_chunk_ids']),'RAG lesson scope')
            if kind=='agent':
                require(p==scenarios.get(p['scenario_id']) and list(o['ordered_required_tools'])==[x['tool_name'] for x in p['expected_tool_calls']], 'Agent expected calls disagree')
                require(not e.semantic('recommendation/user_features',p['input'],{},'repository'),'Agent fixture profile')
    for n in DATA+SIDECARS:
        t=(root/n).read_text(encoding='utf-8')
        require(not SENSITIVE.search(t) and not re.search(r'https?://(?:www\.)?theieltsdictionary\.com',t,re.I),'Secret or excluded source in '+n)
    for _,rs in by.items():
        for r in rs.values():
            if 'metadata' in r:
                m=r['metadata']
                require(m['checksum']==record_checksum(r) and m['source_ids']==['studydeck_original'] and
                    m['reviewed_at'] is None and m['reviewer_id'] is None and not m['is_active'] and
                    m['license_id']==DRAFT_LICENSE and m['review_status']=='DRAFT','Provenance/review gate')
    counts.update({n:len(rs) for n,rs in by.items()})
    counts.update(units=len(UNIT_IDS),vocabulary_examples=len(exs),missing_audio=counts['listening'])
    return dict(status='PASS',unit_ids=UNIT_IDS,lesson_ids=list(contents),counts=dict(sorted(counts.items())),
                files=len(DATA+SIDECARS),runtime_ai='NOT_RUN',human_review='PENDING')

def verify_pilot_manifest(root, observed):
    m=read(root/(PILOT+'PILOT_DATASET_MANIFEST.json'))
    require(set(m['file_checksums'])==set(DATA+SIDECARS),'Pilot manifest inventory')
    require(all(HASH((root/n).read_bytes())==v for n,v in m['file_checksums'].items()),'Pilot manifest SHA')
    require(m['counts']==observed['counts'] and m['lesson_ids']==observed['lesson_ids'] and
            m['unit_ids']==list(observed['unit_ids']),'Pilot manifest observed counts')
    require(m['wire_versions']==dict(schema='1.0.0',dataset='1.0.0',curriculum='1.0.0',source_registry='1.0.0'),
            'Pilot wire versions')

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--root',type=pathlib.Path,default=HERE)
    p.add_argument('--skip-pilot-manifest',action='store_true')
    a=p.parse_args()
    out=validate(a.root)
    if not a.skip_pilot_manifest: verify_pilot_manifest(a.root,out)
    print(json.dumps(out,ensure_ascii=False,indent=2))
