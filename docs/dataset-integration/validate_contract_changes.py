"""Reproduce dataset gaps and exercise application guard + proposed contracts."""
import copy
import json
from pathlib import Path
import sys
from jsonschema import Draft202012Validator, FormatChecker

APP=Path(__file__).resolve().parents[2]
ROOT=APP/'scratch/worktrees/dataset/studydeck-data'
sys.path.insert(0,str(ROOT/'validators'))
sys.path.insert(0,str(APP/'tool'))
from validate_dataset import Engine,read,record_checksum
from dataset_contract_guard import rag_errors

engine=Engine(ROOT)
original=next(x for x in read(ROOT/'examples/valid/contract_cases.json') if x['case_id']=='rag-lineage-and-abstention')
proposals=Path(__file__).parent/'contract-proposals'
fixtures=[];checks=[]
for field,value in [('review_status','APPROVED'),('content_version','9.0.0'),('topic','tag.topic.unknown')]:
    records=copy.deepcopy(original['records'])
    records[0]['record'][field]=value
    records[0]['record']['metadata']['checksum']=record_checksum(records[0]['record'])
    upstream=engine.bundle(records,'fixture')
    guard=rag_errors(records,tag_ids=set(engine.cat['knowledge_tags']),source_status=engine.source_registry)
    fixtures.append({'case_id':'reviewer-rag-'+field,'records':records,'expected':'REJECT','mode':'fixture'})
    checks.append({'name':field,'dataset_rejected':bool(upstream),'guard_rejected':bool(guard),'guard_codes':guard})
(proposals/'rag-semantic-fixtures.json').write_text(json.dumps(fixtures,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
agent=[]
for fixture in read(proposals/'agent-fixtures.json'):
    definition=read(proposals/(fixture['schema']+'.schema.json'))
    Draft202012Validator.check_schema(definition)
    errors=list(Draft202012Validator(definition,format_checker=FormatChecker()).iter_errors(fixture['value']))
    agent.append({'name':fixture['name'],'pass':(not errors)==fixture['valid']})
report={'rag_probes':checks,'agent_proposal_fixtures':agent,
        'dataset_status':'PENDING_DOTS; current pinned validator still accepts three inconsistent records',
        'runtime_agent_tools':'NOT_IMPLEMENTED; schema fixture PASS is not authorization verification'}
(Path(__file__).parent/'evidence/phase3_6/contract-after.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
print(json.dumps(report,indent=2))
if not all(x['guard_rejected'] for x in checks) or not all(x['pass'] for x in agent):
    raise SystemExit(1)
