import copy
import json
import tempfile
import subprocess
import sys
import unittest
from pathlib import Path
from prepare import prepare, prepare_metadata, hash_text, SCHEMA_BATCH, SCHEMA_CATALOG, RUBRIC, word_count, read

REV = "a" * 40
DATE = "2026-12-24T08:15:00Z"
PROMPT = "Discuss a synthetic technical exercise."


def inputs(all_eligible=False):
    catalog = dict(schema=SCHEMA_CATALOG, mode="technical_fixture",
                   catalog_sha256="1" * 64, release_sha256="2" * 64,
                   prompts=[dict(prompt_id="fixture-task2", prompt_sha256=hash_text(PROMPT),
                                 task_type="task2", min_words=250, has_image=False)])
    cases = []
    for n in range(1, 5):
        cases.append(dict(case_id=f"case-{n:03d}", prompt_id="fixture-task2",
                          prompt_text=PROMPT, essay=((f"fixture{n} ") * 250).strip(),
                          consent_scenario="would_confirm", expected="eligible"))
    if not all_eligible:
        cases[2].update(essay="short technical control", expected="short")
        cases[3].update(consent_scenario="would_cancel", expected="cancelled")
    return dict(schema=SCHEMA_BATCH, mode="technical_fixture", rubric_version=RUBRIC, cases=cases), catalog


class TestPreflight(unittest.TestCase):
    def test_four_positive_limit_two_and_utc_reset(self):
        plan = prepare(*inputs(True), REV, DATE, 2, 6)
        self.assertEqual(plan["case_count"], 4)
        self.assertEqual(plan["eligible_count"], 4)
        self.assertEqual(plan["proposed_smoke_case_ids"], ["case-001", "case-002"])
        self.assertEqual(plan["held_eligible_case_ids"], ["case-003", "case-004"])
        self.assertEqual(plan["next_reset_utc"], "2026-12-25T00:00:00Z")
        self.assertEqual(plan["next_reset_vietnam"], "2026-12-25T07:00:00+07:00")
        self.assertGreater(plan["minimum_seconds_between_reservations"], 60)
        self.assertEqual(plan["provider_calls"], 0)
        self.assertEqual(plan["reservation_calls"], 0)
        self.assertEqual(plan["scores_generated"], 0)
        self.assertFalse(plan["execution_authorized"])

    def test_unknown_and_global_remaining(self):
        plan = prepare(*inputs(True), REV, DATE)
        self.assertEqual(plan["proposed_smoke_case_ids"], [])
        self.assertEqual(len(plan["held_eligible_case_ids"]), 4)
        self.assertEqual(len(prepare(*inputs(True), REV, DATE, 2, 1)["proposed_smoke_case_ids"]), 1)
        self.assertEqual(len(prepare(*inputs(True), REV, DATE, 0, 6)["proposed_smoke_case_ids"]), 0)

    def test_short_cancel_no_call_controls(self):
        plan = prepare(*inputs(), REV, DATE, 2, 6)
        self.assertTrue(plan["all_expectations_match"])
        self.assertEqual(plan["no_call_control_ids"], ["case-003", "case-004"])
        self.assertEqual(plan["cases"][2]["state"], "short")
        self.assertEqual(plan["cases"][3]["state"], "cancelled")

    def test_changed_prompt_task_image_and_minimum(self):
        batch, catalog = inputs()
        batch["cases"][0].update(prompt_text="wrong prompt", expected="prompt_unavailable")
        self.assertEqual(prepare(batch, catalog, REV, DATE)["cases"][0]["state"], "prompt_unavailable")
        for change in (dict(has_image=True), dict(task_type="task1"), dict(min_words=300)):
            batch, catalog = inputs()
            catalog["prompts"][0].update(change)
            plan = prepare(batch, catalog, REV, DATE, 2, 6)
            self.assertFalse(plan["all_expectations_match"])
            self.assertEqual(plan["proposed_smoke_case_ids"], [])

    def test_punctuation_or_digit_padding_is_not_an_eligible_essay(self):
        for essay, lexical, wire in (
                ("word " * 249 + "... " * 21, 249, 270),
                ("123 ... " * 130, 0, 260)):
            with self.subTest(lexical=lexical):
                b, c = inputs()
                b["cases"][0].update(essay=essay.strip(), expected="short")
                result = prepare(b, c, REV, DATE, 2, 6)
                row = result["cases"][0]
                self.assertEqual(row["state"], "short")
                self.assertEqual(row["normalized_word_count"], wire)
                self.assertEqual(row["practice_word_count"], lexical)
                self.assertTrue(result["all_expectations_match"])
                self.assertNotIn("case-001", result["proposed_smoke_case_ids"])
                self.assertIn("case-001", result["no_call_control_ids"])
                self.assertEqual(result["provider_calls"], 0)
                self.assertEqual(result["reservation_calls"], 0)
                self.assertFalse(result["execution_authorized"])

    def test_valid_lexical_minimum_does_not_change_wire_count(self):
        b, c = inputs()
        b["cases"][0].update(essay=("học " * 250 + "... " * 20).strip())
        result = prepare(b, c, REV, DATE, 2, 6)
        row = result["cases"][0]
        self.assertEqual(row["state"], "eligible")
        self.assertEqual(row["normalized_word_count"], 270)
        self.assertEqual(row["practice_word_count"], 250)
        self.assertIn("case-001", result["proposed_smoke_case_ids"])
        # The catalog minimum can be above 250 even for the same draft.
        c["prompts"][0]["min_words"] = 260
        self.assertEqual(prepare(b, c, REV, DATE)["cases"][0]["state"], "short")
        self.assertEqual(result["provider_calls"], 0)
        self.assertEqual(result["reservation_calls"], 0)

    def test_missing_expected_mismatch_never_selects(self):
        b, c = inputs()
        b["cases"][0]["essay"] = "tiny"
        p = prepare(b, c, REV, DATE, 2, 6)
        self.assertFalse(p["all_expectations_match"])
        self.assertEqual(p["proposed_smoke_case_ids"], [])

    def test_utf16_and_utf8_size_limits(self):
        b, c = inputs()
        b["cases"][0].update(essay="🦉" * 8001, expected="oversize")
        p = prepare(b, c, REV, DATE, 2, 6)
        self.assertEqual(p["cases"][0]["state"], "oversize")
        b, c = inputs()
        b["cases"][0].update(essay="\x01" * 15000, expected="oversize")
        p = prepare(b, c, REV, DATE, 2, 6)
        self.assertGreater(p["cases"][0]["estimated_request_bytes"], 65536)
        self.assertEqual(p["cases"][0]["state"], "oversize")

    def test_ecmascript_whitespace(self):
        self.assertEqual(word_count("one\u00a0two\u2028three"), 3)
        self.assertEqual(word_count("a\u0085b"), 1)

    def test_duplicate_case_or_eligible_draft(self):
        b, c = inputs(True)
        b["cases"][1]["case_id"] = "case-001"
        with self.assertRaises(ValueError):
            prepare(b, c, REV, DATE)
        b, c = inputs(True)
        b["cases"][1]["essay"] = b["cases"][0]["essay"]
        with self.assertRaises(ValueError):
            prepare(b, c, REV, DATE)

    def test_closed_schema_quota_revision_and_mode(self):
        for account, global_ in [(3, 6), (2, 7), (1, None), (True, 1), (-1, 1)]:
            with self.assertRaises(ValueError):
                prepare(*inputs(), REV, DATE, account, global_)
        b, c = inputs()
        b["cases"][0]["account_id"] = "forbidden"
        with self.assertRaises(ValueError):
            prepare(b, c, REV, DATE)
        with self.assertRaises(ValueError):
            prepare(*inputs(), "bad", DATE)
        b, c = inputs()
        b["mode"] = "real_learner"
        with self.assertRaises(ValueError):
            prepare(b, c, REV, DATE)

    def test_no_raw_input_or_human_labels_in_output(self):
        plan = prepare(*inputs(), REV, DATE)
        out = json.dumps(plan)
        self.assertNotIn(PROMPT, out)
        self.assertNotIn("short technical control", out)
        self.assertNotIn("fixture1 fixture1", out)
        self.assertEqual(plan["human_reference_status"], "not_verified_or_created")

    def test_cli_on_private_temp_fixture(self):
        b, c = inputs(True)
        with tempfile.TemporaryDirectory() as directory:
            batch = Path(directory) / "batch.json"
            catalog = Path(directory) / "catalog.json"
            batch.write_text(json.dumps(b))
            catalog.write_text(json.dumps(c))
            args = [sys.executable, str(Path(__file__).with_name("prepare.py")),
                    str(batch), str(catalog), "--revision", REV,
                    "--as-of-utc", DATE, "--account-remaining", "2",
                    "--global-remaining", "6"]
            run = subprocess.run(args, capture_output=True, text=True)
            self.assertEqual(run.returncode, 0)
            plan = json.loads(run.stdout)
            self.assertEqual(plan["proposed_smoke_case_ids"], ["case-001", "case-002"])
            self.assertFalse(plan["execution_authorized"])
            self.assertNotIn(PROMPT, run.stdout)
            b["cases"][0]["essay"] = "tiny"
            batch.write_text(json.dumps(b))
            mismatch = subprocess.run(args, capture_output=True, text=True)
            self.assertEqual(mismatch.returncode, 3)
            self.assertEqual(json.loads(mismatch.stdout)["proposed_smoke_case_ids"], [])

    def test_metadata_only_holds_every_case_and_no_human_scores(self):
        meta = dict(schema="writing-rubric-metadata-inventory-v1",
                    inventory_sha256="a"*64, private_manifest_sha256="b"*64,
                    cases=[dict(case_alias=f"fixture_{n}", word_count=250+n) for n in range(4)],
                    human_reference="not_provided", provider_execution="not_authorized")
        result = prepare_metadata(meta, REV, DATE)
        self.assertFalse(result["hashes_recomputed"])
        self.assertIsNone(result["eligible_count"])
        self.assertEqual(result["proposed_smoke_case_ids"], [])
        self.assertEqual(result["held_case_count"], 4)
        self.assertEqual(result["maximum_if_eligible_authorized_and_quota_verified"], 2)
        self.assertFalse(result["execution_authorized"])
        self.assertTrue(all(row["reference_scores"] is None for row in result["cases"]))
        bounded = prepare_metadata(meta, REV, DATE, 1, 6)
        self.assertEqual(bounded["maximum_if_eligible_authorized_and_quota_verified"], 1)
        self.assertEqual(bounded["proposed_smoke_case_ids"], [])
        self.assertEqual(bounded["held_case_count"], 4)
        self.assertTrue(all(row["eligible"] is None for row in bounded["cases"]))
        meta["cases"][0]["essay"] = "private"
        with self.assertRaises(ValueError):
            prepare_metadata(meta, REV, DATE)

    def test_bad_json(self):
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / "bad.json"
            file.write_text('{"case":0,"case":1}')
            with self.assertRaises(ValueError):
                read(file)


if __name__ == "__main__":
    unittest.main()
