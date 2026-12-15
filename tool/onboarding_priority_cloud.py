"""Bounded owner-authorized onboarding contract query. Never prints credentials or rows."""
import argparse
import json
import subprocess
import shutil
import hashlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
def query(path):
    assert (ROOT/'supabase/.temp/project-ref').read_text().strip() == 'sxrbxlsuuqidjrpgzxwb'
    result = subprocess.run([shutil.which('npx.cmd') or 'npx','--offline','--yes','--package','supabase@2.79.0','supabase','db','query','--linked','--file',str(path)],cwd=ROOT,capture_output=True,text=True,encoding='utf-8',errors='replace',timeout=120)
    if result.returncode: raise RuntimeError(f'Cloud query failed (exit {result.returncode}); no raw connection output printed')
    start=result.stdout.find('{')
    if start < 0: raise RuntimeError('Uncertain Cloud response; do not replay a mutation')
    return json.JSONDecoder().raw_decode(result.stdout[start:])[0]

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('mode',choices=['preflight','apply','verify'])
    parser.add_argument('--sha256')
    args=parser.parse_args()
    receipt=query(ROOT/'supabase/tests/onboarding_priority_preflight.sql')
    before=receipt['rows'][0]['metadata']
    migration=ROOT/'supabase/migrations/20261215142040_onboarding_practice_priority.sql'
    if args.mode=='preflight':
        (ROOT/'scratch/priority-preflight.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2),encoding='utf-8')
        print(json.dumps(receipt,ensure_ascii=False));return
    if args.mode=='apply':
        digest=hashlib.sha256(migration.read_bytes()).hexdigest()
        if digest!=args.sha256: raise RuntimeError('Reviewed migration hash mismatch')
        reviewed=json.loads((ROOT/'scratch/priority-preflight.json').read_text(encoding='utf-8'))['rows'][0]['metadata']
        for key in ['functions','constraints','grants','learner_rows','learner_hash','rls','columns']:
            if before[key]!=reviewed[key]: raise RuntimeError('Cloud changed since review: '+key)
        sql=migration.read_text(encoding='utf-8')
        assert sql.count('commit;')==1
        assert '$priority_migration_source$' not in sql
        ledger="insert into supabase_migrations.schema_migrations(version,name,statements) values ('20261215142040','onboarding_practice_priority',array[$priority_migration_source$"+sql+"$priority_migration_source$]);\n"
        apply_path=ROOT/'scratch/priority-apply-reviewed.sql'
        apply_path.write_text(sql.replace('commit;',ledger+'commit;'),encoding='utf-8')
        query(apply_path)
    after=query(ROOT/'supabase/tests/onboarding_priority_preflight.sql')['rows'][0]['metadata']
    for key in ['learner_rows','learner_hash','rls','grants','columns','constraints']:
        if before[key]!=after[key]: raise RuntimeError('Protected metadata/learner change: '+key)
    verification=query(ROOT/'supabase/tests/onboarding_priority_verify.sql')
    if not verification.get('rows') or any(value is not True for row in verification['rows'] for value in row.values()):
        raise RuntimeError('Postflight contract checks failed; investigate without replay/rollback')
    result={'status':'APPLIED_AND_VERIFIED' if args.mode=='apply' else 'VERIFIED',
      'learner_rows_unchanged':True,'rls_grants_unchanged':True,
      'checks':verification['rows']}
    (ROOT/'scratch/priority-cloud-result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
    print(json.dumps(result,ensure_ascii=False))
if __name__=='__main__': main()
