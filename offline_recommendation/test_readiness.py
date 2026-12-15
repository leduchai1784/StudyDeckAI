"""No behavioral fixtures here represent real users or production events."""
from copy import deepcopy
from pathlib import Path
import tempfile
import unittest

from .data import read_json, onboarding_profile
from .events import EVENTS, EventLedger, validate_event
from .metadata import apply_cleaning, audit, logical_word_groups, normalize


class MetadataTests(unittest.TestCase):
    def test_onboarding_cold_start_without_invented_cefr_or_weakness(self):
        profile, provenance = onboarding_profile("fixture.onboarding", {
            "responses": {"goal": "Du lịch & Định cư nước ngoài",
                          "level": "Tự tin nói nhiều chủ đề", "time": "15 phút/ngày",
                          "practice_priority": "grammar"}, "study_minutes": 15})
        self.assertEqual(profile.goals, ("travel",))
        self.assertEqual(profile.skills, ("grammar",))
        self.assertIsNone(profile.level)
        self.assertFalse(profile.weaknesses)
        self.assertTrue(profile.cold_start)
        self.assertFalse(provenance["cefr_inferred"])

    def test_onboarding_conflict_and_legacy_time_require_review(self):
        with self.assertRaises(ValueError):
            onboarding_profile("fixture", {"responses": {"time": "15 phút/ngày"}, "study_minutes": 30})
        with self.assertRaises(ValueError):
            onboarding_profile("fixture", {"responses": {"time": "60 phút/ngày"}})

    def test_original_estimated_verified_and_missing_stay_distinct(self):
        fields = normalize({"level": "IELTS", "source_cefr_estimate": "B1"}, "vocabulary", "fixture")
        # An explicit non-CEFR label cannot silently become a validated level.
        self.assertIsNone(fields["cefr"]["value"])
        self.assertEqual(fields["cefr"]["estimate"]["status"], "estimated")
        fields = normalize({"source_cefr_estimate": "B1"}, "vocabulary", "fixture")
        self.assertEqual(fields["cefr"]["status"], "estimated")
        self.assertEqual(fields["prerequisites"]["status"], "missing")
        self.assertIsNone(fields["estimated_minutes"]["value"])

    def test_cleaning_handoff_is_hash_bound_and_never_approves(self):
        row = {"record_key": "fixture", "source_sha256": "source-hash",
               "features": normalize({}, "grammar", "fixture")}
        update = {"format": "rec-cleaning-handoff.v1", "items": [
            {"record_key": "fixture", "source_sha256": "source-hash", "features": {
                "cefr": {"value": "A2", "status": "verified", "evidence": "technical-test-only"}}}]}
        result = apply_cleaning([deepcopy(row)], update)
        self.assertEqual(result[0]["features"]["cefr"]["status"], "verified")
        update["items"][0]["source_sha256"] = "changed"
        with self.assertRaises(ValueError):
            apply_cleaning([deepcopy(row)], update)
        update["items"][0]["source_sha256"] = "source-hash"
        update["items"][0]["features"] = {"expert_approved": {"value": True, "status": "verified", "evidence": "no"}}
        with self.assertRaises(ValueError):
            apply_cleaning([deepcopy(row)], update)

    def test_logical_groups_preserve_identity_and_order_without_fake_duration(self):
        for count in (20, 25, 30, 40, 61, 101):
            identities = list(range(count))
            groups = logical_word_groups(identities)
            self.assertEqual([value for group in groups for value in group], identities)
            self.assertTrue(all(20 <= len(group) <= 30 for group in groups))
        self.assertEqual(logical_word_groups(list(range(31))), [])
        self.assertEqual(logical_word_groups(list(range(19))), [])
        with self.assertRaises(ValueError):
            logical_word_groups([1, 1])

    def test_real_audit_does_not_modify_sources(self):
        root = Path(__file__).resolve().parents[1]
        source = root / "assets/data/grammar_lessons.json"
        before = source.read_bytes()
        with tempfile.TemporaryDirectory() as directory:
            summary = audit(root, directory)
            self.assertEqual(summary["grammar_lessons"], 31)
            self.assertEqual(summary["grammar_subtopics"], 168)
            self.assertFalse(summary["duration_empirically_verified"])
            units = read_json(Path(directory) / "logical_units.proposed.json")
            self.assertTrue(all(unit["estimated_minutes"] is None for unit in units))
        self.assertEqual(before, source.read_bytes())


class EventContractTests(unittest.TestCase):
    owner = "00000000-0000-4000-a000-000000000001"
    other = "00000000-0000-4000-a000-000000000002"

    def event(self, event_type="lesson_started"):
        payload = {"schema_version": "learning-event.v1", "event_type": event_type,
                   "event_id": "00000000-0000-4000-a000-000000000003",
                   "session_id": "00000000-0000-4000-a000-000000000004",
                   "content_id": "fixture.lesson", "timestamp": "2026-12-15T12:00:00+00:00"}
        if event_type.startswith("recommendation_"):
            payload.update(recommendation_id="00000000-0000-4000-a000-000000000005",
                           algorithm_version="fixture.v1", position=1, feedback="helpful")
        if event_type == "exercise_answered":
            payload.update(result={"is_correct": True}, result_source="server_assessment")
        return payload

    def test_all_eight_event_types_contract_only(self):
        self.assertEqual(len(EVENTS), 8)
        for event_type in EVENTS:
            event = validate_event(self.event(event_type), self.owner, trusted_result=True)
            self.assertEqual(event["user_id"], self.owner)

    def test_session_owner_cannot_be_overridden(self):
        payload = self.event()
        payload["user_id"] = self.other
        with self.assertRaises(ValueError):
            validate_event(payload, self.owner)

    def test_idempotency_conflicts_and_account_isolation(self):
        ledger, payload = EventLedger(), self.event()
        self.assertEqual(ledger.accept(payload, self.owner), "accepted")
        self.assertEqual(ledger.accept(payload, self.owner), "duplicate")
        self.assertEqual(ledger.accept(payload, self.other), "accepted")
        payload["content_id"] = "different"
        with self.assertRaises(ValueError):
            ledger.accept(payload, self.owner)

    def test_client_cannot_forge_assessment_result(self):
        with self.assertRaises(ValueError):
            validate_event(self.event("exercise_answered"), self.owner)

    def test_recommendation_linkage_and_measured_duration(self):
        payload = self.event("recommendation_impression")
        del payload["algorithm_version"]
        with self.assertRaises(ValueError):
            validate_event(payload, self.owner)
        payload = self.event()
        payload["duration_seconds"] = -1
        with self.assertRaises(ValueError):
            validate_event(payload, self.owner)
        payload["duration_seconds"] = None
        self.assertIsNone(validate_event(payload, self.owner)["duration_seconds"])


if __name__ == "__main__":
    unittest.main()
