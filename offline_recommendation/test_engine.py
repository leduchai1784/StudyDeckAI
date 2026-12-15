"""Technical fixtures are synthetic; these tests do not establish relevance quality."""
from dataclasses import replace
from datetime import datetime, timedelta, timezone
import csv
import hashlib
import json
import math
from pathlib import Path
import tempfile
import unittest

from .data import load_catalog, load_profiles, read_json
from .engine import Candidate, Profile, Ranker, eligibility
from .evaluate import blinded_forms, evaluate, metrics, reviewed_labels

NOW = datetime(2026, 12, 15, 12, tzinfo=timezone.utc)


def item(identity="a", **kwargs):
    values = dict(content_id=identity, content_type="deck", title="Technical fixture",
                  level="A1", skills=("vocabulary",), topics=("travel",),
                  goals=("travel",), minutes=5, prerequisites=(),
                  review_status="approved", rights_verified=True, usable=True,
                  app_ready=True, expert_approved=True, access_allowed=True)
    values.update(kwargs)
    return Candidate(**values)


class RankingTests(unittest.TestCase):
    def setUp(self):
        self.ranker = Ranker()
        self.profile = Profile("fixture.learner", level="A1", goals=("travel",),
                               max_minutes=15)

    def rank(self, catalog, profile=None, **kwargs):
        return self.ranker.rank(catalog, profile or self.profile, now=NOW, **kwargs)

    def test_pending_cannot_be_activated(self):
        self.assertEqual(self.rank([item(review_status="pending_review")]), [])

    def test_unknown_metadata_fails_closed(self):
        for change in ({"level": None}, {"minutes": None}, {"prerequisites": None},
                       {"rights_verified": False}, {"usable": False},
                       {"app_ready": False}, {"expert_approved": False}, {"access_allowed": False}):
            with self.subTest(change=change):
                self.assertEqual(self.rank([item(**change)]), [])

    def test_draft_subtopic_not_independent(self):
        self.assertEqual(self.rank([item(content_type="subtopic")]), [])
        self.assertEqual(len(self.rank([item(content_type="subtopic", independent_unit=True)])), 1)

    def test_prerequisites_and_time_budget(self):
        self.assertEqual(self.rank([item(prerequisites=("intro",))]), [])
        self.assertEqual(len(self.rank([item(prerequisites=("intro",))],
                                      replace(self.profile, completed=("intro",)))), 1)
        self.assertEqual(self.rank([item(minutes=16)]), [])

    def test_completed_content_only_returns_when_due(self):
        completed = replace(self.profile, completed=("a",))
        self.assertEqual(self.rank([item()], completed), [])
        self.assertEqual(len(self.rank([item()], replace(completed, due_at={"a": NOW}))), 1)

    def test_unknown_level_cold_start_only_a1(self):
        profile = Profile("unknown")
        self.assertEqual([r["content_id"] for r in self.rank(
            [item("b", level="A2"), item("a")], profile)], ["a"])

    def test_level_gate(self):
        self.assertEqual(self.rank([item(level="B2")]), [])

    def test_synthetic_excluded_by_default(self):
        self.assertEqual(self.rank([item(synthetic=True)]), [])
        self.assertEqual(len(self.rank([item(synthetic=True)], allow_synthetic=True)), 1)

    def test_hand_computed_cosine(self):
        profile = Profile("oracle", level="A1", skills=("vocabulary",))
        result = self.rank([item(topics=(), goals=())], profile, method="content")[0]
        self.assertAlmostEqual(result["recommendation_score"], 1.0)
        result = self.rank([item(skills=("grammar",), topics=(), goals=())],
                           profile, method="content")[0]
        self.assertAlmostEqual(result["recommendation_score"], .5)

    def test_out_of_catalog_query_dimensions_retained(self):
        profile = Profile("oracle", level="A1", topics=("absent-topic",))
        result = self.rank([item(topics=(), goals=(), skills=())], profile, method="content")[0]
        self.assertAlmostEqual(result["recommendation_score"], 1 / math.sqrt(2))

    def test_weighted_scoring_hand_oracle(self):
        profile = replace(self.profile, skills=("vocabulary",), topics=("travel",),
                          weaknesses={"vocabulary": .8}, in_progress={"a": .4},
                          due_at={"a": NOW})
        result = self.rank([item()], profile)[0]
        self.assertAlmostEqual(result["recommendation_score"], .30 + .25*.8 + .20 + .15*.4 + .10*.5)

    def test_missing_feature_weights_renormalize(self):
        result = self.rank([item()])[0]
        breakdown = result["score_breakdown"]
        self.assertIsNone(breakdown["weakness"]["value"])
        self.assertAlmostEqual(breakdown["content_similarity"]["effective_weight"], .6)
        self.assertAlmostEqual(breakdown["goal_matching"]["effective_weight"], .4)
        self.assertAlmostEqual(sum(v["contribution"] for v in breakdown.values()), result["recommendation_score"])

    def test_zero_evidence_stable_fallback(self):
        result = self.rank([item("b"), item("a")], Profile("blank"), method="knowledge")
        self.assertEqual([r["content_id"] for r in result], ["a", "b"])
        self.assertIn("NO_SCORING_EVIDENCE", result[0]["reason_codes"])
        self.assertEqual(result[0]["recommendation_score"], 0)

    def test_observed_zero_is_not_missing(self):
        result = self.rank([item()], replace(self.profile, in_progress={}))[0]
        self.assertEqual(result["score_breakdown"]["learning_history"]["value"], 0)
        self.assertGreater(result["score_breakdown"]["learning_history"]["effective_weight"], 0)

    def test_due_review_boundary_and_saturation(self):
        for due, expected in ((NOW + timedelta(seconds=1), 0), (NOW, .5),
                              (NOW - timedelta(days=30), 1)):
            result = self.rank([item()], replace(self.profile, due_at={"a": due}))[0]
            self.assertEqual(result["score_breakdown"]["review_urgency"]["value"], expected)

    def test_explanations_never_claim_missing_history(self):
        result = self.rank([item()])[0]
        self.assertNotIn("LEARNING_HISTORY", result["reason_codes"])
        self.assertNotIn("REVIEW_URGENCY", result["reason_codes"])
        self.assertIn("COLD_START", result["reason_codes"])
        self.assertIn("algorithm_version", result)
        self.assertEqual(datetime.fromisoformat(result["generated_at"]), NOW)

    def test_duplicate_identity_and_curated_group(self):
        self.assertEqual(len(self.rank([item(), item()])), 1)
        self.assertEqual(len(self.rank([item("a", duplicate_group="g"),
                                       item("b", duplicate_group="g")])), 1)
        with self.assertRaises(ValueError):
            self.rank([item(), item(title="Conflicting metadata")])

    def test_deterministic_ties_top_k_and_input_order(self):
        catalog = [item(str(i)) for i in range(10)]
        for method in ("knowledge", "content", "hybrid"):
            result = self.rank(catalog, method=method)
            self.assertEqual(result, self.rank(list(reversed(catalog)), method=method))
            self.assertEqual(len(result), 5)
        self.assertEqual(self.rank(catalog, k=0), [])
        self.assertEqual(self.rank([]), [])

    def test_invalid_inputs(self):
        for value in (-1, 2, float("nan"), float("inf")):
            with self.assertRaises(ValueError):
                Profile("bad", weaknesses={"grammar": value})
        with self.assertRaises(ValueError):
            self.rank([item()], k=-1)
        with self.assertRaises(ValueError):
            self.rank([item()], method="llm")
        with self.assertRaises(ValueError):
            self.ranker.rank([item()], self.profile, now=datetime(2026, 12, 15))
        with self.assertRaises(ValueError):
            item(rights_verified="true")

    def test_versioned_config_validation(self):
        with self.assertRaises(ValueError):
            Ranker({"version": "bad", "weights": {"content_similarity": 1}})


class EvaluationTests(unittest.TestCase):
    def test_metric_hand_oracle(self):
        grades = {("deck", "a"): 3, ("deck", "b"): 2, ("deck", "c"): 0}
        result = metrics([("deck", "a"), ("deck", "b")], grades)
        self.assertEqual(result["precision_at_5"], .4)
        self.assertEqual(result["recall_at_5"], 1)
        self.assertEqual(result["ndcg_at_5"], 1)
        reverse = metrics([("deck", "b"), ("deck", "a")], grades)
        self.assertLess(reverse["ndcg_at_5"], 1)

    def test_no_relevant_is_undefined(self):
        result = metrics(["a"], {"a": 0})
        self.assertIsNone(result["recall_at_5"])
        self.assertIsNone(result["ndcg_at_5"])

    def test_blinded_forms_have_no_ranking_fields(self):
        with tempfile.TemporaryDirectory() as folder:
            blinded_forms([item()], [Profile("p")], folder)
            with (Path(folder) / "labeling.csv").open(encoding="utf-8-sig") as stream:
                row = next(csv.DictReader(stream))
            self.assertEqual(row["grade"], "")
            self.assertFalse(any("score" in field or "algorithm" in field for field in row))

    def test_incomplete_labels_rejected(self):
        with self.assertRaises(ValueError):
            evaluate([item()], [Profile("p")], NOW, labels={})

    def test_unreviewed_heuristic_provenance_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "manifest.json"
            path.write_text(json.dumps({"label_source": "heuristic"}))
            with self.assertRaises(ValueError):
                reviewed_labels("unused", path, "unused", "unused")

    def test_reviewed_label_loader_hash_and_complete_evaluation_contract(self):
        # Explicit technical provenance fixture, NOT actual reviewer judgments.
        with tempfile.TemporaryDirectory() as folder:
            folder = Path(folder)
            blinded_forms([item()], [Profile("p")], folder)
            labels_path = folder / "labeling.csv"
            with labels_path.open(encoding="utf-8-sig", newline="") as stream:
                rows = list(csv.DictReader(stream))
            rows[0].update(grade="2", reviewer="technical_test_fixture",
                           reviewed_at=NOW.isoformat(), rationale="parser path test only")
            with labels_path.open("w", encoding="utf-8-sig", newline="") as stream:
                writer = csv.DictWriter(stream, fieldnames=list(rows[0]))
                writer.writeheader()
                writer.writerows(rows)
            catalog_path, profiles_path = folder / "catalog.json", folder / "profiles.json"
            catalog_path.write_text("[]")
            profiles_path.write_text("[]")
            manifest = {"label_source": "human_reviewed", "reviewer_role": "TECHNICAL_TEST_ONLY"}
            for name, source in (("labels", labels_path), ("catalog", catalog_path), ("profiles", profiles_path)):
                manifest[f"{name}_sha256"] = hashlib.sha256(source.read_bytes()).hexdigest()
            manifest_path = folder / "manifest.json"
            manifest_path.write_text(json.dumps(manifest))
            labels = reviewed_labels(labels_path, manifest_path, catalog_path, profiles_path)
            report = evaluate([item()], [Profile("p")], NOW, repeats=1, labels=labels)
            self.assertTrue(all(r["quality_evaluated_profiles"] == 1 for r in report["methods"].values()))
            labels_path.write_text("tampered")
            with self.assertRaises(ValueError):
                reviewed_labels(labels_path, manifest_path, catalog_path, profiles_path)

    def test_technical_run_does_not_invent_quality_metrics(self):
        report = evaluate([item()], [Profile("p")], NOW, repeats=2)
        for result in report["methods"].values():
            self.assertEqual(result["eligibility_violations"], 0)
            self.assertEqual(result["determinism_mismatches"], 0)
            self.assertIsNone(result["quality"]["precision_at_5"])

    def test_empty_catalog_coverage_not_perfect(self):
        report = evaluate([], [Profile("p")], NOW, repeats=1)
        self.assertIsNone(report["methods"]["hybrid"]["catalog_coverage"])

    def test_real_catalog_pending_never_eligible(self):
        folder = Path(__file__).with_name("fixtures")
        catalog = load_catalog(folder / "catalog.real.json")
        profiles = load_profiles(folder / "profiles.synthetic.json")
        self.assertEqual(len(profiles), 24)
        inventory = read_json(folder / "inventory.json")
        expanded_ids = {r["content_id"] for r in inventory["items"] if "expanded" in r["namespace"]}
        self.assertEqual(len(expanded_ids), 23)
        for profile in profiles:
            self.assertEqual(Ranker().rank(catalog, profile, now=NOW), [])
        self.assertTrue(all(c.review_status == "pending_review" for c in catalog if c.content_id in expanded_ids))


if __name__ == "__main__":
    unittest.main()
