"""Actual Android API34 emulator, SAF and sealed local PDF.js parser.
Only generated documents and finite local results; not a learner or production test.
"""
import json
from pathlib import Path
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

output = Path(sys.argv[1])
output.mkdir(parents=True, exist_ok=True)
files = output / "synthetic-pdfs"
files.mkdir(exist_ok=True)

def pdf(pages, *, javascript=False, link=False):
    page_ids = [4 + 2*i for i in range(len(pages))]
    objects = {}
    action = " /OpenAction << /S /JavaScript /JS (app.launchURL\\(https://studydeck.invalid/fixture\\)) >>" if javascript else ""
    objects[1] = "<< /Type /Catalog /Pages 2 0 R" + action + " >>"
    objects[2] = "<< /Type /Pages /Count " + str(len(pages)) + " /Kids [" + " ".join(str(i)+" 0 R" for i in page_ids) + "] >>"
    objects[3] = "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"
    image_id = 4 + 2*len(pages)
    image_used = False
    for index, page in enumerate(pages):
        number = page_ids[index]
        image = page == "__scan__"
        image_used = image_used or image
        extra = " /XObject << /Im0 "+str(image_id)+" 0 R >>" if image else ""
        annotations = " /Annots [<< /Type /Annot /Subtype /Link /Rect [0 0 20 20] /A << /S /URI /URI (https://studydeck.invalid/fixture) >> >>]" if link else ""
        stream = "q 20 0 0 20 10 10 cm /Im0 Do Q" if image else "" if page is None else "BT /F1 12 Tf 20 100 Td ("+page+") Tj ET"
        objects[number] = "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Resources << /Font << /F1 3 0 R >>"+extra+" >> /Contents "+str(number+1)+" 0 R"+annotations+" >>"
        objects[number+1] = "<< /Length "+str(len(stream))+" >>\nstream\n"+stream+"\nendstream"
    if image_used:
        rgb = "FF0000>"
        objects[image_id] = "<< /Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /ASCIIHexDecode /Length "+str(len(rgb))+" >>\nstream\n"+rgb+"\nendstream"
    doc = "%PDF-1.7\n"
    offsets = []
    for i in range(1, len(objects)+1):
        offsets.append(len(doc))
        doc += str(i)+" 0 obj\n"+objects[i]+"\nendobj\n"
    xref = len(doc)
    doc += "xref\n0 "+str(len(objects)+1)+"\n0000000000 65535 f \n"
    doc += "".join(f"{value:010d} 00000 n \n" for value in offsets)
    doc += "trailer\n<< /Size "+str(len(objects)+1)+" /Root 1 0 R >>\nstartxref\n"+str(xref)+"\n%%EOF\n"
    return doc.encode("ascii")

base = pdf(["First source page.",None,"Third source page."])
(files / "pdf-fixture-text.pdf").write_bytes(base)
(files / "pdf-fixture-repeat.pdf").write_bytes(base)
(files / "pdf-fixture-linked.pdf").write_bytes(pdf(["First source page.",None,"Third source page."],link=True))
(files / "pdf-fixture-scan.pdf").write_bytes(pdf(["__scan__"]))
(files / "pdf-fixture-active.pdf").write_bytes(pdf(["Active document."],javascript=True))
(files / "pdf-fixture-many.pdf").write_bytes(pdf(["Page"]*25))
(files / "pdf-fixture-malformed.pdf").write_bytes(b"%PDF-1.7\nmalformed non-document\n%%EOF\n")
(files / "pdf-fixture-oversize.pdf").write_bytes(b"%PDF-1.7\n"+b"z"*(256*1024))
for password, name in (("fixture-password","pdf-fixture-locked.pdf"), ("","pdf-fixture-empty-password.pdf")):
    subprocess.run(["qpdf","--encrypt",password,"fixture-owner","256","--",
                    str(files/"pdf-fixture-text.pdf"),str(files/name)],check=True)
# The exact expected outcomes are fixed before the first emulator action.
cases = [
  ("pdf-fixture-text.pdf","ok"),
  ("pdf-fixture-linked.pdf","ok"),
  ("pdf-fixture-scan.pdf","noText"),
  ("pdf-fixture-locked.pdf","encrypted"),
  ("pdf-fixture-empty-password.pdf","encrypted"),
  ("pdf-fixture-malformed.pdf","invalidDocument"),
  ("pdf-fixture-oversize.pdf","oversized"),
  ("pdf-fixture-many.pdf","tooComplex"),
  ("pdf-fixture-active.pdf","unsupported"),
  ("pdf-fixture-repeat.pdf","ok"),
]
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

def choose(name, expected):
    def open_button(root, raw):
        if tap_unique(root, "Choose synthetic PDF", app):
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
        if matching(root,"Result " + expected,app):
            save_observation("completed-" + name,raw)
            return True
        observed = [label for n in root.iter("node") if app(n.get("package",""))
                    for label in labels(n) if label.startswith("Result ")]
        if observed:
            raise AssertionError("Wrong finite fixture outcome: " + repr(observed))
    wait_for(completed, timeout=45)

assert shell("settings","get","global","airplane_mode_on") == "1"
assert shell("settings","get","global","wifi_on") == "0"
assert shell("settings","get","global","mobile_data") == "0"
shell("mkdir","-p","/sdcard/Download")
shell("wm","size","780x1688")
shell("wm","density","320")
(output/"webview-version.txt").write_text(shell("dumpsys","webviewupdate")+"\n")
adb("logcat","-c")
try:
    shell("am","start","-W","-n","com.example.studydeck_ai/.MainActivity",timeout=45)
except subprocess.TimeoutExpired:
    pass
def ready(root, raw):
    if matching(root,"Fixture ready",app):
        save_observation("ready",raw)
        return True
    if matching(root,"Local engine unavailable",app):
        logs = adb("logcat","-d","-s","flutter:I","*:S").decode(errors="replace")
        for line in logs.splitlines():
            if "ANDROID_PRIVATE_PDF_FIXTURE " in line:
                print(line.split("ANDROID_PRIVATE_PDF_FIXTURE ",1)[1])
        for line in (output/"webview-version.txt").read_text().splitlines():
            if "Current WebView package" in line:
                print(line)
        raise AssertionError("Actual Android WebView PDF readiness probe failed; PDF must remain unavailable")
wait_for(ready,timeout=150)

previous = None
for name, expected in cases:
    # Isolated synthetic emulator only: remove just the previous known fixture.
    if previous is not None:
        shell("rm","-f","/sdcard/Download/"+previous)
        shell("am","broadcast","-a","android.intent.action.MEDIA_SCANNER_SCAN_FILE","-d","file:///sdcard/Download/"+previous)
    target="/sdcard/Download/"+name
    adb("push",str(files/name),target)
    shell("am","broadcast","-a","android.intent.action.MEDIA_SCANNER_SCAN_FILE","-d","file://"+target)
    choose(name,expected)
    previous=name

raw_logs=adb("logcat","-d","-s","flutter:I","*:S").decode(errors="replace")
events=[json.loads(line.split("ANDROID_PRIVATE_PDF_FIXTURE ",1)[1])
        for line in raw_logs.splitlines() if "ANDROID_PRIVATE_PDF_FIXTURE " in line]
probes=[e for e in events if e.get("phase")=="probe"]
assert len(probes)==1 and probes[0].get("ready") is True and probes[0].get("status")=="ok"
assert probes[0].get("seenMask")==31 and probes[0].get("blockedRequests")==0
results=[e for e in events if e.get("phase")=="result"]
citations=[e for e in events if e.get("phase")=="citation"]
assert len(results)==len(cases)
assert len(citations)==sum(expected=="ok" for _,expected in cases)
report=[]
for (name, expected), actual in zip(cases,results):
    assert actual["fixture"]==(None if expected=="oversized" else name), (name,actual)
    assert actual["outcome"]==expected and actual["blockedRequests"]==0, (name,actual)
    report.append({"fixture":name,"expected":expected,"actual":actual["outcome"],"blocked_requests":actual["blockedRequests"]})
for row in citations:
    assert row=={"phase":"citation","matches":[["Trang 3","Third source page."]],
                "absent":0,"crossPage":0}, row
metrics={"environment":"Android API34 actual SAF; local PDF.js WebView; offline",
         "cases":len(cases),"case_pass":len(report),
         "page3_exact":len(citations),"negative_abstain":len(citations),
         "cross_page_abstain":len(citations),
         "external_requests_observed_by_interceptor":sum(r["blocked_requests"] for r in report),
         "physical_device":False}
(output/"android-private-pdf-prototype.json").write_text(json.dumps({"metrics":metrics,"cases":report,"citations":citations},ensure_ascii=False,indent=2)+"\n")
print("ANDROID_PRIVATE_PDF_ACTUAL "+json.dumps(metrics))
