import os,re,subprocess,sys,xml.etree.ElementTree as E
from pathlib import Path
root=Path(__file__).resolve().parent
base=root/'walkthrough-20261229.py'
def step(tag,*action):
 r=subprocess.run([sys.executable,str(base),tag,*action],capture_output=True,encoding='utf-8',env={**os.environ,'PYTHONIOENCODING':'utf-8'})
 if r.returncode: raise RuntimeError(r.stderr)
 nodes=list(E.parse(root/f'walkthrough-20261229-{tag}.xml').iter('node'))
 return nodes
def label(n): return n.get('text') or n.get('content-desc') or ''
def tap(nodes,pattern,tag):
 found=[n for n in nodes if re.fullmatch(pattern,label(n)) and n.get('enabled')=='true']
 if len(found)!=1: raise RuntimeError(f'Need one enabled {pattern}: {len(found)}')
 x1,y1,x2,y2=map(int,re.findall(r'\d+',found[0].get('bounds')))
 return step(tag,'tap',str((x1+x2)//2),str((y1+y2)//2))
for i in range(int(sys.argv[1])):
 nodes=step(f'all-entry-batch-{sys.argv[2]}-{i}-before')
 q=next((label(n) for n in nodes if re.fullmatch(r'Câu \d+/12',label(n))),None)
 if q is None: print('STOP: no entry question'); break
 print(q,flush=True)
 nodes=tap(nodes,r'A\n.+',f'all-entry-batch-{sys.argv[2]}-{i}-selected')
 if not any(label(n)=='Tiếp tục' and n.get('enabled')=='true' for n in nodes):
  print('STOP: next unavailable; inspect audio/final state',flush=True); break
 nodes=tap(nodes,r'Tiếp tục',f'all-entry-batch-{sys.argv[2]}-{i}-next')
 print('Advanced',flush=True)
