"""Prepare the controlled offline demo from the exact GitHub revision."""
import hashlib
import json
from pathlib import Path
import subprocess
import shutil

PIN = "a5ea47a3b5f2b6cf417f9af786fd8cdee5591502"
REMOTE = "https://github.com/leduchai1784/StudyDeckAI.git"
ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / ".dart_tool/phase4-debug.json"
UNITS = ("a1.first-meeting", "if.campus-registration")
SKILLS = ("foundation", "listening", "reading", "speaking", "writing")


def read(name):
    blob = f"{PIN}:studydeck-data/datasets/pilot/{name}.json"
    return json.loads(subprocess.check_output(["git", "show", blob], cwd=ROOT))


def project():
    ids = [f"lesson.{unit}.{skill}" for unit in UNITS for skill in SKILLS]
    units = [f"unit.{unit}" for unit in UNITS]
    manifest = read("PILOT_DATASET_MANIFEST")
    if manifest["lesson_ids"] != ids or manifest["unit_ids"] != units:
        raise ValueError("Unexpected Phase 4 manifest")
    lessons = {}
    for item in read("lesson_content"):
        r = item["record"]
        lid = r["lesson_id"]
        if lid not in ids or lid in lessons:
            raise ValueError("Unexpected lesson")
        # The IF speaking warm-up contains a worked answer. Use its task prompts.
        parts = [r["summary_en"]]
        if lid != "lesson.if.campus-registration.speaking":
            warmup, = [b["text"] for b in r["content_blocks"]
                       if b["block_id"].endswith(".warmup")]
            parts.append(warmup)
        lessons[lid] = parts

    links = read("vocabulary_lesson_links")
    for item in read("vocabulary"):
        r = item["record"]
        for lid in links[r["sense_id"]]:
            lessons[lid].append(f'{r["lemma"]} — {r["definition_vi"]}')
    for item in read("grammar"):
        r = item["record"]
        unit, = [u for u in UNITS if r["grammar_id"].startswith(
            "grammar.pilot." + u.split(".")[0] + ".")]
        lessons[f"lesson.{unit}.foundation"].append(
            f'{r["title_vi"]}\n{r["explanation_vi"]}')
    for item in read("four_skills"):
        kind, r = item["schema"], item["record"]
        if kind == "skills/reading":
            lessons[r["lesson_id"]].append("\n".join(
                [r["title"]] + [b["text"] for b in r["passage_blocks"]]))
        elif kind == "skills/speaking":
            lessons[r["lesson_id"]].extend(p["prompt"] for p in r["prompts"])
        elif kind == "skills/writing":
            lessons[r["lesson_id"]].append(r["prompt"])
        elif kind == "skills/listening" and r["audio_asset"]["availability"] != "NOT_PRODUCED":
            raise ValueError("Unexpected audio state")
    return {u: {lid: lessons[lid] for lid in ids
                if lid.startswith("lesson." + u[5:] + ".")} for u in units}


def prepare_web_runner():
    """Use the app's actual widgets without registering its account/media plugins."""
    runner = OUTPUT.parent / "phase4_web"
    files = [
        "lib/main_phase4.dart", "lib/features/learning/widgets/learning_overview.dart",
        "lib/features/learning/pilot/pilot_view.dart",
        "lib/features/learning/pilot/pilot_repository.dart", "lib/app/theme.dart",
        "lib/shared/responsive/breakpoints.dart", "lib/shared/widgets/learning_ui.dart",
        "lib/shared/widgets/custom_button.dart", "lib/shared/widgets/app_back_button.dart",
        "assets/fonts/be_vietnam_pro/BeVietnamPro-Regular.ttf",
    ]
    for name in files:
        dest = runner / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / name, dest)
    shutil.copytree(ROOT / "web", runner / "web", dirs_exist_ok=True)
    # Keep engine font fallback and debug connections on the local machine.
    index = runner / "web/index.html"
    policy = ('<meta http-equiv="Content-Security-Policy" content="'
              "connect-src 'self' data: blob: ws://localhost:* ws://127.0.0.1:*; "
              "font-src 'self' data: blob:" + '">')
    index.write_text(index.read_text(encoding="utf-8").replace(
        "<head>", "<head>\n  " + policy), encoding="utf-8")
    (runner / "pubspec.yaml").write_text("""name: phase4_offline_preview
publish_to: none
environment:
  sdk: '>=3.13.0 <4.0.0'
dependencies:
  flutter:
    sdk: flutter
  crypto: 3.0.8
  go_router: 14.8.1
flutter:
  uses-material-design: true
  fonts:
    - family: BeVietnamPro
      fonts:
        - asset: assets/fonts/be_vietnam_pro/BeVietnamPro-Regular.ttf
""", encoding="utf-8")


def main():
    if subprocess.run(["git", "cat-file", "-e", PIN + "^{commit}"],
                      cwd=ROOT, capture_output=True).returncode:
        subprocess.run(["git", "fetch", "--no-tags", REMOTE, PIN], cwd=ROOT, check=True)
    payload = json.dumps(project(), ensure_ascii=False, separators=(",", ":"))
    digest = hashlib.sha256(payload.encode()).hexdigest()
    OUTPUT.parent.mkdir(exist_ok=True)
    OUTPUT.write_text(json.dumps({"PHASE4_OFFLINE": "true", "PHASE4_PACK": payload}),
                      encoding="utf-8")
    prepare_web_runner()
    print(f"{OUTPUT} (sha256 {digest})")


if __name__ == "__main__":
    main()
