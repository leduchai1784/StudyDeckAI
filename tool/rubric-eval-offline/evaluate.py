"""Offline rubric metrics. No network, model, credentials, or learner content."""
import argparse
import hashlib
import json
import math
import re
import sys
from pathlib import Path

WRITING = ("task_response", "coherence", "lexical", "grammar")
SPEAKING = {
    "fidelity": {"aligned", "repeat"},
    "clarity": {"clear", "unclear_ending"},
    "rhythm": {"break", "joined"},
    "stress": {"rise", "fall"},
}
MANIFEST_VERSION = "studydeck-rubric-eval-manifest-v1"
RUN_VERSION = "studydeck-rubric-eval-run-v1"
MAX_BYTES = 4 * 1024 * 1024
MAX_CASES = 1000


def fail():
    # Never echo user-supplied values, IDs, payloads, or filenames.
    raise ValueError("invalid rubric evaluation input")


def exact(obj, keys):
    if type(obj) is not dict or set(obj) != set(keys):
        fail()


def valid_id(value):
    return type(value) is str and re.fullmatch(r"case-[0-9]{3,6}", value) is not None


def no_duplicates(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            fail()
        result[key] = value
    return result


def read_json(path):
    with Path(path).open("rb") as file:
        data = file.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        fail()
    return json.loads(data.decode("utf-8"), object_pairs_hook=no_duplicates,
                      parse_constant=lambda _: fail())


def digest(manifest):
    canonical = json.dumps(manifest, ensure_ascii=False, sort_keys=True,
                           separators=(",", ":"), allow_nan=False).encode("utf-8")
    return hashlib.sha256(canonical).hexdigest()


def validate_labels(task, labels):
    criteria = WRITING if task == "writing_task2" else SPEAKING
    exact(labels, criteria)
    if task == "writing_task2":
        for score in labels.values():
            if type(score) not in (int, float) or not math.isfinite(score) or not 1 <= score <= 9 or score * 2 != int(score * 2):
                fail()
    else:
        for key, finding in labels.items():
            if type(finding) is not str or finding not in SPEAKING[key]:
                fail()


def ratio(n, d):
    return None if not d else round(n / d, 6)


def percentile(values, p):
    return None if not values else sorted(values)[math.ceil(p * len(values)) - 1]


def evaluate(manifest, run):
    exact(manifest, ("schema", "task", "data_class", "reference_kind", "corpus_sha256", "rubric_version", "cases"))
    if manifest["schema"] != MANIFEST_VERSION or manifest["task"] not in ("writing_task2", "shadowing_read_aloud"):
        fail()
    task = manifest["task"]
    expected_version = "studydeck-writing-task2-v1" if task == "writing_task2" else "shadowing-read-aloud-v1"
    pin = manifest["corpus_sha256"]
    if manifest["rubric_version"] != expected_version or type(pin) is not str or not re.fullmatch(r"[a-f0-9]{64}", pin):
        fail()
    data_class = manifest["data_class"]
    if data_class == "technical_fixture":
        if manifest["reference_kind"] != "synthetic_technical":
            fail()
        fixture = True
    elif data_class in ("approved_synthetic", "approved_consented"):
        if manifest["reference_kind"] != "independent_human_adjudicated":
            fail()
        fixture = False
    else:
        fail()
    cases = manifest["cases"]
    if type(cases) is not list or not 1 <= len(cases) <= MAX_CASES:
        fail()
    truths = {}
    for case in cases:
        exact(case, ("case_id", "expected", "reference"))
        ident = case["case_id"]
        if not valid_id(ident) or ident in truths:
            fail()
        if case["expected"] == "assess":
            validate_labels(task, case["reference"])
        elif case["expected"] != "abstain" or case["reference"] is not None:
            fail()
        truths[ident] = case

    exact(run, ("schema", "manifest_sha256", "execution", "model_alias", "model_build_verified", "outcomes"))
    if run["schema"] != RUN_VERSION or run["manifest_sha256"] != digest(manifest):
        fail()
    if run["execution"] != ("mock" if fixture else "authorized_provider"):
        fail()
    alias = run["model_alias"]
    if fixture:
        if alias != "fixture" or run["model_build_verified"] is not False:
            fail()
    elif type(alias) is not str or not re.fullmatch(r"[a-z0-9][a-z0-9._-]{0,63}", alias) or alias == "fixture":
        fail()
    if type(run["model_build_verified"]) is not bool:
        fail()
    outcomes = run["outcomes"]
    if type(outcomes) is not list or len(outcomes) != len(truths):
        fail()

    seen = set()
    status = {"assessed": 0, "unassessed": 0, "failure": 0, "invalid": 0, "missing": 0}
    eligible_status = dict.fromkeys(status, 0)
    negative_status = dict.fromkeys(status, 0)
    diffs = {key: [] for key in (WRITING if task == "writing_task2" else SPEAKING)}
    eligible = negative = valid = correct_abstention = negative_calls = negative_assessed = provider_calls = 0
    latency = []
    for row in outcomes:
        exact(row, ("case_id", "status", "criteria", "evidence_valid", "provider_called", "latency_ms"))
        ident = row["case_id"]
        state = row["status"]
        called = row["provider_called"]
        evidence = row["evidence_valid"]
        elapsed = row["latency_ms"]
        if not valid_id(ident) or ident not in truths or ident in seen or type(state) is not str or state not in status:
            fail()
        if type(called) is not bool or type(evidence) is not bool:
            fail()
        if fixture and (called or elapsed is not None):
            fail()
        if elapsed is not None:
            if not called or type(elapsed) is not int or not 0 <= elapsed <= 24 * 60 * 60 * 1000:
                fail()
            latency.append(elapsed)
        if state == "assessed":
            if not evidence or (not fixture and not called):
                fail()
            validate_labels(task, row["criteria"])
        elif row["criteria"] is not None or evidence:
            fail()
        if state == "missing" and called:
            fail()
        seen.add(ident)
        status[state] += 1
        provider_calls += int(called)
        case = truths[ident]
        if case["expected"] == "assess":
            eligible += 1
            eligible_status[state] += 1
            if state == "assessed":
                valid += 1
                for key, ref in case["reference"].items():
                    value = row["criteria"][key]
                    diffs[key].append(abs(value - ref) if task == "writing_task2" else int(value == ref))
        else:
            negative += 1
            negative_status[state] += 1
            negative_calls += int(called)
            negative_assessed += int(state == "assessed")
            correct_abstention += int(state == "unassessed" and not called)
    if seen != set(truths):
        fail()

    metrics = {}
    for key, values in diffs.items():
        n = len(values)
        if task == "writing_task2":
            metrics[key] = {"n": n, "mae": ratio(sum(values), n),
                            "within_half_step": ratio(sum(v <= 0.5 for v in values), n),
                            "within_one_step": ratio(sum(v <= 1 for v in values), n)}
        else:
            metrics[key] = {"n": n, "categorical_agreement": ratio(sum(values), n)}
    return {
        "schema": "studydeck-rubric-eval-report-v1",
        "task": task,
        "data_class": data_class,
        "reference_kind": manifest["reference_kind"],
        "execution": run["execution"],
        "interpretation": "fixture_arithmetic_only" if fixture else "caller_attested_authorized_evaluation_not_independent_validation",
        "manifest_sha256": run["manifest_sha256"],
        "corpus_sha256": pin, "rubric_version": expected_version,
        "model_alias": alias,
        "model_build_verified": run["model_build_verified"],
        "cases": len(truths), "expected_assessable": eligible,
        "valid_assessed": valid, "coverage": ratio(valid, eligible),
        "status_counts": status, "assessable_status_counts": eligible_status,
        "negative_status_counts": negative_status, "expected_abstain": negative,
        "correct_no_call_abstention_count": correct_abstention,
        "correct_no_call_abstention_rate": ratio(correct_abstention, negative),
        "negative_provider_calls": negative_calls, "negative_assessed": negative_assessed,
        "provider_calls": provider_calls, "criterion_metrics": metrics,
        "latency_ms": {"sample_count": len(latency), "p50": percentile(latency, .50),
                       "p95": percentile(latency, .95)},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest")
    parser.add_argument("run")
    args = parser.parse_args()
    try:
        result = evaluate(read_json(args.manifest), read_json(args.run))
    except (OSError, ValueError, TypeError, OverflowError):
        print("Invalid rubric evaluation input; no report generated.", file=sys.stderr)
        return 2
    print(json.dumps(result, sort_keys=True, indent=2, allow_nan=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
