"""Small technical fixtures only; real corpus findings come from the full run."""
from copy import deepcopy
import json
from pathlib import Path
import tempfile
import unittest

from vocabulary_quality import clean, duplicates, extract, inspect, replay, run


def record(identity="id-1", term="word"):
    return {"id": identity, "lesson_id": "lesson-1", "original_id": 1,
            "namespace": "fixture", "review_status": "pending", "release_state": "pending_review",
            "app_ready": False, "expert_approved": False, "payload_available": True,
            "projection": {"id": identity, "lesson_id": "lesson-1", "term": term, "meaning": "",
                           "pronunciation": "", "example": "", "part_of_speech": "n."},
            "payload": {"id": 1, "title": term, "description": "", "review_status": "pending"}}


class VocabularyQualityTests(unittest.TestCase):
    def test_missing_fields_and_no_imputation(self):
        source = [record()]
        summary, _, _ = inspect(source)
        self.assertEqual(summary["missing"]["meaning_vi"], 1)
        self.assertEqual(summary["missing"]["definition_en"], 1)
        self.assertEqual(clean(source)[0], source)

    def test_normalized_term_duplicates_are_not_semantic_merges(self):
        a, b = record(), record("id-2", " WORD ")
        b["projection"]["meaning"] = "different sense"
        result = duplicates([a, b])
        self.assertEqual(result["normalized_term"]["excess_records"], 1)
        self.assertEqual(result["identical_content_fields"]["excess_records"], 0)

    def test_exact_content_duplicates_ignore_uuid_but_keep_pos(self):
        a, b = record(), record("id-2")
        self.assertEqual(duplicates([a, b])["identical_content_fields"]["groups"], 1)
        b["projection"]["part_of_speech"] = "v."
        self.assertEqual(duplicates([a, b])["identical_content_fields"]["groups"], 0)

    def test_safe_trim_mirrors_fields_and_rolls_back_exactly(self):
        source = [record(term=" word ")]
        after, changes = clean(source)
        self.assertEqual(after[0]["projection"]["term"], "word")
        self.assertEqual(after[0]["payload"]["title"], "word")
        self.assertEqual(replay(after, changes, reverse=True), source)
        self.assertEqual(source[0]["review_status"], after[0]["review_status"])
        self.assertEqual(clean(after)[1], [])

    def test_replay_rejects_stale_before_image(self):
        source = [record(term=" word ")]
        _, changes = clean(source)
        source[0]["projection"]["term"] = "a concurrent edit"
        with self.assertRaises(ValueError):
            replay(source, changes)

    def test_flags_are_not_confirmed_semantic_errors(self):
        source = record()
        source["payload"]["quality_flags"] = [{"code": "possible_example_pos_mismatch"}] * 2
        summary, _, _ = inspect([source])
        self.assertEqual(summary["source_flag_counts"]["possible_example_pos_mismatch"], 2)
        self.assertEqual(summary["issue_counts"]["source_flag:possible_example_pos_mismatch"], 1)

    def test_ipa_variant_and_primary_missing_are_separate(self):
        source = record()
        source["payload"]["ipa_uk"] = "/wɜːd/"
        summary, _, _ = inspect([source])
        self.assertEqual(summary["missing"]["ipa"], 1)
        self.assertEqual(summary["missing"]["ipa_all_variants"], 0)

    def test_bindings_not_fuzzy_terms_and_keep_seed(self):
        snapshot = {"courses": [{"id": "c", "topic": "fixture", "description": "{}"}],
                    "lessons": [{"id": "lesson-1", "course_id": "c", "content": json.dumps({
                        "payload": {"words": [{"id": 1, "title": "word"}]},
                        "vocabulary_bindings": [{"original_id": 1, "vocabulary_id": "id-1"}]})}],
                    "vocabulary": [record()["projection"], dict(record("seed")["projection"], lesson_id="seed-lesson")]}
        result = extract(snapshot)
        self.assertEqual(result[0]["original_id"], 1)
        self.assertFalse(result[1]["payload_available"])
        snapshot["vocabulary"].append(deepcopy(snapshot["vocabulary"][0]))
        with self.assertRaises(ValueError):
            extract(snapshot)

    def test_existing_output_is_not_overwritten(self):
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaises(ValueError):
                run("unused-source", Path(folder))


if __name__ == "__main__":
    unittest.main()
