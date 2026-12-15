"""Metadata provenance and logical-unit proposals; never invent pedagogical facts.

Cleaning handoff v1 is an OPTIONAL read-only sidecar, not approval authority.
Original source files, UUIDs, lesson identities and progress remain untouched.
"""
import argparse
from collections import Counter
import hashlib
import math
from pathlib import Path

from .data import read_json, write_json
from .engine import LEVELS

FIELDS = ("cefr", "topic", "skill", "tags", "difficulty", "prerequisites", "estimated_minutes")


def feature(raw, source, kind="original", evidence=None):
    if raw is None:
        return {"value": None, "raw": None, "status": "missing", "source": source}
    return {"value": raw, "raw": raw, "status": kind, "source": source,
            "evidence": evidence}


def normalize(payload, kind, source):
    # Only map observed fields. Type-of-container supplies vocabulary/grammar skill,
    # marked derived rather than expert-verified. No title-to-topic inference.
    result = {name: feature(None, source) for name in FIELDS}
    raw_level = payload.get("cefr", payload.get("level"))
    result["cefr"] = feature(raw_level, source)
    result["cefr"]["value"] = str(raw_level).strip().upper() if raw_level else None
    if result["cefr"]["value"] not in LEVELS:
        result["cefr"]["value"] = None
    if raw_level is None and payload.get("source_cefr_estimate"):
        result["cefr"] = feature(payload["source_cefr_estimate"], source, "estimated")
        if result["cefr"]["value"] not in LEVELS:
            result["cefr"]["value"] = None
    elif payload.get("source_cefr_estimate"):
        result["cefr"]["estimate"] = feature(payload["source_cefr_estimate"], source, "estimated")
    for name in ("topic", "tags", "difficulty", "prerequisites"):
        result[name] = feature(payload.get(name), source)
    if result["topic"]["value"] is None and payload.get("custom_deck_id"):
        result["topic"] = feature(payload["custom_deck_id"], source, "original",
                                  "original custom_deck_id category; no semantic topic inference")
    result["estimated_minutes"] = feature(
        payload.get("estimated_minutes", payload.get("durationMinutes")), source)
    result["skill"] = feature(kind, source, "derived", "container type only; not mastery")
    return result


def validate_update(name, value):
    if name == "cefr" and value not in LEVELS:
        raise ValueError("Cleaning CEFR must be A1..C2")
    if name in ("tags", "prerequisites") and (
            not isinstance(value, list) or not all(isinstance(v, str) and v for v in value)):
        raise ValueError("Cleaning multi-value field must be a string list")
    if name in ("topic", "skill") and (not isinstance(value, str) or not value.strip()):
        raise ValueError("Cleaning category must be a nonempty string")
    if name == "estimated_minutes" and (
            type(value) not in (float, int) or not math.isfinite(value) or value <= 0):
        raise ValueError("Cleaning duration must be a positive measured/justified value")
    if name == "difficulty" and (not isinstance(value, dict) or
                                  not {"value", "scale"} <= set(value)):
        raise ValueError("Difficulty needs an explicit scale; no inferred CEFR mapping")


def apply_cleaning(records, handoff):
    """Match exact source hash and identity. Never accept status/ID/approval edits."""
    if handoff.get("format") != "rec-cleaning-handoff.v1":
        raise ValueError("Unsupported cleaning handoff; request documented adapter")
    by_id = {row["record_key"]: row for row in records}
    seen = set()
    for update in handoff["items"]:
        identity = update["record_key"]
        if identity in seen or identity not in by_id:
            raise ValueError("Duplicate/unknown cleaning identity")
        seen.add(identity)
        row = by_id[identity]
        if update.get("source_sha256") != row["source_sha256"]:
            raise ValueError("Cleaning input changed since review")
        for name, replacement in update["features"].items():
            if name not in FIELDS or replacement.get("status") not in ("estimated", "verified"):
                raise ValueError("Cleaning cannot change identity/eligibility or invent provenance")
            if not replacement.get("evidence"):
                raise ValueError("Cleaning metadata requires evidence")
            validate_update(name, replacement["value"])
            original = row["features"][name]
            row["features"][name] = {
                **replacement, "raw": original["raw"], "previous": original,
                "source": "cleaning_handoff"}
    return records


def logical_word_groups(word_ids):
    """Balanced 20..30-member views retaining original order and IDs.

    Small/infeasible cardinalities return no proposal instead of fabricating words.
    These groups have NO duration or independent pedagogical approval.
    """
    if len(word_ids) != len(set(word_ids)):
        raise ValueError("Duplicate vocabulary identity within unit")
    count = math.ceil(len(word_ids) / 30)
    if count == 0 or len(word_ids) // count < 20:
        return []
    size, remainder = divmod(len(word_ids), count)
    groups, start = [], 0
    for index in range(count):
        end = start + size + (index < remainder)
        groups.append(word_ids[start:end])
        start = end
    return groups


def audit(root, output, cleaning=None, snapshot_path=None):
    root, output = Path(root), Path(output)
    records, units = [], []
    names = ("eduwords.json", "ielts_topics.json", "ielts_open_topics.json", "grammar_lessons.json")
    grammar = []
    word_count = 0
    for name in names:
        source = root / "assets/data" / name
        digest = hashlib.sha256(source.read_bytes()).hexdigest()
        raw = read_json(source)
        if name == "eduwords.json":
            # Audit each real word; no fabricated deck ID for these group views.
            containers = [{"id": None, "words": raw["data"]}]
        elif name == "grammar_lessons.json":
            grammar = raw
            containers = raw
        else:
            containers = raw
        for container in containers:
            is_grammar = name == "grammar_lessons.json"
            items = [container] if is_grammar else container["words"]
            for payload in items:
                identity = f"{name}:{payload['id']}"
                records.append({"record_key": identity, "original_id": payload["id"],
                                "source_file": f"assets/data/{name}", "source_sha256": digest,
                                "features": normalize(payload, "grammar" if is_grammar else "vocabulary", name)})
                if not is_grammar:
                    word_count += 1
            if is_grammar:
                for subtopic in container["subtopics"]:
                    units.append({"parent_source_id": container["id"], "subtopic_id": subtopic["id"],
                                  "title": subtopic["title"], "kind": "grammar_subtopic_proposal",
                                  "estimated_minutes": None, "target_session_minutes": [10, 30],
                                  "status": "BLOCKED", "blocker": "duration, objective, prerequisite, independence and expert review unverified"})
            elif name != "ielts_open_topics.json":
                # For CEFR source, group by the real level categories, not new lesson IDs.
                pools = ({level: [w["id"] for w in items if w.get("level") == level] for level in LEVELS}
                         if name == "eduwords.json" else {container["id"]: [w["id"] for w in items]})
                for category, identities in pools.items():
                    for ordinal, members in enumerate(logical_word_groups(identities)):
                        units.append({"parent_source_id": container["id"], "source_file": name,
                                      "category": category, "group_ordinal": ordinal,
                                      "kind": "vocabulary_logical_view", "member_word_ids": members,
                                      "estimated_minutes": None, "status": "PARTIAL",
                                      "blocker": "No measured duration or independent unit approval; use original UUID mapping before integration"})
    if cleaning:
        apply_cleaning(records, read_json(cleaning))
    expanded_summary = []
    if snapshot_path:
        import json
        snapshot = read_json(snapshot_path)["rows"][0]["snapshot"]
        namespaces = {c["id"]: c["topic"] for c in snapshot["courses"]}
        for lesson in snapshot["lessons"]:
            namespace = namespaces[lesson["course_id"]]
            if "studydeck.catalog.v1.expanded_" not in namespace:
                continue
            payload = json.loads(lesson["content"])["payload"]
            features = [normalize(word, "vocabulary", namespace) for word in payload["words"]]
            expanded_summary.append({
                "content_id": lesson["id"], "namespace": namespace,
                "word_count": len(features), "review_status": "pending_review",
                "source_content_sha256": hashlib.sha256(lesson["content"].encode()).hexdigest(),
                "normalized_cefr_available": sum(f["cefr"]["value"] is not None for f in features),
                "feature_status_counts": {name: dict(Counter(f[name]["status"] for f in features)) for name in FIELDS}})
    durations = [row["durationMinutes"] for row in grammar]
    # Arithmetic coincidence is evidence for investigation, never elapsed-time validation.
    summary = {
        "format": "rec-metadata-audit.v1", "real_words_audited": word_count,
        "grammar_lessons": len(grammar), "grammar_subtopics": sum(len(r["subtopics"]) for r in grammar),
        "declared_duration_range": [min(durations), max(durations)],
        "declared_duration_total": sum(durations), "duration_empirically_verified": False,
        "ceiling_1_2_times_question_count_matches": sum(
            r["durationMinutes"] == math.ceil(1.2 * r["questionCount"]) for r in grammar),
        "cleaning_handoff_applied": bool(cleaning),
        "cleaning_handoff_sha256": hashlib.sha256(Path(cleaning).read_bytes()).hexdigest() if cleaning else None,
        "feature_status_counts": {f: dict(Counter(r["features"][f]["status"] for r in records)) for f in FIELDS},
        "unit_proposals": dict(Counter(u["kind"] for u in units)),
        "expanded_15099": "pending_review; no activation/group materialization; awaiting cleaning owner handoff"}
    summary["expanded_real_words_inspected"] = sum(row["word_count"] for row in expanded_summary)
    summary["expanded_metadata_by_lesson"] = expanded_summary
    write_json(output / "metadata.summary.json", summary)
    write_json(output / "metadata.normalized.json", records)
    write_json(output / "logical_units.proposed.json", units)
    return summary


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True)
    parser.add_argument("--cleaning-handoff")
    parser.add_argument("--snapshot", help="Optional local historical import snapshot; no network")
    args = parser.parse_args()
    audit(Path(__file__).resolve().parents[1], args.output, args.cleaning_handoff, args.snapshot)
