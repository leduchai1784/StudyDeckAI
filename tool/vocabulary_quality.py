"""Read-only full catalog QA and reversible LOCAL cleaning candidate.

No network, credentials, SQL generation or apply mode. Never approve/merge/delete
records. Semantic issues and potential duplicates remain human review decisions.
"""
import argparse
from collections import Counter, defaultdict
from copy import deepcopy
import csv
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
import unicodedata

VERSION = "vocabulary-qa.v1"


def canonical(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False, separators=(",", ":"), allow_nan=False)


def digest(value):
    return hashlib.sha256(canonical(value).encode()).hexdigest()


def write(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False) + "\n", encoding="utf-8")


def blank(value):
    return not isinstance(value, str) or not value.strip()


def normalized(value):
    return " ".join(unicodedata.normalize("NFC", value or "").strip().casefold().split())


def extract(snapshot):
    """Join only via explicit vocabulary_bindings/UUIDs; never fuzzy-match terms."""
    courses = {row["id"]: row for row in snapshot["courses"]}
    by_vocab = {}
    for lesson in snapshot["lessons"]:
        try:
            envelope = json.loads(lesson.get("content") or "{}")
        except (ValueError, TypeError):
            continue  # Non-catalog seeded lesson has plain text, not word payload.
        payload = envelope.get("payload", {})
        words = {canonical(word["id"]): word for word in payload.get("words", [])}
        bindings = envelope.get("vocabulary_bindings", [])
        if not bindings:
            bindings = [{"original_id": w["id"], "vocabulary_id": w["vocabulary_id"]}
                        for w in words.values() if w.get("vocabulary_id")]
        course = courses[lesson["course_id"]]
        try:
            release = json.loads(course.get("description") or "{}")
        except ValueError:
            release = {}
        for binding in bindings:
            identity = binding["vocabulary_id"]
            if identity in by_vocab:
                raise ValueError("Conflicting vocabulary binding: " + identity)
            word = words[canonical(binding["original_id"])]
            by_vocab[identity] = (word, lesson, course, release)
    records = []
    for row in snapshot["vocabulary"]:
        linked = by_vocab.get(row["id"])
        word, lesson, course, release = linked if linked else ({}, {}, {}, {})
        if linked and row["lesson_id"] != lesson["id"]:
            raise ValueError("Cross-lesson vocabulary binding")
        records.append({
            "id": row["id"], "lesson_id": row["lesson_id"],
            "original_id": word.get("id"), "namespace": course.get("topic", "seed_or_unmapped"),
            "review_status": word.get("review_status", "unrecorded"),
            "release_state": release.get("state", "unrecorded"),
            "app_ready": release.get("app_ready"), "expert_approved": release.get("expert_approved"),
            "projection": deepcopy(row), "payload": deepcopy(word),
            "payload_available": bool(linked)})
    if len({r["id"] for r in records}) != len(records):
        raise ValueError("Duplicate UUIDs in source snapshot")
    return records


def fields(record):
    row, word = record["projection"], record["payload"]
    return {"term": row.get("term"), "meaning_vi": row.get("meaning"),
            "ipa": row.get("pronunciation"), "definition_en": word.get("description"),
            "example_en": row.get("example"), "part_of_speech": row.get("part_of_speech")}


def duplicates(records):
    terms, exact = defaultdict(list), defaultdict(list)
    for record in records:
        values = fields(record)
        term = normalized(values["term"])
        if not term:
            continue
        terms[term].append(record["id"])
        # Same content fields across namespaces; provenance/IDs intentionally excluded.
        fingerprint = tuple(normalized(values[key]) for key in sorted(values))
        exact[fingerprint].append(record["id"])
    def result(groups):
        rows = [{"normalized_term": key if isinstance(key, str) else None, "ids": ids}
                for key, ids in groups.items() if len(ids) > 1]
        rows.sort(key=lambda row: row["ids"][0])
        return {"groups": len(rows), "member_records": sum(len(r["ids"]) for r in rows),
                "excess_records": sum(len(r["ids"]) - 1 for r in rows), "items": rows}
    return {"normalized_term": result(terms), "identical_content_fields": result(exact)}


def inspect(records):
    missing = Counter()
    flag_codes = Counter()
    issues = []
    for record in records:
        values, word = fields(record), record["payload"]
        codes = []
        for field in ("term", "meaning_vi", "ipa", "definition_en", "example_en"):
            if blank(values[field]):
                missing[field] += 1
                codes.append("missing_" + field)
        if blank(values["ipa"]) and not any(not blank(word.get(k)) for k in ("ipa_uk", "ipa_us", "transcription")):
            missing["ipa_all_variants"] += 1
        if record["review_status"] != "approved":
            codes.append("expert_review_not_recorded")
        if record["release_state"] == "pending_review" or record["review_status"] in ("pending", "pending_review"):
            codes.append("pending_review")
        if not record["payload_available"]:
            codes.append("no_catalog_payload")
        for flag in word.get("quality_flags", []):
            code = flag.get("code") if isinstance(flag, dict) else str(flag)
            flag_codes[code] += 1
            codes.append("source_flag:" + code)
        if word.get("example_contains_headword") is False and not blank(values["example_en"]):
            codes.append("source_reports_example_headword_mismatch")
        # A literal check is heuristic only; inflections and multiword variants can be valid.
        term, example = normalized(values["term"]), normalized(values["example_en"])
        if term and example and not re.search(r"(?<!\w)" + re.escape(term) + r"(?!\w)", example):
            codes.append("heuristic_example_literal_term_absent")
        for db_field, payload_field in (("term", "title"), ("meaning", "viword"),
                                        ("pronunciation", "transcription"), ("example", "example")):
            if payload_field in word and record["projection"].get(db_field) != word[payload_field]:
                # NULL vs empty can be a transport projection, not a semantic defect.
                if normalized(record["projection"].get(db_field)) != normalized(word[payload_field]):
                    codes.append("projection_mismatch:" + db_field)
        if codes:
            issues.append({"id": record["id"], "namespace": record["namespace"],
                           "term": values["term"], "codes": sorted(set(codes))})
    dup = duplicates(records)
    code_counts = Counter(code for issue in issues for code in issue["codes"])
    return {"records": len(records),
            "missing": {k: missing[k] for k in ("term", "meaning_vi", "ipa", "ipa_all_variants", "definition_en", "example_en")},
            "namespace_counts": dict(Counter(r["namespace"] for r in records)),
            "review_status_counts": dict(Counter(r["review_status"] for r in records)),
            "pending_records": code_counts["pending_review"], "needs_review_records": len(issues),
            "issue_counts": dict(code_counts), "source_flag_counts": dict(flag_codes),
            "payload_unavailable": sum(not r["payload_available"] for r in records),
            "duplicates": {name: {k: v for k, v in data.items() if k != "items"} for name, data in dup.items()}}, issues, dup


def clean(records):
    """Only outer whitespace removal, mirrored in original text fields. No imputation."""
    cleaned, changes = deepcopy(records), []
    allowed = {
        "projection": ("term", "meaning", "pronunciation", "example", "part_of_speech"),
        "payload": ("title", "viword", "transcription", "description", "example", "part_of_speech",
                    "videscription", "example_vi", "ipa_uk", "ipa_us")}
    for record in cleaned:
        for target, names in allowed.items():
            for field in names:
                before = record[target].get(field)
                if isinstance(before, str) and before != before.strip():
                    after = before.strip()
                    changes.append({"id": record["id"], "lesson_id": record["lesson_id"],
                                    "original_id": record["original_id"], "target": target,
                                    "field": field, "before": before, "after": after,
                                    "reason": "outer_whitespace_only"})
                    record[target][field] = after
    return cleaned, changes


def replay(records, changes, reverse=False):
    result = deepcopy(records)
    by_id = {r["id"]: r for r in result}
    for change in reversed(changes) if reverse else changes:
        row = by_id[change["id"]]
        before, after = (change["after"], change["before"]) if reverse else (change["before"], change["after"])
        if row["lesson_id"] != change["lesson_id"] or row["original_id"] != change["original_id"]:
            raise ValueError("Identity conflict")
        if row[change["target"]][change["field"]] != before:
            raise ValueError("Before-image conflict")
        row[change["target"]][change["field"]] = after
    return result


def run(snapshot_path, output, expected_count=15960):
    source = Path(snapshot_path)
    output = Path(output)
    if output.exists():
        raise ValueError("Output already exists: choose a new run directory to preserve evidence")
    raw = json.loads(source.read_text(encoding="utf-8-sig"))
    snapshot = raw["rows"][0]["snapshot"]
    records = extract(snapshot)
    if len(records) != expected_count:
        raise ValueError(f"Expected {expected_count} records, got {len(records)}")
    before, issues_before, duplicate_groups = inspect(records)
    cleaned, changes = clean(records)
    after, issues_after, _ = inspect(cleaned)
    assert replay(records, changes) == cleaned
    assert replay(cleaned, changes, reverse=True) == records
    assert [r["id"] for r in records] == [r["id"] for r in cleaned]
    output.mkdir(parents=True)
    write(output / "before.catalog-only.json", records)
    write(output / "cleaned.candidate.json", cleaned)
    write(output / "proposed_changes.json", changes)
    write(output / "rollback.changes.json", [dict(c, before=c["after"], after=c["before"]) for c in reversed(changes)])
    write(output / "duplicate_groups.json", duplicate_groups)
    write(output / "review_queue.json", issues_after)
    manual = [row for row in issues_after if any(
        code.startswith(("missing_", "projection_mismatch:", "source_flag:possible_")) or
        code in ("source_reports_example_headword_mismatch", "heuristic_example_literal_term_absent",
                 "source_flag:known_about_adverb_examples_use_preposition") for code in row["codes"])]
    write(output / "manual_change_candidates.json", manual)
    with (output / "review_queue.csv").open("w", encoding="utf-8-sig", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=("id", "namespace", "term", "codes"))
        writer.writeheader()
        writer.writerows(dict(row, codes=";".join(row["codes"])) for row in issues_after)
    summary = {
        "version": VERSION, "generated_at": datetime.now(timezone.utc).isoformat(),
        "source_snapshot": str(source), "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
        "source_is_historical_local_snapshot": True, "cloud_read_performed": False, "cloud_write_performed": False,
        "before": before, "after": after, "changed_field_count": len(changes),
        "changed_record_count": len({c["id"] for c in changes}),
        "manual_change_candidates": len(manual),
        "manual_candidates_are_unverified_review_items": True,
        "before_dataset_sha256": digest(records), "after_dataset_sha256": digest(cleaned),
        "dry_run_forward_replay": "PASS", "dry_run_exact_rollback": "PASS", "identity_preserved": True,
        "deleted_records": 0, "merged_records": 0, "auto_approved_records": 0,
        "semantic_errors_confirmed_by_expert": None,
        "production_recommendation_eligible": 0,
        "recommendation_blocker": "No item-level expert approval/access/usable metadata registry; do not infer from demo release",
        "source_code_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        "artifacts": {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(output.iterdir()) if p.is_file()}}
    write(output / "summary.json", summary)
    return summary


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--snapshot", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--expected-count", type=int, default=15960)
    args = parser.parse_args()
    summary = run(args.snapshot, args.output, args.expected_count)
    print(json.dumps({k: summary[k] for k in ("changed_record_count", "changed_field_count", "dry_run_exact_rollback")}, ensure_ascii=False))
