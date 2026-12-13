"""Read-only, offline review checks. Run with the review venv, Python -B -X utf8.

Writes evidence only beside this script; never imports content into a database.
"""
import collections
import csv
import hashlib
import json
import pathlib
import subprocess
import sys
import time

APP = pathlib.Path(__file__).resolve().parents[2]
ROOT = APP / 'scratch/worktrees/dataset/studydeck-data'
OUT = pathlib.Path(__file__).parent / 'evidence'
sys.path.insert(0, str(ROOT / 'validators'))
from validate_dataset import Engine, read, record_checksum


def save(name, value):
    (OUT / name).write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def run(name, args):
    start = time.perf_counter()
    result = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, encoding='utf-8')
    (OUT / (name + '.txt')).write_text(result.stdout + result.stderr, encoding='utf-8')
    return dict(name=name, command=args, exit_code=result.returncode,
                seconds=round(time.perf_counter()-start, 3))


def main():
    OUT.mkdir(exist_ok=True)
    executions = [run('validator-utf8-tzdata', [sys.executable, '-B', '-X', 'utf8', 'validators/validate_dataset.py']),
                  run('unittest-utf8-tzdata', [sys.executable, '-B', '-X', 'utf8', '-m', 'unittest', 'discover', '-s', 'tests', '-v'])]
    save('executions.json', executions)
    save('python-environment.json', {'python': sys.version, 'packages': subprocess.check_output(
        [sys.executable, '-m', 'pip', 'freeze'], text=True).splitlines()})
    manifest = read(ROOT / 'DATASET_MANIFEST.json')
    excluded = {'DATASET_MANIFEST.json', 'quality_reports/PHASE_3_VALIDATION_REPORT.md',
                'quality_reports/PHASE_3_VALIDATION_REPORT.json'}
    actual = {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
              for p in ROOT.rglob('*') if p.is_file() and '__pycache__' not in p.parts}
    save('independent-manifest.json', {
        'actual_files': len(actual), 'manifest_paths': len(manifest['file_paths']),
        'duplicates': len(manifest['file_paths'])-len(set(manifest['file_paths'])),
        'missing': sorted(set(manifest['file_paths'])-actual.keys()),
        'unlisted': sorted(actual.keys()-set(manifest['file_paths'])-excluded),
        'checksum_mismatches': [p for p,h in manifest['file_checksums'].items() if actual.get(p)!=h],
        'excluded_file_hashes': {p:actual[p] for p in sorted(excluded)},
        'versions': {k:v for k,v in manifest.items() if k.endswith('_version')},
        'git_tree': subprocess.check_output(['git','-C',str(ROOT.parent),'rev-parse','HEAD^{tree}'],text=True).strip()})
    engine = Engine(ROOT)
    save('schema-inventory.json', {name: {'id':s['$id'], 'required':s.get('required',[]),
        'properties':s.get('properties',{}), 'variants':len(s.get('oneOf',[])), 'definition':s}
        for name,s in engine.sch.items()})
    graph=read(ROOT/'learning_graph/learning_graph.json')
    nodes={n['node_id']:n for n in graph['nodes']}
    requires=collections.defaultdict(set)
    dangling=[]
    for e in graph['edges']:
        if e['from_id'] not in nodes or e['to_id'] not in nodes: dangling.append(e)
        if e['relation']=='REQUIRES': requires[e['from_id']].add(e['to_id'])
    remaining={n for n,v in nodes.items() if v['type']=='lesson'}
    reached=set()
    while remaining:
        ready={n for n in remaining if requires[n]<=reached}
        if not ready: break
        reached.update(ready)
        remaining-=ready
    save('independent-graph.json', {'nodes':len(graph['nodes']), 'duplicate_nodes':len(graph['nodes'])-len(nodes),
        'edges':len(graph['edges']), 'relations':dict(collections.Counter(e['relation'] for e in graph['edges'])),
        'dangling':dangling, 'reachable_lessons':len(reached),'cycle_or_blocked_nodes':sorted(remaining),
        'catalogs':{k:{'count':len(v),'review_status':dict(collections.Counter(x.get('review_status','ABSENT') for x in v.values())),
                       'readiness':dict(collections.Counter(x.get('content_readiness',x.get('readiness','ABSENT')) for x in v.values()))}
                    for k,v in engine.cat.items()}})
    with (ROOT/'handover/DATABASE_MAPPING.csv').open(encoding='utf-8-sig',newline='') as f:
        rows=list(csv.DictReader(f))
    save('mapping-rows.json',rows)
    vectors=[]
    for value in [{'metadata':{'checksum':'excluded'}, 'text':'Tiếng Việt'},
                  {'metadata':{}, 'value':1.0}, {'metadata':{}, 'value':1},
                  {'metadata':{}, 'text':'é'}, {'metadata':{}, 'text':'e\u0301'}]:
        vectors.append({'record':value,'hash':record_checksum(value)})
    save('canonical-vectors.json',vectors)
    print(json.dumps({'runs':executions,'schemas':len(engine.sch),'mapping_rows':len(rows),
                      'graph_reachable':len(reached)},indent=2))


if __name__ == '__main__':
    main()
