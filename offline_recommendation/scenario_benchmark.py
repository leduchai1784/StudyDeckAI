"""Technical synthetic scenario benchmark; never human-reviewed relevance.

Uses the actual unchanged Ranker and existing graded metrics. Explicit scenario
expectations are checked against the complete eligible pool before any ranking.
No network, user data, training, catalog approval, or runtime activation.
"""
from __future__ import annotations

import argparse
from datetime import datetime
import hashlib
from pathlib import Path
import platform
from statistics import mean

import sklearn

from .data import load_catalog, read_json, write_json
from .engine import Profile, Ranker
from .evaluate import metrics

LABEL_SOURCE = "technical_scenario_oracle_not_human_reviewed"
METHODS = ("knowledge", "content", "hybrid")
ROOT = Path(__file__).parent
FIXTURES = ROOT / "fixtures"


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def _profile(data):
    row = dict(data)
    if row.get("synthetic") is not True:
        raise ValueError("Synthetic profiles only")
    for field in ("skills", "topics", "goals", "completed"):
        row[field] = tuple(row.get(field, ()))
    if row.get("due_at") is not None:
        row["due_at"] = {key: datetime.fromisoformat(value)
                         for key, value in row["due_at"].items()}
    return Profile(**row)


def _quality(ranked, grades, k):
    if not grades:
        return None
    # The existing metric helper takes arbitrary K but retains legacy key
    # names for the original @5 report; re-label them at the actual K.
    values = metrics(ranked, grades, k=k)
    return {f"{name}_at_{k}": values[f"{name}_at_5"]
            for name in ("precision", "recall", "ndcg")}


def _cohort_summary(rows, k):
    scored = [row["quality"] for row in rows if row["quality"] is not None]
    return {
        "profiles": len(rows),
        "served_profiles": sum(bool(row["ranked"]) for row in rows),
        "quality_evaluated_profiles": len(scored),
        "quality": {
            f"{name}_at_{k}": mean(values) if values else None
            for name in ("precision", "recall", "ndcg")
            for values in [[row[f"{name}_at_{k}"] for row in scored
                            if row[f"{name}_at_{k}"] is not None]]
        },
    }


def benchmark(catalog_path, scenario_path, real_snapshot_path):
    fixture = read_json(scenario_path)
    if (fixture.get("schema_version") != "rec-synthetic-oracle-v1"
            or fixture.get("label_source") != LABEL_SOURCE):
        raise ValueError("Explicit technical synthetic provenance required")
    k = fixture["k"]
    if type(k) is not int or k < 1:
        raise ValueError("Positive integer K required")
    now = datetime.fromisoformat(fixture["evaluation_as_of"])
    if now.tzinfo is None or now.utcoffset() is None:
        raise ValueError("Timezone-aware evaluation time required")
    catalog = load_catalog(catalog_path)
    if not catalog or not all(c.synthetic for c in catalog):
        raise ValueError("The scenario catalog must be synthetic only")
    if len({c.content_id for c in catalog}) != len(catalog):
        raise ValueError("Scenario fixture requires globally unique content IDs")
    real = load_catalog(real_snapshot_path)
    if any(c.synthetic for c in real):
        raise ValueError("The real snapshot audit must not use synthetic content")
    ranker = Ranker()
    cases = []
    seen = set()
    for case in fixture["cases"]:
        profile = _profile(case["profile"])
        if profile.profile_id in seen:
            raise ValueError("Duplicate scenario profile")
        seen.add(profile.profile_id)
        if not isinstance(case.get("scenario"), str) or not case["scenario"].strip():
            raise ValueError("A scenario rationale is required")
        grades = case["grades"]
        if not isinstance(grades, dict) or any(
                type(grade) is not int or not 0 <= grade <= 3
                for grade in grades.values()):
            raise ValueError("Each fixed grade must be integer 0..3")
        pool = ranker.candidates(catalog, profile, now, allow_synthetic=True)
        if set(grades) != {c.content_id for c in pool}:
            raise ValueError(f"Fixed oracle coverage differs from eligibility: {profile.profile_id}")
        # The normal gate must not admit the synthetic scenario catalog.
        if ranker.candidates(catalog, profile, now, allow_synthetic=False):
            raise ValueError("Synthetic candidate escaped the normal gate")
        cases.append((profile, case["scenario"], dict(grades)))
    if not cases:
        raise ValueError("At least one scenario is required")
    methods = {}
    for method in METHODS:
        rows = []
        violations = mismatches = 0
        for profile, scenario, grades in cases:
            result = ranker.rank(catalog, profile, method, k=k,
                                 now=now, allow_synthetic=True)
            reverse = ranker.rank(list(reversed(catalog)), profile, method, k=k,
                                  now=now, allow_synthetic=True)
            ids = [r["content_id"] for r in result]
            violations += sum(item not in grades for item in ids)
            mismatches += int(result != reverse)
            if len(ids) != len(set(ids)) or len(ids) > k:
                raise ValueError("Duplicate or oversized ranking")
            if violations:
                raise ValueError("Ranking returned an ineligible item")
            rows.append({
                "profile_id": profile.profile_id,
                "cohort": "cold_start" if profile.cold_start else "returning",
                "scenario": scenario,
                "eligible_count": len(grades),
                "ranked": ids,
                "quality": _quality(ids, grades, k),
            })
        methods[method] = {
            "eligibility_violations": violations,
            "reversed_input_mismatches": mismatches,
            "overall": _cohort_summary(rows, k),
            "cold_start": _cohort_summary(
                [r for r in rows if r["cohort"] == "cold_start"], k),
            "returning": _cohort_summary(
                [r for r in rows if r["cohort"] == "returning"], k),
            "scenarios": rows,
        }
    real_counts = {
        p.profile_id: len(ranker.candidates(real, p, now, allow_synthetic=False))
        for p, _, _ in cases
    }
    return {
        "schema_version": "rec-synthetic-scenario-report-v1",
        "label_source": LABEL_SOURCE,
        "human_reviewed": False,
        "real_learner_count": 0,
        "algorithm_version": ranker.version,
        "evaluation_as_of": now.isoformat(),
        "k": k,
        "precision_denominator": "fixed K, even when fewer than K items eligible",
        "binary_relevance_min_grade": 2,
        "graded_gain": "2^grade-1",
        "python": platform.python_version(),
        "sklearn": sklearn.__version__,
        "catalog_sha256": digest(catalog_path),
        "scenario_sha256": digest(scenario_path),
        "real_snapshot_sha256": digest(real_snapshot_path),
        "engine_sha256": digest(ROOT / "engine.py"),
        "weights_sha256": digest(ROOT / "weights.v1.json"),
        "metric_helper_sha256": digest(ROOT / "evaluate.py"),
        "harness_sha256": digest(__file__),
        "synthetic_catalog_size": len(catalog),
        "synthetic_profiles": len(cases),
        "eligible_labeled_pairs": sum(len(g) for _, _, g in cases),
        "empty_eligible_profiles": sum(not g for _, _, g in cases),
        "production_snapshot_audit": {
            "input": "existing historical catalog.real.json; not a live DB query",
            "catalog_size": len(real),
            "eligible_by_synthetic_profile": real_counts,
            "profiles_with_eligible_items": sum(bool(x) for x in real_counts.values()),
            "live_production_eligibility_verified": False,
        },
        "methods": methods,
        "limitations": [
            "Scenario expectations are predeclared technical fixtures by the implementer, not independent expert judgments.",
            "Results measure agreement with these labels only, not learner relevance, clicks, retention, or learning outcomes.",
            "The catalog has twelve synthetic CEFR vocabulary/grammar items; it omits many live skills and uses overlapping goal tags.",
            "Knowledge is the implemented REC-01 feature baseline, not the separate Flutter Home rule planner.",
            "No change to runtime Recommendation, user data, approvals, or backend configuration.",
        ],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--catalog", default=str(FIXTURES / "catalog.synthetic.json"))
    parser.add_argument("--scenarios", default=str(FIXTURES / "ranking_scenarios.synthetic.json"))
    parser.add_argument("--real-snapshot", default=str(FIXTURES / "catalog.real.json"))
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    report = benchmark(args.catalog, args.scenarios, args.real_snapshot)
    write_json(args.output, report)
    print(f"{args.output}: {report['synthetic_profiles']} synthetic scenarios, "
          f"{report['eligible_labeled_pairs']} eligible labels, not human-reviewed")


if __name__ == "__main__":
    main()
