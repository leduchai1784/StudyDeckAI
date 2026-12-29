import importlib.util
from pathlib import Path
import re
import subprocess
import time
import xml.etree.ElementTree as ET

def adb(*args):
    return subprocess.run(['adb','-s','emulator-5554',*args],check=True,capture_output=True)
def center(node):
    x1,y1,x2,y2=map(int,re.findall(r'\d+',node.get('bounds')))
    return str((x1+x2)//2),str((y1+y2)//2)
def label(node):
    return node.get('text') or node.get('content-desc') or ''
previous=None
for step in range(55):
    adb('shell','uiautomator','dump','/sdcard/walkthrough-batch.xml')
    xml=adb('shell','cat','/sdcard/walkthrough-batch.xml').stdout
    nodes=list(ET.fromstring(xml).iter('node'))
    heading=next((label(n) for n in nodes if label(n).startswith('CÂU ')),None)
    if heading==previous:
        print('STOP unchanged question',heading,flush=True); break
    previous=heading
    options=[n for n in nodes if label(n).startswith('A.') and n.get('enabled')=='true']
    nexts=[n for n in nodes if label(n)=='Câu tiếp theo' and n.get('enabled')=='true']
    if not heading or not options:
        print('STOP expected grammar controls missing',heading,flush=True); break
    adb('shell','input','tap',*center(options[0]))
    print('TEST selection A:',heading,flush=True)
    if not nexts:
        print('STOP before final submission',flush=True); break
    adb('shell','input','tap',*center(nexts[0]))
    time.sleep(.15)
