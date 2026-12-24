import copy
import json
import tempfile
import unittest
from pathlib import Path

from evaluate import evaluate, digest, read_json, MANIFEST_VERSION, RUN_VERSION, WRITING, SPEAKING


def inputs(task="writing_task2", actual=False):
    if task == "writing_task2":
        ref = dict.fromkeys(WRITING, 5)
        result = dict(zip(WRITING, [5, 5.5, 6, 7]))
        version = "studydeck-writing-task2-v1"
    else:
        ref = dict(zip(SPEAKING, ["aligned", "clear", "joined", "rise"]))
        result = dict(zip(SPEAKING, ["aligned", "unclear_ending", "joined", "fall"]))
        version = "shadowing-read-aloud-v1"
    manifest = dict(schema=MANIFEST_VERSION, task=task,
                    data_class="approved_synthetic" if actual else "technical_fixture",
                    reference_kind="independent_human_adjudicated" if actual else "synthetic_technical",
                    corpus_sha256="0" * 64, rubric_version=version,
                    cases=[dict(case_id="case-001", expected="assess", reference=ref),
                           dict(case_id="case-002", expected="assess", reference=ref),
                           dict(case_id="case-003", expected="abstain", reference=None),
                           dict(case_id="case-004", expected="abstain", reference=None)])
    run = dict(schema=RUN_VERSION, manifest_sha256=digest(manifest),
               execution="authorized_provider" if actual else "mock",
               model_alias="example-model" if actual else "fixture", model_build_verified=False,
               outcomes=[
                   dict(case_id="case-001", status="assessed", criteria=result, evidence_valid=True,
                        provider_called=actual, latency_ms=100 if actual else None),
                   dict(case_id="case-002", status="invalid", criteria=None, evidence_valid=False,
                        provider_called=actual, latency_ms=300 if actual else None),
                   dict(case_id="case-003", status="unassessed", criteria=None, evidence_valid=False,
                        provider_called=False, latency_ms=None),
                   dict(case_id="case-004", status="failure", criteria=None, evidence_valid=False,
                        provider_called=False, latency_ms=None),
               ])
    return manifest, run


class EvaluatorTests(unittest.TestCase):
    def test_writing_math_and_coverage(self):
        result = evaluate(*inputs())
        self.assertEqual(result["interpretation"], "fixture_arithmetic_only")
        self.assertEqual(result["coverage"], .5)
        self.assertEqual(result["criterion_metrics"]["coherence"],
                         dict(n=1, mae=.5, within_half_step=1, within_one_step=1))
        self.assertEqual(result["criterion_metrics"]["lexical"],
                         dict(n=1, mae=1, within_half_step=0, within_one_step=1))
        self.assertEqual(result["criterion_metrics"]["grammar"]["mae"], 2)
        self.assertEqual(result["assessable_status_counts"]["invalid"], 1)
        self.assertEqual(result["correct_no_call_abstention_rate"], .5)
        self.assertEqual(result["provider_calls"], 0)
        self.assertIsNone(result["latency_ms"]["p50"])

    def test_speaking_uses_categories_not_bands(self):
        result = evaluate(*inputs("shadowing_read_aloud"))
        self.assertEqual(result["criterion_metrics"]["fidelity"], dict(n=1, categorical_agreement=1))
        self.assertEqual(result["criterion_metrics"]["clarity"], dict(n=1, categorical_agreement=0))
        self.assertEqual(result["criterion_metrics"]["stress"]["categorical_agreement"], 0)
        self.assertNotIn("mae", result["criterion_metrics"]["stress"])

    def test_no_score_not_zero(self):
        m, r = inputs()
        r["outcomes"][0].update(status="missing", criteria=None, evidence_valid=False)
        result = evaluate(m, r)
        self.assertEqual(result["coverage"], 0)
        self.assertEqual(result["assessable_status_counts"]["missing"], 1)
        self.assertEqual(result["criterion_metrics"]["grammar"]["n"], 0)
        self.assertIsNone(result["criterion_metrics"]["grammar"]["mae"])

    def test_negative_call_and_false_assessment_visible(self):
        m, r = inputs(actual=True)
        example = copy.deepcopy(r["outcomes"][0])
        example["case_id"] = "case-003"
        r["outcomes"][2] = example
        result = evaluate(m, r)
        self.assertEqual(result["negative_provider_calls"], 1)
        self.assertEqual(result["negative_assessed"], 1)
        self.assertEqual(result["correct_no_call_abstention_count"], 0)
        self.assertEqual(result["criterion_metrics"]["grammar"]["n"], 1)
        self.assertEqual(result["provider_calls"], 3)
        self.assertEqual(result["latency_ms"], dict(sample_count=3, p50=100, p95=300))

    def test_latency_only_attested_actual(self):
        m, r = inputs(actual=True)
        result = evaluate(m, r)
        self.assertEqual(result["latency_ms"], dict(sample_count=2, p50=100, p95=300))
        self.assertEqual(result["interpretation"], "caller_attested_authorized_evaluation_not_independent_validation")
        m, r = inputs()
        r["outcomes"][0]["latency_ms"] = 10
        with self.assertRaises(ValueError):
            evaluate(m, r)

    def test_duplicate_missing_unexpected_outcomes(self):
        for replacement in ("case-002", "case-099", None):
            with self.subTest(replacement=replacement):
                m, r = inputs()
                if replacement is None:
                    r["outcomes"].pop()
                else:
                    r["outcomes"][0]["case_id"] = replacement
                with self.assertRaises(ValueError):
                    evaluate(m, r)

    def test_manifest_binding_and_immutable_labels(self):
        m, r = inputs()
        m["cases"][0]["reference"]["grammar"] = 6
        with self.assertRaises(ValueError):
            evaluate(m, r)
        m, r = inputs()
        m["rubric_version"] = "other"
        r["manifest_sha256"] = digest(m)
        with self.assertRaises(ValueError):
            evaluate(m, r)

    def test_reject_raw_fields_and_evidence_absence(self):
        for update in [dict(essay="raw essay"), dict(transcript="raw transcript"),
                       dict(audio="raw audio"), dict(account_id="user"), dict(evidence_valid=False)]:
            with self.subTest(update=update):
                m, r = inputs()
                r["outcomes"][0].update(update)
                with self.assertRaises(ValueError):
                    evaluate(m, r)

    def test_scores_and_modalities_closed(self):
        for bad in [True, 0, 9.5, 5.25, "5", None, float("inf")]:
            m, r = inputs()
            r["outcomes"][0]["criteria"]["grammar"] = bad
            with self.assertRaises(ValueError):
                evaluate(m, r)
        m, r = inputs("shadowing_read_aloud")
        r["outcomes"][0]["criteria"]["stress"] = 7
        with self.assertRaises(ValueError):
            evaluate(m, r)

    def test_actual_requires_provider_and_human_reference_attestation(self):
        m, r = inputs(actual=True)
        r["outcomes"][0].update(provider_called=False, latency_ms=None)
        with self.assertRaises(ValueError):
            evaluate(m, r)
        m, r = inputs(actual=True)
        m["reference_kind"] = "synthetic_technical"
        r["manifest_sha256"] = digest(m)
        with self.assertRaises(ValueError):
            evaluate(m, r)

    def test_duplicate_json_key_and_nonfinite_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "bad.json"
            for invalid in ('{"score":1,"score":2}', '{"value":NaN}'):
                path.write_text(invalid)
                with self.assertRaises(ValueError):
                    read_json(path)

    def test_report_no_case_ids_raw_or_numeric_band(self):
        result = json.dumps(evaluate(*inputs("shadowing_read_aloud")))
        for text in ("case-001", "transcript", "essay", "band"):
            self.assertNotIn(text, result)


if __name__ == "__main__":
    unittest.main()
