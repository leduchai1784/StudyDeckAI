#!/usr/bin/env python3
"""Offline schema parity checks for untouched Codex proposal fixtures and v1 tool locks."""
from __future__ import annotations
import argparse
import hashlib
import importlib.metadata
import json
import sys
import time
from pathlib import Path

from jsonschema import Draft202012Validator, FormatChecker

PROPOSED = {"get_knowledge_mastery", "get_assessment_results"}
APPROVED = {
    "get_user_profile", "get_learning_progress", "get_skill_mastery",
    "get_due_reviews", "search_lessons", "recommend_lessons",
    "retrieve_knowledge", "create_study_plan", "update_study_plan",
}
EXPECTED = {
    "mastery-input": True, "mastery-owner-forgery": False,
    "mastery-unknown-output": True, "mastery-fabricated-no-evidence": False,
    "assessment-input": True, "assessment-owner-forgery": False,
    "assessment-unavailable": True, "assessment-key-leak": False,
}


def read(path: Path):
    def refuse_nonfinite(value):
        raise ValueError(f"Non-finite JSON constant: {value}")

    return json.loads(path.read_text(encoding="utf-8-sig"), parse_constant=refuse_nonfinite)


def need(ok, message):
    if not ok:
        raise RuntimeError(message)


def leaf_issues(error):
    if error.context:
        for child in error.context:
            yield from leaf_issues(child)
    else:
        yield {"path": ".".join(map(str, error.absolute_path)) or "$", "rule": error.validator, "message": error.message}


def run(proposals: Path, base: Path):
    start = time.perf_counter()
    hashes = {}
    fixtures_path = proposals / "agent-fixtures.json"
    fixtures = read(fixtures_path)
    need(len(fixtures) == len(EXPECTED) and {x["name"]: x["valid"] for x in fixtures} == EXPECTED,
         "Handover fixtures were removed, renamed, duplicated, or changed expected verdicts")
    hashes[fixtures_path.name] = hashlib.sha256(fixtures_path.read_bytes()).hexdigest()
    validators = {}
    for tool in sorted(PROPOSED):
        for direction in ("input", "output"):
            key = f"{tool}.{direction}"
            path = proposals / f"{key}.schema.json"
            schema = read(path)
            Draft202012Validator.check_schema(schema)
            need("/proposals/agent/" in schema["$id"], f"Not in proposal namespace: {path.name}")
            validators[key] = Draft202012Validator(schema, format_checker=FormatChecker())
            hashes[path.name] = hashlib.sha256(path.read_bytes()).hexdigest()
    rows = []
    for row in fixtures:
        errors = list(validators[row["schema"]].iter_errors(row["value"]))
        issues = [i for error in errors for i in leaf_issues(error)]
        observed = not errors
        need(observed is row["valid"], f'{row["name"]}: observed={observed}; expected={row["valid"]}; {issues}')
        if row["name"].endswith("owner-forgery"):
            need(any(i["rule"] == "additionalProperties" and "user_id" in i["message"] for i in issues),
                 f'{row["name"]}: did not reject caller owner field independently')
        if row["name"] == "mastery-fabricated-no-evidence":
            need(any(i["path"] == "result.items.0.mastery" and i["rule"] == "type" for i in issues),
                 "Missing numeric mastery rejection at zero evidence")
        if row["name"] == "assessment-key-leak":
            need(any(i["path"] == "result" and i["rule"] == "additionalProperties" and "correct_answer" in i["message"] for i in issues),
                 "Missing answer leak rejection in result")
        rows.append({"fixture": row["name"], "expected": "ACCEPTED" if row["valid"] else "REJECTED",
                     "observed": "ACCEPTED" if observed else "REJECTED", "status": "PASS", "release_test": False})
    for direction in ("call", "result"):
        path = base / f"agent_tool_{direction}.schema.json"
        schema = read(path)
        drafts = schema["oneOf"]
        variants = [v["properties"]["tool_name"]["const"] for v in drafts
                    if "const" in v["properties"]["tool_name"]]
        need(set(variants) == APPROVED and len(variants) == len(APPROVED), f"Changed v1 variants in {path.name}")
        for variant in drafts:
            tool_schema = variant["properties"]["tool_name"]
            need("enum" not in tool_schema or set(tool_schema["enum"]) == APPROVED,
                 f"Changed v1 error tool names in {path.name}")
        need(all(v.get("additionalProperties") is False for v in drafts), f"Top-level v1 payload opened: {path.name}")
        hashes[path.name] = hashlib.sha256(path.read_bytes()).hexdigest()
    return {
        "status": "PASS", "structural_fixtures": rows,
        "v1_tool_variants": sorted(APPROVED), "proposal_tool_names": sorted(PROPOSED),
        "python": sys.version.split()[0],
        "dependencies": {x: importlib.metadata.version(x) for x in ("jsonschema", "referencing")},
        "path_role_sha256": hashes, "elapsed_seconds": round(time.perf_counter() - start, 4),
        "runtime_owner_and_consent_validation": "BLOCKED_NOT_IMPLEMENTED"
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("proposal_dir", type=Path)
    parser.add_argument("approved_v1_agent_schema_dir", type=Path)
    args = parser.parse_args()
    print(json.dumps(run(args.proposal_dir, args.approved_v1_agent_schema_dir), indent=2))
