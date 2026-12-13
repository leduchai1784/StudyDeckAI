"""Review prototypes only: SQLite identity invariants and adversarial schema cases."""
import copy
import json
import pathlib
import sqlite3
import sys
import time

APP=pathlib.Path(__file__).resolve().parents[2]
ROOT=APP/'scratch/worktrees/dataset/studydeck-data'
sys.path.insert(0,str(ROOT/'validators'))
from validate_dataset import Engine,read,record_checksum

started=time.perf_counter()
db=sqlite3.connect(':memory:')
db.executescript('''PRAGMA foreign_keys=ON;
CREATE TABLE content(id TEXT PRIMARY KEY,version TEXT,hash TEXT);
CREATE TABLE mapping(namespace TEXT,entity TEXT,external TEXT,internal TEXT REFERENCES content(id),
 PRIMARY KEY(namespace,entity,external),UNIQUE(namespace,entity,internal));
CREATE TABLE progress(owner TEXT,content_id TEXT REFERENCES content(id),completed INTEGER);''')
checks=[]
def check(name,fn):
    try: fn();checks.append({'name':name,'pass':True})
    except Exception as exc: checks.append({'name':name,'pass':False,'error_type':type(exc).__name__})
def require(value):
    if not value: raise AssertionError()
def import_one(external,internal,version,hash_value):
    row=db.execute('select internal from mapping where namespace=? and entity=? and external=?',('studydeck','lesson',external)).fetchone()
    if row and row[0]!=internal: raise ValueError('identity conflict')
    db.execute('insert into content values(?,?,?) on conflict(id) do update set version=excluded.version,hash=excluded.hash',(internal,version,hash_value))
    db.execute('insert into mapping values(?,?,?,?) on conflict(namespace,entity,external) do nothing',('studydeck','lesson',external,internal))
def first():
    with db: import_one('lesson.a','existing-uuid','1.0.0','hash1')
    require(db.execute('select count(*) from content').fetchone()[0]==1)
check('first_import',first)
check('repeat_import_idempotent',first)
def update():
    with db: import_one('lesson.a','existing-uuid','1.0.1','hash2')
    require(db.execute('select version from content').fetchone()[0]=='1.0.1')
check('new_content_version_same_identity',update)
check('preexisting_mapping_reused',lambda:require(db.execute('select internal from mapping').fetchone()[0]=='existing-uuid'))
def conflict():
    try:
        with db: import_one('lesson.a','different-uuid','1.0.0','hash3')
    except ValueError: return
    raise AssertionError()
check('identity_conflict_rejected',conflict)
def invalid_ref():
    try:
        with db: db.execute('insert into progress values(?,?,?)',('A','missing',1))
    except sqlite3.IntegrityError: return
    raise AssertionError()
check('invalid_reference_rejected',invalid_ref)
def rollback():
    before=db.execute('select * from content').fetchall()
    try:
        with db:
            import_one('lesson.b','new-uuid','1.0.0','hash4')
            raise ValueError()
    except ValueError: pass
    require(db.execute('select * from content').fetchall()==before)
check('atomic_rollback',rollback)
def preserve():
    with db: db.execute('insert into progress values(?,?,?)',('A','existing-uuid',1))
    before=db.execute('select * from progress').fetchall()
    with db: import_one('lesson.a','existing-uuid','1.0.2','hash5')
    require(db.execute('select * from progress').fetchall()==before)
check('progress_preserved',preserve)
engine=Engine(ROOT)
cases=read(ROOT/'examples/valid/contract_cases.json')
case=next(c for c in cases if c['case_id']=='rag-lineage-and-abstention')
probes=[]
for field,value in [('review_status','APPROVED'),('content_version','9.0.0'),('topic','tag.topic.unknown')]:
    records=copy.deepcopy(case['records'])
    records[0]['record'][field]=value
    records[0]['record']['metadata']['checksum']=record_checksum(records[0]['record'])
    errors=engine.bundle(records,'fixture')
    probes.append({'name':'rag_inconsistent_'+field,'expected':'REJECT','errors':errors,'pass':bool(errors)})
result={'seconds':round(time.perf_counter()-started,3),'identity_prototype':checks,'schema_negative_probes':probes,
        'limits':'SQLite model is NOT PostgreSQL import/concurrency or user-device progress migration. RAG probes use fixture mode, not a demonstrated production bypass.'}
path=pathlib.Path(__file__).parent/'evidence/contract-probes.json'
path.write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8')
print(json.dumps(result,indent=2))
