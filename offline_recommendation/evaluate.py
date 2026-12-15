"""Blinded labeling and honest offline metrics. No automatic relevance labels."""
import argparse
from collections import Counter
import csv
from datetime import datetime, timezone
import hashlib
import math
from pathlib import Path
import platform
import statistics
from time import perf_counter

import sklearn

from .data import load_catalog, load_profiles, read_json, write_json
from .engine import Ranker, eligibility


def key(item):
    return (item.content_type, item.content_id)


def metrics(ranked, grades, k=5):
    """0..3 graded NDCG; relevant >=2. Precision denominator stays K.

    grades must cover the entire eligible set, including unreturned items.
    No relevant items -> recall/NDCG undefined (None), not perfect performance.
    """
    relevant = {item for item, grade in grades.items() if grade >= 2}
    hits = sum(item in relevant for item in ranked[:k])
    dcg = sum((2 ** grades[item] - 1) / math.log2(i + 2)
              for i, item in enumerate(ranked[:k]))
    ideal = sum((2 ** grade - 1) / math.log2(i + 2)
                for i, grade in enumerate(sorted(grades.values(), reverse=True)[:k]))
    return {"precision_at_5": hits / k,
            "recall_at_5": hits / len(relevant) if relevant else None,
            "ndcg_at_5": dcg / ideal if ideal else None}


def blinded_forms(catalog, profiles, output):
    """Stable hash shuffle independent of ranking; no score/algorithm columns.

    Include all supplied items for a separate eligibility/metadata review too.
    Relevance scoring later uses only eligible items. Empty labels stay empty.
    """
    output = Path(output)
    output.mkdir(parents=True, exist_ok=True)
    rows = []
    for profile in profiles:
        for candidate in catalog:
            pair = f"{profile.profile_id}|{candidate.content_type}|{candidate.content_id}"
            rows.append({
                "case_id": hashlib.sha256(pair.encode()).hexdigest()[:20],
                "profile_id": profile.profile_id, "content_type": candidate.content_type,
                "content_id": candidate.content_id, "profile_level": profile.level,
                "profile_skills": ";".join(profile.skills), "profile_goals": ";".join(profile.goals),
                "profile_topics": ";".join(profile.topics), "max_minutes": profile.max_minutes,
                "title": candidate.title, "content_level": candidate.level,
                "content_skills": ";".join(candidate.skills),
                "content_topics": ";".join(candidate.topics),
                "content_goals": ";".join(candidate.goals), "minutes": candidate.minutes,
                "review_status": candidate.review_status,
                "synthetic_content": candidate.synthetic,
                "grade": "", "reviewer": "", "reviewed_at": "", "rationale": ""})
    rows.sort(key=lambda r: r["case_id"])
    if rows:
        with (output / "labeling.csv").open("w", encoding="utf-8-sig", newline="") as stream:
            writer = csv.DictWriter(stream, fieldnames=list(rows[0]))
            writer.writeheader()
            writer.writerows(rows)
    return len(rows)


def reviewed_labels(path, approval_path, catalog_path, profiles_path):
    """Require explicit provenance, exact input hashes and reviewed human labels."""
    approval = read_json(approval_path)
    if approval.get("label_source") != "human_reviewed" or not approval.get("reviewer_role"):
        raise ValueError("Human review provenance required; heuristic labels are technical-only")
    for name, source in (("labels", path), ("catalog", catalog_path), ("profiles", profiles_path)):
        digest = hashlib.sha256(Path(source).read_bytes()).hexdigest()
        if approval.get(f"{name}_sha256") != digest:
            raise ValueError(f"Unpinned {name} revision")
    labels = {}
    with Path(path).open(encoding="utf-8-sig", newline="") as stream:
        for row in csv.DictReader(stream):
            grade = row["grade"]
            if grade not in ("0", "1", "2", "3") or not row["reviewer"] or not row["rationale"]:
                raise ValueError("Every label needs 0..3 grade, reviewer and rationale")
            stamp = datetime.fromisoformat(row["reviewed_at"])
            if stamp.tzinfo is None:
                raise ValueError("Review timestamp needs timezone")
            pair = (row["profile_id"], row["content_type"], row["content_id"])
            if pair in labels:
                raise ValueError("Duplicate relevance judgment")
            labels[pair] = int(grade)
    return labels


def evaluate(catalog, profiles, now, repeats=10, allow_synthetic=False, labels=None):
    if repeats < 1 or not profiles:
        raise ValueError("Positive repeat count and nonempty profiles required")
    ranker = Ranker()
    eligible = {p.profile_id: ranker.candidates(catalog, p, now, allow_synthetic) for p in profiles}
    all_pairs = {(p.profile_id, c.content_type, c.content_id) for p in profiles for c in catalog}
    if labels is not None and not set(labels) <= all_pairs:
        raise ValueError("Labels reference unknown profile/content")
    if labels is not None:
        required = {(p.profile_id, c.content_type, c.content_id)
                    for p in profiles for c in eligible[p.profile_id]}
        if not required <= set(labels):
            raise ValueError("Incomplete judgments: Recall/NDCG need the entire eligible set")
    universe = {key(c) for pool in eligible.values() for c in pool}
    report = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "evaluation_as_of": now.isoformat(), "algorithm_version": ranker.version,
        "python": platform.python_version(), "sklearn": sklearn.__version__,
        "platform": platform.platform(),
        "profiles": len(profiles), "synthetic_profiles": sum(p.synthetic for p in profiles),
        "catalog_size": len(catalog), "eligible_catalog_union": len(universe),
        "candidate_set_kind": "offline_synthetic_experiment" if allow_synthetic else "production_eligibility_contract_offline",
        "eligible_count_by_profile": {p: len(pool) for p, pool in eligible.items()},
        "rejection_counts": dict(Counter(reason for p in profiles for c in catalog
                                         for reason in eligibility(c, p, now, allow_synthetic))),
        "quality_status": "HUMAN_REVIEWED_INPUT" if labels is not None else "BLOCKED_NO_REVIEWED_LABELS",
        "methods": {},
    }
    for method in ("knowledge", "content", "hybrid"):
        elapsed, coverage, cold_coverage, qualities, cold_qualities = [], set(), set(), [], []
        violations = inconsistent = served = cold_served = cold_count = 0
        for profile in profiles:
            outputs = []
            for _ in range(repeats):
                start = perf_counter()
                outputs.append(ranker.rank(catalog, profile, method, now=now,
                                           allow_synthetic=allow_synthetic))
                elapsed.append((perf_counter() - start) * 1000)
            result = outputs[0]
            inconsistent += sum(output != result for output in outputs[1:])
            ids = [(r["content_type"], r["content_id"]) for r in result]
            pool = {key(c) for c in eligible[profile.profile_id]}
            violations += sum(item not in pool for item in ids)
            coverage.update(ids)
            served += bool(result)
            if profile.cold_start:
                cold_count += 1
                cold_served += bool(result)
                cold_coverage.update(ids)
            if labels is not None and pool:
                grades = {item: labels[(profile.profile_id, *item)] for item in pool}
                quality = metrics(ids, grades)
                qualities.append(quality)
                if profile.cold_start:
                    cold_qualities.append(quality)
        def average(rows):
            return {name: statistics.mean(values) if values else None
                    for name in ("precision_at_5", "recall_at_5", "ndcg_at_5")
                    for values in [[r[name] for r in rows if r[name] is not None]]}
        report["methods"][method] = {
            "latency_ms_mean": statistics.mean(elapsed),
            "latency_ms_p95": sorted(elapsed)[math.ceil(.95 * len(elapsed)) - 1],
            "latency_samples": len(elapsed), "eligibility_violations": violations,
            "determinism_mismatches": inconsistent, "served_profiles": served,
            "catalog_coverage": len(coverage) / len(universe) if universe else None,
            "recommended_unique_items": len(coverage),
            "cold_start_profiles": cold_count, "cold_start_served": cold_served,
            "cold_start_unique_items": len(cold_coverage),
            "quality_evaluated_profiles": len(qualities), "quality": average(qualities),
            "cold_start_quality": average(cold_qualities)}
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--catalog", required=True)
    parser.add_argument("--profiles", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--now", default="2026-12-15T12:00:00+00:00")
    parser.add_argument("--repeats", type=int, default=10)
    parser.add_argument("--allow-synthetic", action="store_true")
    parser.add_argument("--forms")
    parser.add_argument("--labels")
    parser.add_argument("--review-manifest")
    args = parser.parse_args()
    catalog, profiles = load_catalog(args.catalog), load_profiles(args.profiles)
    if bool(args.labels) != bool(args.review_manifest):
        parser.error("--labels and --review-manifest must be supplied together")
    labels = reviewed_labels(args.labels, args.review_manifest, args.catalog, args.profiles) if args.labels else None
    report = evaluate(catalog, profiles, datetime.fromisoformat(args.now),
                      args.repeats, args.allow_synthetic, labels)
    for name, source in (("catalog", args.catalog), ("profiles", args.profiles)):
        report[f"{name}_sha256"] = hashlib.sha256(Path(source).read_bytes()).hexdigest()
    for name in ("engine.py", "weights.v1.json", "evaluate.py"):
        report[f"{name}_sha256"] = hashlib.sha256(Path(__file__).with_name(name).read_bytes()).hexdigest()
    if args.forms:
        report["blinded_form_rows"] = blinded_forms(catalog, profiles, args.forms)
    write_json(args.output, report)
    print(f"{args.output}: {report['quality_status']}; {len(profiles)} profiles")


if __name__ == "__main__":
    main()
