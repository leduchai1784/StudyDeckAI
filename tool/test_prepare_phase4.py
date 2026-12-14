import hashlib
import json
import unittest
from unittest.mock import patch

import prepare_phase4 as pilot


class Phase4Test(unittest.TestCase):
    def test_exact_projection_and_public_inputs(self):
        with patch.object(pilot, "read", wraps=pilot.read) as read:
            pack = pilot.project()
        self.assertEqual({call.args[0] for call in read.call_args_list}, {
            "PILOT_DATASET_MANIFEST", "lesson_content", "vocabulary",
            "grammar", "vocabulary_lesson_links", "four_skills"})
        self.assertEqual(list(pack), ["unit." + u for u in pilot.UNITS])
        for unit, lessons in pack.items():
            self.assertEqual(list(lessons), [
                f"lesson.{unit[5:]}.{s}" for s in pilot.SKILLS])
            for paragraphs in lessons.values():
                self.assertGreater(len(paragraphs), 1)
                self.assertTrue(all(isinstance(p, str) and p.strip() for p in paragraphs))
        canonical = json.dumps(pack, ensure_ascii=False, separators=(",", ":"))
        digest = hashlib.sha256(canonical.encode()).hexdigest()
        repository = pilot.ROOT / "lib/features/learning/pilot/pilot_repository.dart"
        self.assertIn(digest, repository.read_text())

    def test_private_fields_do_not_cross_projection(self):
        original = pilot.read
        def poisoned(name):
            data = original(name)
            if name == "four_skills":
                for row in data:
                    for key in ("answer_evidence", "explanations", "criteria",
                                "original_sample_responses", "original_sample_answers",
                                "transcript_segments", "common_errors"):
                        row["record"][key] = "PRIVATE_SENTINEL"
            if name == "lesson_content":
                for row in data:
                    for block in row["record"]["content_blocks"]:
                        if not block["block_id"].endswith(".warmup"):
                            block["text"] = "PRIVATE_SENTINEL"
            return data
        with patch.object(pilot, "read", side_effect=poisoned):
            self.assertNotIn("PRIVATE_SENTINEL", json.dumps(pilot.project()))


if __name__ == "__main__":
    unittest.main()
