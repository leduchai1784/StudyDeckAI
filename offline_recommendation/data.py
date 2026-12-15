"""Explicit offline adapters. Never fetch user records or infer expert approval."""
from dataclasses import asdict
from datetime import datetime
import hashlib
import json
from pathlib import Path

from .engine import Candidate, Profile, LEVELS


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def write_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False) + "\n",
                    encoding="utf-8")


def load_catalog(path):
    result = []
    for row in read_json(path):
        row = dict(row)
        for field in ("skills", "topics", "goals", "prerequisites"):
            if row.get(field) is not None:
                row[field] = tuple(row[field])
        result.append(Candidate(**row))
    return result


def load_profiles(path):
    result = []
    for row in read_json(path):
        row = dict(row)
        for field in ("skills", "topics", "goals", "completed"):
            row[field] = tuple(row.get(field, ()))
        if row.get("due_at") is not None:
            row["due_at"] = {k: datetime.fromisoformat(v) for k, v in row["due_at"].items()}
        result.append(Profile(**row))
    if len({p.profile_id for p in result}) != len(result):
        raise ValueError("Duplicate profile identity")
    return result


def source_profiles(path):
    """Reuse existing 12 DRAFT scenarios, ignoring expected_gate and fake events.

    IELTS target is never converted to CEFR. Weak skills are synthetic self-report.
    Original lesson IDs cannot be mapped to the live catalog, so omit their history.
    """
    profiles = []
    for row in read_json(path):
        if row.get("synthetic") is not True:
            raise ValueError("Only synthetic profiles may be imported by this adapter")
        profiles.append(Profile(
            profile_id=row["profile_id"], level=row.get("cefr_level"),
            skills=tuple(row.get("weak_skills", [])),
            topics=tuple(row.get("interested_topics", [])), goals=(row["goal"],),
            weaknesses={s: 1.0 for s in row.get("weak_skills", [])},
            max_minutes=row.get("max_practice_minutes"), synthetic=True))
    return profiles


def onboarding_profile(profile_id, record):
    """Offline mapping of current four-question responses, not an identity API.

    Caller must already authorize/pseudonymize an export. Do not fetch records.
    Survey level descriptions are NOT CEFR and priority is NOT measured weakness.
    """
    answers = record.get("responses", {})
    if not isinstance(answers, dict):
        raise ValueError("Onboarding responses must be an object")
    goals = {
        "Cơ hội nghề nghiệp & Thăng tiến": "work",
        "Luyện thi chứng chỉ quốc tế": "exam",
        "Du lịch & Định cư nước ngoài": "travel",
        "Giao tiếp hàng ngày trôi chảy": "daily",
        "Phát triển bản thân & Rèn luyện trí não": "self_development",
    }
    times = {f"{minute} phút/ngày": minute for minute in (5, 10, 15, 30)}
    supported = {"vocabulary", "grammar", "listening", "speaking", "reading", "writing"}
    priority = answers.get("practice_priority")
    if priority is not None and priority not in supported | {"no_preference"}:
        raise ValueError("Unsupported practice priority")
    minutes = record.get("study_minutes")
    if minutes is not None and (type(minutes) is not int or minutes not in (5, 10, 15, 30)):
        raise ValueError("Unsupported study budget")
    time_answer = answers.get("time")
    if time_answer is not None and time_answer not in times:
        raise ValueError("Unsupported time answer; legacy values require review")
    mapped_minutes = times.get(time_answer)
    if minutes is not None and mapped_minutes is not None and minutes != mapped_minutes:
        raise ValueError("Conflicting onboarding time fields")
    goal = goals.get(answers.get("goal"))
    if answers.get("goal") is not None and goal is None:
        raise ValueError("Unmapped goal; explicit mapping review required")
    profile = Profile(profile_id, skills=(priority,) if priority in supported else (),
                      goals=(goal,) if goal else (), max_minutes=minutes or mapped_minutes)
    return profile, {
        "mapping_version": "onboarding-four-question.v1",
        "level_status": "self_report_not_calibrated", "cefr_inferred": False,
        "priority_status": "preference_not_weakness", "history_status": "not_available"}


def snapshot_catalog(path):
    """Read pinned historical import snapshot, exporting only catalog metadata.

    Raw snapshot includes aggregate receipts; do not copy it to tracked artifacts.
    No source ID changes: content_id is the real lessons.id; payload ID is in audit.
    No approval registry exists yet, hence demo publication is review=unknown.
    """
    raw = read_json(path)
    snapshot = raw["rows"][0]["snapshot"]
    courses = {c["id"]: c for c in snapshot["courses"]}
    candidates, inventory = [], []
    for lesson in snapshot["lessons"]:
        course = courses[lesson["course_id"]]
        namespace = course["topic"]
        if not namespace.startswith("studydeck.catalog.v1."):
            continue
        content = lesson.get("content") or "{}"
        try:
            envelope = json.loads(content)
        except (ValueError, TypeError):
            continue
        payload = envelope.get("payload", {})
        try:
            release = json.loads(course.get("description") or "{}")
        except ValueError:
            release = {}
        words = payload.get("words", [])
        pending = (release.get("state") == "pending_review" or
                   any(w.get("review_status") in ("pending", "pending_review") for w in words))
        grammar = envelope.get("kind") == "grammar_lesson"
        level = payload.get("level")
        if level not in LEVELS:
            levels = {w.get("level") for w in words}
            level = next(iter(levels)) if len(levels) == 1 and levels <= set(LEVELS) else None
        candidate = Candidate(
            content_id=lesson["id"], content_type="lesson" if grammar else "deck",
            title=lesson["title"], level=level,
            skills=("grammar" if grammar else "vocabulary",),
            topics=() if grammar else (str(payload.get("id", "")),),
            goals=("ielts",) if "ielts" in namespace else (),
            minutes=payload.get("durationMinutes") if grammar else None,
            review_status="pending_review" if pending else "unknown")
        candidates.append(candidate)
        inventory.append({
            "content_id": candidate.content_id, "source_id": payload.get("id"),
            "namespace": namespace, "word_count": len(words),
            "subtopic_count": len(payload.get("subtopics", [])),
            "source_payload_sha256": hashlib.sha256(content.encode()).hexdigest(),
            "release_state": release.get("state"), "review_status": candidate.review_status})
    return candidates, inventory


def prepare(root, snapshot, original_profiles, output):
    """Generate 24 openly synthetic scenarios and a tiny technical-only catalog."""
    root, output = Path(root), Path(output)
    profiles = source_profiles(original_profiles)
    goals = ("daily", "travel", "work", "ielts", "beginner", "daily")
    for index, level in enumerate(LEVELS):
        for variant in range(2):
            profiles.append(Profile(
                profile_id=f"profile.synthetic.extra-{level.lower()}-{variant}",
                level=level, skills=("grammar" if variant else "vocabulary",),
                topics=("education" if variant else "travel",), goals=(goals[index],),
                max_minutes=5 if variant else 30, synthetic=True))
    fixture_catalog = []
    for level in LEVELS:
        for skill, topic in (("vocabulary", "travel"), ("grammar", "education")):
            fixture_catalog.append(Candidate(
                content_id=f"fixture.{level.lower()}.{skill}",
                content_type="deck" if skill == "vocabulary" else "lesson",
                title=f"Synthetic {level} {skill} contract fixture", level=level,
                skills=(skill,), topics=(topic,), goals=("daily", "travel", "work", "ielts", "beginner"),
                minutes=5 if skill == "vocabulary" else 15, prerequisites=(),
                review_status="approved", rights_verified=True, usable=True,
                app_ready=True, expert_approved=True, access_allowed=True, synthetic=True))
    candidates, inventory = snapshot_catalog(snapshot)
    write_json(output / "catalog.real.json", [asdict(c) for c in candidates])
    write_json(output / "catalog.synthetic.json", [asdict(c) for c in fixture_catalog])
    write_json(output / "profiles.synthetic.json", [asdict(p) for p in profiles])
    write_json(output / "inventory.json", {
        "snapshot_sha256": hashlib.sha256(Path(snapshot).read_bytes()).hexdigest(),
        "original_profiles_sha256": hashlib.sha256(Path(original_profiles).read_bytes()).hexdigest(),
        "profile_count": len(profiles), "synthetic": True, "items": inventory,
        "grammar_asset_count": len(read_json(root / "assets/data/grammar_lessons.json")),
        "grammar_subtopics": sum(len(l["subtopics"]) for l in read_json(root / "assets/data/grammar_lessons.json")),
        "history_mapping": "Original DRAFT lesson IDs, objective observations, due reviews and expected_gate omitted; no live history export."})


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--snapshot", required=True)
    parser.add_argument("--profiles", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    prepare(Path(__file__).resolve().parents[1], args.snapshot, args.profiles, args.output)
