import json
from pathlib import Path
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent
def adb(*args):
    return subprocess.run(['adb', '-s', 'emulator-5554', *args], check=True, capture_output=True)

tag = sys.argv[1]
action = sys.argv[2:]
if action:
    if action[0] == 'tap':
        adb('shell', 'input', 'tap', *action[1:])
    elif action[0] == 'back':
        adb('shell', 'input', 'keyevent', '4')
    elif action[0] == 'swipe':
        adb('shell', 'input', 'swipe', *action[1:])
    elif action[0] == 'type':
        value = ' '.join(action[1:])
        if not re.fullmatch(r'[A-Za-z0-9 ,.?!-]+', value):
            raise ValueError('Only bounded ASCII test input accepted')
        adb('shell', 'input', 'text', value.replace(' ', '%s'))
    else:
        raise ValueError('Unsupported action')
    time.sleep(0.7)
adb('shell', 'uiautomator', 'dump', '/sdcard/walkthrough.xml')
xml_path = ROOT / f'walkthrough-20261229-{tag}.xml'
adb('pull', '/sdcard/walkthrough.xml', str(xml_path))
(ROOT / f'walkthrough-20261229-{tag}.png').write_bytes(adb('exec-out', 'screencap', '-p').stdout)
nodes = []
for node in ET.parse(xml_path).iter('node'):
    label = node.get('text') or node.get('content-desc')
    if not label and node.get('class') == 'android.widget.EditText':
        label = '<text input>'
    if not label:
        continue
    label = re.sub(r'[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}', '[email omitted]', label)
    if len(label) > 420:
        label = label[:420] + '...'
    nodes.append({'label': label, 'bounds': node.get('bounds'), 'enabled': node.get('enabled'), 'click': node.get('clickable')})
sys.stdout.reconfigure(encoding='utf-8')
print('SCREEN: ' + tag)
ime = adb('shell', 'dumpsys', 'input_method').stdout.decode('utf-8', errors='replace')
print('KEYBOARD: ' + str('mInputShown=true' in ime))
for node in nodes:
    print(node['label'].replace('\n', ' / ') + ' | ' + str(node['bounds']) + (' | disabled' if node['enabled'] == 'false' else ''))
