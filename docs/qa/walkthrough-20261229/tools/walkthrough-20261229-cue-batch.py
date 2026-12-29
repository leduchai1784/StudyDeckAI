import sys
import re
import subprocess
import time
from pathlib import Path
import xml.etree.ElementTree as ET

def adb(*args):
    return subprocess.run(['adb','-s','emulator-5554',*args],check=True,capture_output=True)
observed = 0
def nodes():
    global observed
    adb('shell','uiautomator','dump','/sdcard/walkthrough-batch.xml')
    data=adb('shell','cat','/sdcard/walkthrough-batch.xml').stdout
    tag = Path(__file__).parent / f'walkthrough-20261229-all-cue-batch-{sys.argv[2]}-{observed}'
    tag.with_suffix('.xml').write_bytes(data)
    tag.with_suffix('.png').write_bytes(adb('exec-out','screencap','-p').stdout)
    observed += 1
    return list(ET.fromstring(data).iter('node'))
def center(node):
    x1,y1,x2,y2=map(int,re.findall(r'\d+',node.get('bounds')))
    return str((x1+x2)//2),str((y1+y2)//2)
def label(node):
    return node.get('text') or node.get('content-desc') or ''
for step in range(int(sys.argv[1])):
    current=nodes()
    fields=[n for n in current if n.get('class')=='android.widget.EditText']
    if len(fields)!=1:
        print('STOP unexpected editor count',len(fields),flush=True);break
    adb('shell','input','tap',*center(fields[0]))
    adb('shell','input','text','UX%sreview%stest%sPart%s2%sand%s3%sresponse.')
    adb('shell','input','keyevent','4')
    time.sleep(.3)
    after=nodes()
    buttons=[n for n in after if label(n).startswith('Xác nhận &') and n.get('enabled')=='true']
    if len(buttons)!=1:
        print('STOP confirmation unavailable',flush=True);break
    action=label(buttons[0])
    print('TEST text confirmation',step+1,action.encode('unicode_escape').decode(),flush=True)
    adb('shell','input','tap',*center(buttons[0]))
    time.sleep(.4)
    if 'tổng kết' in action:
        print('Reached final summary',flush=True);break
