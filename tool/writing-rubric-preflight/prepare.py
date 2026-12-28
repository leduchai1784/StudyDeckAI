"""Prepare a private four-case Writing pilot inventory. No network or scoring."""
import argparse
import hashlib
import json
import re
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

SCHEMA_BATCH = "writing-rubric-private-batch-v1"
SCHEMA_CATALOG = "writing-rubric-prompt-pin-v1"
SCHEMA_PLAN = "writing-rubric-preflight-v1"
RUBRIC = "studydeck-writing-task2-v1"
MAX_BYTES = 256 * 1024
CASE_ID = re.compile(r"case-[0-9]{3,6}")
SHA256 = re.compile(r"[a-f0-9]{64}")
SHA = re.compile(r"[a-f0-9]{40}")
# ECMAScript whitespace, matching the Deno handler's split(/\s+/u).
WHITE = r"[\t\n\v\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]"
# Match the audited Dart/Deno practice preflight, not the wire word_count.
PRACTICE_LETTER = re.compile(r"[A-Za-zÀ-ÖØ-öø-ÿĀ-žẠ-ỹ]")


def fail():
    raise ValueError("invalid private preflight input")


def exact(obj, keys):
    if type(obj) is not dict or set(obj) != set(keys):
        fail()


def matches(pattern, value):
    return type(value) is str and pattern.fullmatch(value) is not None


def canonical(text):
    if type(text) is not str:
        fail()
    return re.sub(r"^" + WHITE + r"+|" + WHITE + r"+$", "", text)


def units(text):
    return len(text.encode("utf-16-le")) // 2


def hash_text(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def bounded(value, size):
    return type(value) is str and value == canonical(value) and 0 < units(value) <= size


def word_count(text):
    return len(re.split(WHITE + r"+", text)) if text else 0


def practice_word_count(text):
    """Count only whitespace-delimited tokens containing a supported letter."""
    return sum(PRACTICE_LETTER.search(token) is not None
               for token in re.split(WHITE + r"+", text)) if text else 0


def unique_pairs(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            fail()
        result[key] = value
    return result


def read(path):
    with Path(path).open("rb") as file:
        data = file.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        fail()
    return json.loads(data.decode("utf-8"), object_pairs_hook=unique_pairs,
                      parse_constant=lambda _: fail())


def quota(account, global_):
    if account is None and global_ is None:
        return None
    if type(account) is not int or type(global_) is not int or not 0 <= account <= 2 or not 0 <= global_ <= 6:
        fail()
    return min(account, global_, 2)


def utc_time(value):
    if type(value) is not str or not re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", value):
        fail()
    dt = datetime.strptime(value, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
    return dt


def prepare(batch, catalog, revision, as_of, account_remaining=None,
            global_remaining=None):
    exact(batch, ("schema", "mode", "rubric_version", "cases"))
    exact(catalog, ("schema", "mode", "catalog_sha256", "release_sha256", "prompts"))
    if batch["schema"] != SCHEMA_BATCH or catalog["schema"] != SCHEMA_CATALOG or batch["rubric_version"] != RUBRIC:
        fail()
    if batch["mode"] not in ("technical_fixture", "approved_synthetic_private") or catalog["mode"] != batch["mode"]:
        fail()
    if not matches(SHA, revision) or not matches(SHA256, catalog["catalog_sha256"]) or not matches(SHA256, catalog["release_sha256"]):
        fail()
    now = utc_time(as_of)
    remaining = quota(account_remaining, global_remaining)
    prompts = catalog["prompts"]
    if type(prompts) is not list or not 1 <= len(prompts) <= 50:
        fail()
    pins = {}
    for prompt in prompts:
        exact(prompt, ("prompt_id", "prompt_sha256", "task_type", "min_words", "has_image"))
        if not bounded(prompt["prompt_id"], 160) or prompt["prompt_id"] in pins or not matches(SHA256, prompt["prompt_sha256"]):
            fail()
        if prompt["task_type"] not in ("task1", "task2") or type(prompt["min_words"]) is not int or not 1 <= prompt["min_words"] <= 16000 or type(prompt["has_image"]) is not bool:
            fail()
        pins[prompt["prompt_id"]] = prompt
    if type(batch["cases"]) is not list or len(batch["cases"]) != 4:
        fail()
    rows = []
    ids = set()
    eligible_digests = set()
    for row in batch["cases"]:
        exact(row, ("case_id", "prompt_id", "prompt_text", "essay", "consent_scenario", "expected"))
        if not matches(CASE_ID, row["case_id"]) or row["case_id"] in ids:
            fail()
        if not bounded(row["prompt_id"], 160) or not bounded(row["prompt_text"], 4000) or type(row["essay"]) is not str:
            fail()
        if row["consent_scenario"] not in ("would_confirm", "would_cancel") or row["expected"] not in ("eligible", "short", "cancelled", "prompt_unavailable", "oversize"):
            fail()
        ids.add(row["case_id"])
        essay = canonical(row["essay"])
        count = word_count(essay)
        practice_count = practice_word_count(essay)
        essay_hash = hash_text(essay)
        prompt_hash = hash_text(row["prompt_text"])
        wire = {"operation": "writing_rubric_v1", "consent": "writing_essay_to_provider_v1",
                "input": {"request_id": "0" * 32, "rubric_version": RUBRIC,
                          "prompt_id": row["prompt_id"], "task_type": "task2",
                          "prompt_text": row["prompt_text"], "essay_text": essay, "word_count": count}}
        request_bytes = len(json.dumps(wire, ensure_ascii=False, separators=(",", ":")).encode("utf-8"))
        pin = pins.get(row["prompt_id"])
        minimum = max(250, pin["min_words"]) if pin is not None else None
        if row["consent_scenario"] == "would_cancel":
            state = "cancelled"
        elif pin is None or pin["task_type"] != "task2" or pin["has_image"] or pin["prompt_sha256"] != prompt_hash:
            state = "prompt_unavailable"
        elif units(essay) > 16000 or request_bytes > 65536:
            state = "oversize"
        elif practice_count < minimum:
            state = "short"
        else:
            state = "eligible"
            key = (row["prompt_id"], essay_hash)
            if key in eligible_digests:
                fail()
            eligible_digests.add(key)
        rows.append({"case_id": row["case_id"], "prompt_id": row["prompt_id"],
                     "prompt_sha256": prompt_hash, "essay_sha256": essay_hash,
                     "normalized_word_count": count, "practice_word_count": practice_count,
                     "estimated_request_bytes": request_bytes, "minimum": minimum,
                     "state": state, "expectation_matches": state == row["expected"]})
    match = all(row["expectation_matches"] for row in rows)
    eligible = [row["case_id"] for row in rows if row["state"] == "eligible"]
    # A mismatch or unknown budget must hold everything; selection never grants permission.
    selected = eligible[:remaining] if match and remaining is not None else []
    reset = (now + timedelta(days=1)).replace(hour=0, minute=0, second=0, microsecond=0)
    return {
        "schema": SCHEMA_PLAN, "mode": batch["mode"], "revision": revision,
        "rubric_version": RUBRIC,
        "catalog_sha256": catalog["catalog_sha256"], "release_sha256": catalog["release_sha256"],
        "as_of_utc": as_of, "case_count": len(rows), "cases": rows,
        "all_expectations_match": match,
        "eligible_count": len(eligible), "account_remaining": account_remaining,
        "global_remaining": global_remaining,
        "proposed_smoke_case_ids": selected,
        "held_eligible_case_ids": [ident for ident in eligible if ident not in selected],
        "no_call_control_ids": [row["case_id"] for row in rows if row["state"] != "eligible"],
        "minimum_seconds_between_reservations": 61,
        "next_reset_utc": reset.isoformat().replace("+00:00", "Z"),
        "next_reset_vietnam": reset.astimezone(timezone(timedelta(hours=7))).isoformat(),
        "human_reference_status": "not_verified_or_created",
        "live_prompt_parity_status": "not_verified_by_this_tool",
        "provider_calls": 0, "reservation_calls": 0, "scores_generated": 0,
        "execution_authorized": False,
    }



def prepare_metadata(metadata, revision, as_of, account_remaining=None,
                     global_remaining=None):
    """Inventory-only when the private corpus and approved prompt pins are absent."""
    exact(metadata, ("schema", "inventory_sha256", "private_manifest_sha256",
                     "cases", "human_reference", "provider_execution"))
    if metadata["schema"] != "writing-rubric-metadata-inventory-v1" or not matches(SHA, revision):
        fail()
    if not matches(SHA256, metadata["inventory_sha256"]) or not matches(SHA256, metadata["private_manifest_sha256"]):
        fail()
    if metadata["human_reference"] != "not_provided" or metadata["provider_execution"] != "not_authorized":
        fail()
    cases = metadata["cases"]
    if type(cases) is not list or len(cases) != 4:
        fail()
    seen = set()
    rows = []
    for index, row in enumerate(cases, 1):
        exact(row, ("case_alias", "word_count"))
        alias, words = row["case_alias"], row["word_count"]
        if (type(alias) is not str or not re.fullmatch(r"[a-z][a-z0-9_]{0,31}", alias)
                or alias in seen or type(words) is not int or not 0 <= words <= 16000):
            fail()
        seen.add(alias)
        rows.append({"frozen_case_id": f"case-{index:03d}", "case_alias": alias,
                     "reported_word_count": words, "reported_generic_minimum_met": words >= 250,
                     "eligible": None, "reference_scores": None})
    now = utc_time(as_of)
    remaining = quota(account_remaining, global_remaining)
    reset = (now + timedelta(days=1)).replace(hour=0, minute=0, second=0, microsecond=0)
    return {"schema": "writing-rubric-metadata-report-v1", "revision": revision,
            "as_of_utc": as_of, "mode": "metadata_only_unverified_private_inventory",
            "inventory_sha256_attested": metadata["inventory_sha256"],
            "private_manifest_sha256_attested": metadata["private_manifest_sha256"],
            "hashes_recomputed": False, "case_count": 4, "cases": rows,
            "eligible_count": None, "proposed_smoke_case_ids": [], "held_case_count": 4,
            "maximum_if_eligible_authorized_and_quota_verified": min(2, remaining) if remaining is not None else 2,
            "quota_remaining_verified": False, "minimum_seconds_between_reservations": 61,
            "next_reset_utc": reset.isoformat().replace("+00:00", "Z"),
            "next_reset_vietnam": reset.astimezone(timezone(timedelta(hours=7))).isoformat(),
            "human_reference_status": "not_provided", "live_prompt_parity_status": "not_verified",
            "provider_calls": 0, "reservation_calls": 0, "scores_generated": 0,
            "execution_authorized": False}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("batch")
    parser.add_argument("catalog", nargs="?")
    parser.add_argument("--metadata-only", action="store_true")
    parser.add_argument("--revision", required=True)
    parser.add_argument("--as-of-utc", required=True)
    parser.add_argument("--account-remaining", type=int)
    parser.add_argument("--global-remaining", type=int)
    args = parser.parse_args()
    try:
        if args.metadata_only:
            if args.catalog is not None:
                fail()
            plan = prepare_metadata(read(args.batch), args.revision, args.as_of_utc,
                                    args.account_remaining, args.global_remaining)
        else:
            if args.catalog is None:
                fail()
            plan = prepare(read(args.batch), read(args.catalog), args.revision,
                           args.as_of_utc, args.account_remaining, args.global_remaining)
    except (OSError, ValueError, TypeError, OverflowError):
        print("Invalid private preflight input; no plan generated.", file=sys.stderr)
        return 2
    print(json.dumps(plan, indent=2, sort_keys=True))
    return 0 if args.metadata_only or plan["all_expectations_match"] else 3


if __name__ == "__main__":
    sys.exit(main())
