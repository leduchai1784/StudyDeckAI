from pathlib import Path
import csv, json, hashlib, argparse
BASE='https://schemas.studydeck.invalid/v1/'
REPORTS={'DATASET_MANIFEST.json','quality_reports/PHASE_3_VALIDATION_REPORT.md','quality_reports/PHASE_3_VALIDATION_REPORT.json'}
def paths(root):
    return sorted(p.relative_to(root).as_posix() for p in root.rglob('*') if p.is_file() and '__pycache__' not in p.parts and p.relative_to(root).as_posix() not in REPORTS)
def build(root,stamp,base,snapshot,task0_head):
    files=paths(root)
    return {'dataset_name':'StudyDeck Master Dataset','dataset_version':'1.0.0','schema_version':'1.0.0','curriculum_version':'1.0.0','source_registry_version':'1.0.0','previous_dataset_version':'0.2.0','created_at':stamp,'entity_counts':{'sources':20,**snapshot['baseline_counts'],'schemas':snapshot['schema_count'],'fixtures':snapshot['fixture_tests']},'base_git_commit':base,'release_scope':'SCHEMA_REVIEW','file_paths':files,'file_checksums':{n:hashlib.sha256((root/n).read_bytes()).hexdigest() for n in files},'validation_status':snapshot['status'],'approval_status':'READY_FOR_CODEX_REVIEW','excluded_globs':sorted(REPORTS)}
def fields(schema,node,path='$',branch='',req='root'):
    if not isinstance(node,dict):return
    yield [schema,path,branch,req,node.get('type',''),node.get('$ref','').replace(BASE,''),json.dumps(node.get('enum',node.get('const','')),ensure_ascii=False),'; '.join(k+'='+str(node[k]) for k in ('format','minimum','maximum','minLength','minItems','maxItems','uniqueItems','pattern','additionalProperties') if k in node and not isinstance(node[k],dict))]
    for k,each in node.get('properties',{}).items():
        yield from fields(schema,each,path+'.'+k,branch,'required' if k in node.get('required',[]) else 'optional')
    if 'items' in node:yield from fields(schema,node['items'],path+'[]',branch,'item')
    if isinstance(node.get('additionalProperties'),dict):yield from fields(schema,node['additionalProperties'],path+'.{key}',branch,'map-value')
    for keyword in ('oneOf','anyOf','allOf'):
        for i,a in enumerate(node.get(keyword,[]),1):
            which=next((str(v['const']) for k,v in a.get('properties',{}).items() if k in ('activity_type','question_type','tool_name','kind','status','availability') and 'const' in v),str(i))
            yield from fields(schema,a,path,branch+f' / {keyword}[{which}]','variant')
if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--root',required=True,type=Path)
    p.add_argument('--validation',required=True,type=Path)
    p.add_argument('--created-at',required=True)
    p.add_argument('--base',required=True)
    p.add_argument('--baseline-head',required=True)
    a=p.parse_args()
    with (a.root/'handover/DATA_DICTIONARY.csv').open('w',encoding='utf-8-sig',newline='') as f:
        w=csv.writer(f);w.writerow(['schema','path','branch','required','type','reference','enum_or_const','constraints'])
        for s in sorted((a.root/'schemas').rglob('*.schema.json')):
            w.writerows(fields(s.relative_to(a.root/'schemas').as_posix(),json.loads(s.read_text())))
    snapshot=json.loads(a.validation.read_text())
    if snapshot['status']!='PASS':raise SystemExit('Do not release a failed validation snapshot.')
    result=build(a.root,a.created_at,a.base,snapshot,a.baseline_head)
    (a.root/'DATASET_MANIFEST.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    print(len(result['file_paths']))

