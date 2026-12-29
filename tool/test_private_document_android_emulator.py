"""Real Android SAF chooser + exact synthetic retrieval validation (offline).

Only local emulator UI interactions and fixture logs. No user file, login,
provider, live URL, or external account. Failure is never a pass.
"""
import json
from pathlib import Path
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
import zipfile

output = Path(sys.argv[1])
output.mkdir(parents=True, exist_ok=True)
ground_truth = json.loads(Path("tool/private_document_android_eval_ground_truth.json").read_text())
assert len(ground_truth) == 16
assert sum(bool(c["expected"]) for c in ground_truth) == 8
assert sum(len(c["expected"]) for c in ground_truth) == 9

files = output / "synthetic-files"
files.mkdir(exist_ok=True)
(files / "studydeck-eval-science.txt").write_text(
    "Photosynthesis converts light into chemical energy.\n\n"
    "Mitochondria release usable energy.\n\nRoots absorb water from soil.",
    encoding="utf-8")
parts = {
    "[Content_Types].xml": '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>',
    "_rels/.rels": '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="r1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>',
    "word/document.xml": '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>'
        '<w:p><w:r><w:t>Past Simple describes completed events.</w:t></w:r></w:p><w:p/>'
        '<w:p><w:r><w:t>Present Perfect links earlier actions to now.</w:t></w:r></w:p>'
        '<w:p><w:r><w:t>Modal verbs express possibility.</w:t></w:r></w:p></w:body></w:document>',
}
with zipfile.ZipFile(files / "studydeck-eval-grammar.docx", "w", zipfile.ZIP_STORED) as archive:
    for name, content in parts.items():
        archive.writestr(name, content)

def adb(*args, timeout=25):
    return subprocess.check_output(["adb", *args], timeout=timeout)

def shell(*args, timeout=25):
    return adb("shell", *args, timeout=timeout).decode(errors="replace").strip()

def dump():
    # A failed UI dump must never leave an old hierarchy eligible for tap.
    shell("rm", "-f", "/sdcard/studydeck-document-eval.xml")
    shell("uiautomator", "dump", "/sdcard/studydeck-document-eval.xml")
    raw = adb("exec-out", "cat", "/sdcard/studydeck-document-eval.xml")
    return ET.fromstring(raw), raw

def wait_for(predicate, timeout=90):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            root, raw = dump()
            result = predicate(root, raw)
            if result is not None:
                return result
        except (subprocess.SubprocessError, ET.ParseError):
            pass
        time.sleep(1)
    raise AssertionError("Expected live UI state not observed")

def labels(node):
    return {node.get("text",""), node.get("content-desc","")}

def matching(root, label, package):
    return [node for node in root.iter("node") if label in labels(node)
            and package(node.get("package",""))]

app = lambda package: package == "com.example.studydeck_ai"
documents = lambda package: package in ("com.google.android.documentsui",
                                        "com.android.documentsui")

def tap_unique(root, label, package):
    nodes = matching(root, label, package)
    if len(nodes) != 1:
        return False
    node = nodes[0]
    parents = {child: parent for parent in root.iter() for child in parent}
    # The file name text sits inside a clickable file tile on DocumentsUI.
    while node.get("clickable") != "true":
        if node not in parents:
            return False
        node = parents[node]
    if node.get("enabled") != "true" or not package(node.get("package","")):
        return False
    bounds = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds",""))
    if not bounds:
        return False
    x1, y1, x2, y2 = map(int, bounds.groups())
    if x2 <= x1 or y2 <= y1:
        return False
    shell("input","tap",str((x1+x2)//2),str((y1+y2)//2))
    return True

def save_observation(label, raw):
    (output / (label + ".xml")).write_bytes(raw)
    (output / (label + ".png")).write_bytes(adb("exec-out","screencap","-p"))

def choose(name):
    def open_button(root, raw):
        if tap_unique(root, "Choose synthetic document", app):
            return True
    wait_for(open_button)
    def picker_observed(root, raw):
        if any(documents(n.get("package","")) for n in root.iter("node")):
            save_observation("chooser-" + name, raw)
            return True
    wait_for(picker_observed)
    # First look for the exact visible file. If absent, use the observed
    # DocumentsUI root navigation and Downloads/Download folder, never
    # coordinate guesses or directly forged Activity results.
    def select_visible(root, raw):
        if tap_unique(root, name, documents):
            (output / ("selected-" + name + ".xml")).write_bytes(raw)
            return True
    try:
        wait_for(select_visible, timeout=8)
    except AssertionError:
        def open_roots(root, raw):
            if tap_unique(root, "Show roots", documents):
                return True
        wait_for(open_roots, timeout=25)
        def downloads(root, raw):
            if tap_unique(root, "Downloads", documents):
                return True
            for candidate in ("Internal storage","sdk_gphone64_x86_64"):
                if tap_unique(root, candidate, documents):
                    return "storage"
        location = wait_for(downloads, timeout=25)
        if location == "storage":
            wait_for(lambda root, raw: True if tap_unique(root,"Download",documents) else None,
                     timeout=25)
        wait_for(select_visible, timeout=30)
    def completed(root, raw):
        if matching(root,"Completed " + name,app):
            save_observation("completed-" + name,raw)
            return True
        if matching(root,"Fixture failed",app):
            raise AssertionError("Fixture rejected selected synthetic document")
    wait_for(completed, timeout=45)

assert shell("settings","get","global","airplane_mode_on") == "1"
# Both Wi-Fi and mobile data were disabled by the launcher. The isolated
# fixture contains no network transport. Check the settings explicitly.
assert shell("settings","get","global","wifi_on") == "0"
assert shell("settings","get","global","mobile_data") == "0"
shell("mkdir","-p","/sdcard/Download")
for file in files.iterdir():
    target = "/sdcard/Download/" + file.name
    adb("push",str(file),target)
    shell("am","broadcast","-a","android.intent.action.MEDIA_SCANNER_SCAN_FILE",
          "-d","file://" + target)
shell("wm","size","780x1688")
shell("wm","density","320")
adb("logcat","-c")
# Framework start status is not acceptance; live Flutter UI is required.
try:
    shell("am","start","-W","-n","com.example.studydeck_ai/.MainActivity",timeout=45)
except subprocess.TimeoutExpired:
    pass
wait_for(lambda root,raw: True if matching(root,"Benchmark ready",app) else None, timeout=150)
for name in ("studydeck-eval-science.txt","studydeck-eval-grammar.docx"):
    choose(name)

raw_logs=adb("logcat","-d","-s","flutter:I","*:S").decode(errors="replace")
events=[]
for line in raw_logs.splitlines():
    if "ANDROID_PRIVATE_DOC_EVAL " in line:
        events.append(json.loads(line.split("ANDROID_PRIVATE_DOC_EVAL ",1)[1]))
rows=[event for event in events if event.get("phase")=="case"]
completed=[event for event in events if event.get("phase")=="completed"]
assert len(completed)==2 and all(event["count"]==8 for event in completed)
assert len(rows)==16
observed={(r["file"],r["query"]):r for r in rows}
assert len(observed)==16
report=[]
for c in ground_truth:
    row=observed[(c["file"],c["query"])]
    report.append({**c,"actual":row["actual"],"elapsed_us":row["elapsed_us"],
                   "case_pass":row["actual"]==c["expected"]})
positive=[r for r in report if r["expected"]]
negative=[r for r in report if not r["expected"]]
metrics={
    "environment":"Android API 34 emulator; actual SAF chooser; airplane mode",
    "cases":len(report),"case_pass":sum(r["case_pass"] for r in report),
    "positive":len(positive),
    "hit_at_3":sum(any(hit in r["expected"] for hit in r["actual"]) for r in positive),
    "expected_citations":sum(len(r["expected"]) for r in report),
    "returned_citations":sum(len(r["actual"]) for r in report),
    "exact_citations":sum(sum(hit in r["expected"] for hit in r["actual"]) for r in report),
    "negative":len(negative),"abstained":sum(not r["actual"] for r in negative),
}
(output/"android-private-document-evaluation.json").write_text(
    json.dumps({"metrics":metrics,"cases":report},ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
print("ANDROID_PRIVATE_DOCUMENT_ACTUAL_EVALUATION "+json.dumps(metrics))
assert metrics["case_pass"]==metrics["cases"]
