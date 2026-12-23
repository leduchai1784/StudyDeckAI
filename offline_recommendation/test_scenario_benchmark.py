"""Regression tests for predeclared scenario evaluation; no user relevance labels."""
from copy import deepcopy
import json
from pathlib import Path
import tempfile
import unittest

from .data import read_json, write_json
from .scenario_benchmark import (
    FIXTURES, LABEL_SOURCE, benchmark, _quality,
)


CATALOG = FIXTURES / "catalog.synthetic.json"
SCENARIOS = FIXTURES / "ranking_scenarios.synthetic.json"
REAL = FIXTURES / "catalog.real.json"
REPORT = FIXTURES.parent / "results" / "scenario_benchmark.synthetic.json"


class ScenarioBenchmarkTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.report = benchmark(CATALOG, SCENARIOS, REAL)

    def test_explicit_provenance_and_complete_eligible_oracle(self):
        report = self.report
        self.assertEqual(report["label_source"], LABEL_SOURCE)
        self.assertFalse(report["human_reviewed"])
        self.assertEqual(report["real_learner_count"], 0)
        self.assertEqual(report["synthetic_profiles"], 9)
        self.assertEqual(report["eligible_labeled_pairs"], 34)
        self.assertEqual(report["empty_eligible_profiles"], 1)
        self.assertEqual(report["production_snapshot_audit"]["catalog_size"], 94)
        self.assertFalse(report["production_snapshot_audit"]["live_production_eligibility_verified"])
        self.assertEqual(report["production_snapshot_audit"]["profiles_with_eligible_items"], 0)
        for method in report["methods"].values():
            self.assertEqual(method["eligibility_violations"], 0)
            self.assertEqual(method["reversed_input_mismatches"], 0)
            self.assertEqual(method["overall"]["served_profiles"], 8)
            self.assertEqual(method["overall"]["quality_evaluated_profiles"], 8)
            self.assertEqual(method["cold_start"]["quality_evaluated_profiles"], 4)
            self.assertEqual(method["returning"]["quality_evaluated_profiles"], 4)
            empty = next(row for row in method["scenarios"] if row["eligible_count"] == 0)
            self.assertEqual(empty["ranked"], [])
            self.assertIsNone(empty["quality"])

    def test_fixed_k_metric_hand_oracle(self):
        # Missing positions count against Precision@3; Recall/NDCG still
        # reflect the two relevant items returned in the ideal order.
        result = _quality(["a", "b"], {"a": 3, "b": 2, "c": 0}, 3)
        self.assertAlmostEqual(result["precision_at_3"], 2 / 3)
        self.assertEqual(result["recall_at_3"], 1)
        self.assertEqual(result["ndcg_at_3"], 1)
        self.assertLess(
            _quality(["b", "a"], {"a": 3, "b": 2, "c": 0}, 3)["ndcg_at_3"], 1)
        self.assertIsNone(_quality([], {}, 3))

    def test_missing_extra_or_invalid_labels_fail_closed(self):
        fixture = read_json(SCENARIOS)
        mutations = []
        missing = deepcopy(fixture)
        missing["cases"][0]["grades"].pop("fixture.a1.vocabulary")
        mutations.append(missing)
        extra = deepcopy(fixture)
        extra["cases"][0]["grades"]["fixture.c2.vocabulary"] = 3
        mutations.append(extra)
        invalid = deepcopy(fixture)
        invalid["cases"][0]["grades"]["fixture.a1.vocabulary"] = True
        mutations.append(invalid)
        disguised = deepcopy(fixture)
        disguised["label_source"] = "human_reviewed"
        mutations.append(disguised)
        real = deepcopy(fixture)
        real["cases"][0]["profile"]["synthetic"] = False
        mutations.append(real)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "scenario.json"
            for mutation in mutations:
                with self.subTest(mutation=mutation["label_source"]):
                    write_json(path, mutation)
                    with self.assertRaises(ValueError):
                        benchmark(CATALOG, path, REAL)

    def test_committed_report_reproduces_ranking_and_quality(self):
        expected = read_json(REPORT)
        actual = self.report
        for field in ("catalog_sha256", "scenario_sha256", "real_snapshot_sha256",
                      "engine_sha256", "weights_sha256", "metric_helper_sha256",
                      "harness_sha256"):
            self.assertEqual(actual[field], expected[field])
        for name, method in actual["methods"].items():
            reference = expected["methods"][name]
            for row, oracle in zip(method["scenarios"], reference["scenarios"]):
                self.assertEqual(row["profile_id"], oracle["profile_id"])
                self.assertEqual(row["ranked"], oracle["ranked"])
            for cohort in ("overall", "cold_start", "returning"):
                for metric, value in method[cohort]["quality"].items():
                    self.assertAlmostEqual(value,
                        reference[cohort]["quality"][metric], places=12)


if __name__ == "__main__":
    unittest.main()
