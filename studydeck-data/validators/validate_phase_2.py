#!/usr/bin/env python3
"""Validate StudyDeck curriculum offline using the Python standard library."""
import collections as C, csv, json, math, pathlib, re, sys
R=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else '.').resolve()
def ld(n):
    return json.loads((R/n).read_text(encoding='utf-8'),object_pairs_hook=uq)
def uq(pairs):
    d={}
    for k,v in pairs:
        if k in d: raise ValueError(f'duplicate JSON key {k!r}')
        d[k]=v
    return d
def load(name):
    return ld(f'curriculum/{name}.json')
def eq(a,b,what):
    if a!=b:raise ValueError(f'{what}: {a!r} vs {b!r}')
def ck(test,what):
    if not test:raise ValueError(str(what))
ids={}
def ix(records,key):
    out={}
    for d in records:
        k=d[key]
        ck(re.fullmatch(r'[a-z0-9][a-z0-9.-]+',k),('ID pattern',k))
        ck(k not in ids,('duplicate ID',k))
        ids[k]=key;out[k]=d
        ck(d['review_status'] in ('DRAFT','NEEDS_REVIEW'),('unreviewed state',k))
        eq(d['version'],'1.0.0',k)
    return out
def subset(a,b,what):
    unknown=set(a)-set(b)
    ck(not unknown,(what,unknown))
def no_dups(a,what):
    ck(len(a)==len(set(a)),('duplicate ref',what))
def ordered(items, key, expected, what):
    refs=[items[x][key] for x in expected]
    eq(refs,list(range(1,len(expected)+1)),('sequence',what))
def dag(parents):
    for v,vs in parents.items():
        subset(vs,parents,v)
    pending=set(parents)
    done=[]
    while pending:
        eligible={v for v in pending if not(set(parents[v])&pending)}
        if not eligible:
            raise ValueError('prerequisite cycle: '+','.join(sorted(pending)[:8]))
        done+=sorted(eligible);pending-=eligible
    return done
def assert_bad(name, graph):
    try:dag(graph)
    except ValueError:return name
    raise ValueError(f'negative test failed: {name}')
negative=[assert_bad('reject_unknown_dependency',{'one':['missing']}),assert_bad('reject_prerequisite_cycle',{'one':['two'],'two':['one']})]
cs=ix(load('courses'),'course_id');lv=ix(load('levels'),'level_id');us=ix(load('units'),'unit_id');ls=ix(load('lessons'),'lesson_id')
ob=ix(load('learning_objectives'),'objective_id');tg=ix(load('knowledge_tags'),'tag_id');ab=ix(load('assessment_blueprints'),'assessment_id')
act=ix([z for l in ls.values() for z in l['activities']],'activity_id')
pp=ix(ld('recommendation/synthetic_profiles.json'),'profile_id');plans=ix(ld('agent/synthetic_daily_plans.json'),'plan_id')
eq((len(cs),len(lv),len(us),len(ls),len(ob),len(act),len(ab),len(pp),len(plans)),(2,7,70,350,630,1400,433,12,4),'expected counts')
levels_expected={'a1':10,'a2':10,'b1':12,'b2':12,'if':8,'i55':8,'i65':10}
scopes={'lesson':ls,'unit':us,'level':lv,'placement':lv}
for c in cs.values():
    subset(c['level_ids'],lv,c['course_id']);ordered(lv,'sequence',c['level_ids'],c['course_id'])
    eq({k for k,d in lv.items() if d['course_id']==c['course_id']},set(c['level_ids']),c['course_id'])
    eq(c['estimated_duration']['value'],sum(lv[x]['estimated_minutes'] for x in c['level_ids']),c['course_id'])
for v in lv.values():
    key=v['readiness_label']; vv=v['level_id']; subset(v['unit_ids'],us,vv);ordered(us,'sequence',v['unit_ids'],vv)
    eq(len(v['unit_ids']),levels_expected[key],vv)
    eq({k for k,d in us.items() if d['level_id']==vv},set(v['unit_ids']),vv)
    ax=v['completion_criteria']['exit_assessment_id']
    eq(ab[ax]['scope_id'],vv,vv)
    eq(sum(us[u]['estimated_minutes'] for u in v['unit_ids'])+ab[ax]['estimated_minutes'],v['estimated_minutes'],vv)
    if v['course_id']=='course.ia':eq(v['cefr_level'],None,vv)
for u in us.values():
    uid=u['unit_id']
    eq(u['course_id'],lv[u['level_id']]['course_id'],uid)
    subset(u['lesson_ids'],ls,uid);ordered(ls,'sequence',u['lesson_ids'],uid)
    eq({k for k,d in ls.items() if d['unit_id']==uid},set(u['lesson_ids']),uid)
    eq({ls[x]['primary_skill'] for x in u['lesson_ids']},{'vocabulary','listening','reading','speaking','writing'},uid)
    req_sk=set(); all_obj=[]
    for lid in u['lesson_ids']:
        req_sk.add(ls[lid]['primary_skill']);req_sk.update(ls[lid]['secondary_skills']);all_obj+=ls[lid]['learning_objective_ids']
    subset(['vocabulary','grammar','pronunciation','listening','reading','speaking','writing','review'],req_sk,uid)
    eq(u['learning_objectives'],all_obj,uid)
    subset(u['prerequisite_units']+u['suggested_previous_units'],us,uid)
    eq(ab[u['assessment_strategy']['blueprint_id']]['scope_id'],uid,uid)
    eq(u['estimated_minutes'],sum(ls[x]['estimated_minutes'] for x in u['lesson_ids'])+ab[u['assessment_strategy']['blueprint_id']]['estimated_minutes'],uid)
source_ids={'studydeck_original','cefr_coe','ielts_official','cefrj_wordlist','oewn','tatoeba_text'}
with (R/'research/SOURCE_REGISTRY.csv').open(encoding='utf-8-sig',newline='') as f:
    registry={z['source_id']:z for z in csv.DictReader(f)}
eq(len(registry),20,'Phase 1 rows')
eq(registry['tid']['status'],'REJECTED','TID exclusion')
eq({x['source_id'] for x in ld('curriculum/source_reference_policy.json')},source_ids,'policy')
for l in ls.values():
    i=l['lesson_id']
    eq(l['course_id'],us[l['unit_id']]['course_id'],i);eq(l['level_id'],us[l['unit_id']]['level_id'],i)
    eq(l['cefr_level'],lv[l['level_id']]['cefr_level'],i);eq(l['ielts_target'],lv[l['level_id']]['ielts_target'],i)
    ck(1<=l['difficulty']<=5 and l['estimated_minutes']>0,i)
    ck(l['title_en'] and l['title_vi'] and len(l['vocabulary_targets'])>=5 and l['task_spec_en'],i)
    for field,t in [('learning_objective_ids',ob),('prerequisite_lesson_ids',ls),('related_lesson_ids',ls),('knowledge_tags',tg)]:
        subset(l[field],t,i+field);no_dups(l[field],i+field)
    ck(i not in l['prerequisite_lesson_ids']+l['related_lesson_ids'],i)
    eq(l['content_release_allowed'],False,i)
    eq(l['audio_status'],'NOT_PRODUCED',i)
    eq(l['material_state'],'BLUEPRINT_ONLY',i)
    required_source='cefr_coe' if l['course_id']=='course.ge' else 'ielts_official'
    eq({(s['source_id'],s['usage']) for s in l['source_references']},{('studydeck_original','original_blueprint'),(required_source,'alignment_only_no_copied_content')},i)
    eq(sum(v['estimated_minutes'] for v in l['activities']),l['estimated_minutes'],i)
    eq([v['sequence'] for v in l['activities']],list(range(1,5)),i)
    eq([v['activity_type'] for v in l['activities']],l['activity_types'],i)
    assess=l['assessment_blueprint_id']
    eq([v['assessment_id'] for v in l['activities'] if v['is_assessment']],[assess],i)
    eq(ab[assess]['objective_ids'],l['learning_objective_ids'],i)
    eq(ab[assess]['scope_id'],i,i)
    for z in l['activities']:subset(z['objective_ids'],l['learning_objective_ids'],z['activity_id'])
for o in ob.values():
    oid=o['objective_id'];l=ls[o['lesson_id']]
    ck(oid in l['learning_objective_ids'],oid);eq(o['unit_id'],l['unit_id'],oid)
    eq(o['cefr_level'],l['cefr_level'],oid);subset(o['knowledge_tags'],tg,oid)
    ck(o['description_en'] and o['description_vi'] and o['assessment_method'],oid)
    c=o['mastery_criteria']
    if c['type']=='rubric':
        ck(0<c['minimum']<=c['maximum'] and c['criterion_floor']>0,oid)
    else:
        ck(0<c['min_correct']<=c['sample_count'],oid)
for x in ab.values():
    aid=x['assessment_id'];ck(x['scope_id'] in scopes[x['scope_type']],aid)
    subset(x['objective_ids'],ob,aid);no_dups(x['objective_ids'],aid)
    eq(set(x['objective_ids']),{o for c in x['components'] for o in c['objective_ids']},aid)
    ck(math.isclose(sum(c['weight'] for c in x['components']),1,abs_tol=.0001),('component weights',aid))
    for c in x['components']:
        if 'lesson_id' in c:subset([c['lesson_id']],ls,aid)
        rubrics=[c['rubric']] if 'rubric' in c else [r['criteria'] for r in c.get('rubrics',[])]
        for rr in rubrics:
            eq(len(rr),4,aid);no_dups([r['criterion_id'] for r in rr],aid)
            ck(math.isclose(sum(r['weight'] for r in rr),1,abs_tol=.0001),('rubric weights',aid))
    eq(x['content_release_allowed'],False,aid)
g=ld('learning_graph/learning_graph.json')
nt={x['node_id']:x['type'] for x in g['nodes']}
eq(len(nt),len(g['nodes']),'graph duplicate node')
eq(set(nt),set(ls)|set(us)|set(ab)|set(ob),'graph expected nodes')
ed=g['edges'];et={(e['from_id'],e['to_id'],e['relation']) for e in ed}
eq(len(et),len(ed),'graph duplicate edges')
relations={'REQUIRES','BUILDS_ON','RELATED_TO','REVIEW_OF','REMEDIATES','ASSESSES'}
eq({x[2] for x in et},relations,'graph relations')
required={(i,p,'REQUIRES') for i,l in ls.items() for p in l['prerequisite_lesson_ids']}
eq({e for e in et if e[2]=='REQUIRES'},required,'requires parity')
eq({e for e in et if e[2]=='ASSESSES'},{(aid,o,'ASSESSES') for aid,v in ab.items() for o in v['objective_ids']},'assessment graph parity')
eq({x[1] for x in et if x[2]=='ASSESSES'},set(ob),'objective assessment coverage')
for l in ls.values():
    subset([(l['lesson_id'],r,'RELATED_TO') for r in l['related_lesson_ids']],et,l['lesson_id'])
for e in ed:
    ck(e['from_id'] in nt and e['to_id'] in nt and e['from_id']!=e['to_id'],e)
    eq(e['is_hard'],e['relation']=='REQUIRES',e)
    if e['relation']=='REQUIRES':eq((nt[e['from_id']],nt[e['to_id']]),('lesson','lesson'),e)
with (R/'learning_graph/learning_graph.csv').open(encoding='utf-8',newline='') as f:
    csv_edges=list(csv.DictReader(f))
eq(csv_edges,[{**e,'is_hard':str(e['is_hard']).lower()} for e in ed],'CSV / JSON graph parity')
pr=ld('learning_graph/prerequisites.json')
eq(pr['lessons'],{k:v['prerequisite_lesson_ids'] for k,v in ls.items()},'prereq parity')
eq(pr['units'],{k:v['prerequisite_units'] for k,v in us.items()},'unit prereq parity')
eq(len(dag(pr['lessons'])),len(ls),'reachable lessons');eq(len(dag(pr['units'])),len(us),'reachable units')
for ppd in pp.values():
    p=ppd['profile_id'];ck(ppd['synthetic'],p);subset(ppd['completed_lesson_ids'],ls,p)
    for obs in ppd['objective_observations']+ppd['due_reviews']:subset([obs['objective_id']],ob,p)
    earlier=set(ppd['completed_lesson_ids']);gate=ppd['expected_gate']
    rem=ppd['max_practice_minutes']-sum(r['estimated_minutes'] for r in ppd['due_reviews'])
    eq(rem,gate['spendable_minutes_after_due_review'],p)
    use=gate['candidate_lesson_id'];seen=set()
    while set(pr['lessons'][use])-earlier:
        ck(use not in seen,p);seen.add(use)
        use=next(x for x in pr['lessons'][use] if x not in earlier)
    eq(use,gate['eligible_lesson_id'],p)
    ck(min(z['estimated_minutes'] for z in ls[use]['activities'])<=rem,p)
expected_budgets={15,30,45,60}
eq({v['available_minutes'] for v in plans.values()},expected_budgets,'plan budgets')
for pl in plans.values():
    done=set()
    for step in pl['lesson_steps']:
        lid=step['lesson_id'];l=ls[lid]
        subset(pr['lessons'][lid],done,pl['plan_id'])
        subset(step['activity_ids'],{z['activity_id'] for z in l['activities']},lid)
        ck(step['minutes']>0,lid);eq(step['minutes'],sum(act[i]['estimated_minutes'] for i in step['activity_ids']),lid)
        if step['mode']=='full_with_evidence_check':
            done.add(lid);eq(step['minutes'],l['estimated_minutes'],lid)
        else:ck(step['minutes']<l['estimated_minutes'],lid)
    eq(sum(s['minutes'] for s in pl['lesson_steps'])+pl['reserve_minutes'],pl['available_minutes'],pl['plan_id'])
rag=ld('rag/content_link_plan.json');eq(len(rag),8,'RAG families')
for r in rag:
    eq(r['indexed'],False,r['family'])
    for x in r['planned_links']:
        l=ls[x['lesson_id']];ck(x['objective_ids'],r['family']);subset(x['objective_ids'],l['learning_objective_ids'],r['family']);subset(x['knowledge_tags'],l['knowledge_tags'],r['family'])
expected_formats={
 'listening':{'Form Completion','Note Completion','Multiple Choice','Matching','Map Labelling','Sentence Completion'},
 'reading':{'True/False/Not Given','Yes/No/Not Given','Matching Headings','Matching Information','Multiple Choice','Summary Completion','Sentence Completion'},
 'speaking':{'Speaking Part 1','Speaking Part 2','Speaking Part 3'},
 'writing':{'Writing Task 1','Writing Task 2'}}
coverage={x:sorted({v for l in ls.values() if l['course_id']=='course.ia' and l['primary_skill']==x for v in l['task_formats']}) for x in expected_formats}
for sk in expected_formats: subset(expected_formats[sk],coverage[sk],sk)
eq(ab['assess.level.i65.exit']['estimated_minutes'],174,'exit checkpoint minutes')
eq(sum(c['estimated_minutes'] for c in ab['assess.level.i65.exit']['components'] if not c.get('excluded_from_timed_simulation')),174,'timed component sum')
# Neither assets nor a phase 3 migration belong to this package.
bad_ext={'.sql','.mp3','.wav','.ogg','.m4a','.parquet','.sqlite','.env'}
ck(not [p for p in R.rglob('*') if p.is_file() and p.suffix.lower() in bad_ext],'out of scope artifact')
counts=dict(courses=len(cs),levels=len(lv),units=len(us),lessons=len(ls),objectives=len(ob),knowledge_tags=len(tg),activities=len(act),assessments=len(ab),graph_nodes=len(nt),graph_edges=len(ed),hard_prerequisites=len(required),reachable_lessons=len(dag(pr['lessons'])),synthetic_profiles=len(pp),daily_plans=len(plans),rag_families=len(rag),dangling_references=0,hard_cycles=0,duplicate_ids=0)
print(json.dumps({'status':'PASS','counts':counts,'units_per_level':levels_expected,'edges_per_relation':dict(C.Counter(x['relation'] for x in ed)),'ielts_formats':coverage,'negative_tests':negative},ensure_ascii=False,indent=2))

