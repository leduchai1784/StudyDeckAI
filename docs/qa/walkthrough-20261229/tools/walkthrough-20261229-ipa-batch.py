import re, subprocess, time, xml.etree.ElementTree as ET
def adb(*args):
    return subprocess.run(['adb','-s','emulator-5554',*args],check=True,capture_output=True)
def observe():
    adb('shell','uiautomator','dump','/sdcard/walkthrough-batch.xml')
    return list(ET.fromstring(adb('shell','cat','/sdcard/walkthrough-batch.xml').stdout).iter('node'))
def label(n): return n.get('text') or n.get('content-desc') or ''
def bounds(n): return tuple(map(int,re.findall(r'\d+',n.get('bounds'))))
def tap(n):
    x1,y1,x2,y2=bounds(n); adb('shell','input','tap',str((x1+x2)//2),str((y1+y2)//2))
for index in range(9):
    current=observe()
    play=[n for n in current if label(n)=='Nghe từ cần chọn']
    if len(play)!=1: print('STOP expected play control missing',flush=True);break
    tap(play[0]);time.sleep(.7)
    ready=observe()
    if not any(label(n)=='Nghe lại đề' for n in ready):
        print('STOP sample not heard',flush=True);break
    options=[n for n in ready if n.get('clickable')=='true' and bounds(n)[1]>1100 and bounds(n)[3]<2200 and '/' in label(n)]
    if not options: print('STOP expected choice missing',flush=True);break
    tap(options[0]);time.sleep(.2)
    answered=observe()
    nexts=[n for n in answered if label(n) in ['Câu tiếp theo','Xem kết quả'] and n.get('enabled')=='true']
    if len(nexts)!=1: print('STOP next unavailable',flush=True);break
    print('TEST IPA first choice',index+2,label(nexts[0]).encode('unicode_escape').decode(),flush=True)
    final=label(nexts[0])=='Xem kết quả'
    tap(nexts[0]);time.sleep(.3)
    if final: print('Reached IPA results',flush=True);break
