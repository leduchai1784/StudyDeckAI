import re,subprocess,sys,time
from pathlib import Path
import xml.etree.ElementTree as E
root=Path(__file__).parent
counter=0
def adb(*args):
 return subprocess.run(['adb','-s','emulator-5554',*args],check=True,capture_output=True).stdout
def nodes():
 global counter
 adb('shell','uiautomator','dump','/sdcard/walkthrough-translation-batch.xml')
 raw=adb('shell','cat','/sdcard/walkthrough-translation-batch.xml')
 p=root/f'walkthrough-20261229-translation-full-{sys.argv[2]}-{counter}'
 p.with_suffix('.xml').write_bytes(raw)
 p.with_suffix('.png').write_bytes(adb('exec-out','screencap','-p'))
 counter+=1
 return list(E.fromstring(raw).iter('node'))
def label(n): return n.get('text') or n.get('content-desc') or ''
def tap(n):
 a,b,c,d=map(int,re.findall(r'\d+',n.get('bounds')))
 adb('shell','input','tap',str((a+c)//2),str((b+d)//2))
 time.sleep(.25)
def exact(ns,text):
 found=[n for n in ns if label(n)==text and n.get('enabled')=='true']
 if len(found)!=1: raise RuntimeError(f'Expected one enabled {text}, got {len(found)}')
 return found[0]
for i in range(int(sys.argv[1])):
 ns=nodes()
 q=next((label(n) for n in ns if re.fullmatch(r'\d+/12',label(n))),None)
 if q is None: print('STOP no 12-paragraph practice counter',flush=True);break
 fields=[n for n in ns if n.get('class')=='android.widget.EditText']
 if len(fields)!=1: raise RuntimeError('Unexpected field count')
 tap(fields[0]); adb('shell','input','text','UX%sreview%stest%sresponse.'); adb('shell','input','keyevent','4')
 ns=nodes(); tap(exact(ns,'Gửi bản dịch'))
 ns=nodes()
 if not any(label(n).startswith('Đối chiếu bản dịch tham khảo') for n in ns):
  raise RuntimeError('Feedback not observed')
 print(f'UX test response submitted at {q}; reference comparison observed',flush=True)
 name='Tổng kết' if q=='12/12' else 'Đoạn sau'
 tap(exact(ns,name))
 if name=='Tổng kết': print('Opened summary',flush=True);break
