"""Proposed learning-event v1 contract and in-memory idempotency simulator.

NOT a production pipeline, queue, service or database writer. Session owner is
an out-of-band trusted argument. Never translate these events into DB enum names
silently: the deployed/source learning_logs schema differs from this contract.
"""
from datetime import datetime
import json
import math
from uuid import UUID

from .engine import aware

EVENTS = frozenset(("recommendation_impression", "recommendation_clicked", "lesson_started",
                   "lesson_completed", "exercise_answered", "flashcard_reviewed",
                   "learning_session_completed", "recommendation_feedback"))
RECOMMENDATION_EVENTS = frozenset(e for e in EVENTS if e.startswith("recommendation_"))
FIELDS = frozenset(("schema_version", "event_id", "content_id", "event_type", "timestamp",
                    "duration_seconds", "result", "result_source", "recommendation_id",
                    "algorithm_version", "session_id", "position", "feedback"))


def uuid_string(value):
    if not isinstance(value, str):
        raise ValueError("UUID string required")
    try:
        return str(UUID(value))
    except (ValueError, AttributeError) as error:
        raise ValueError("Invalid UUID") from error


def validate_event(payload, session_owner, *, trusted_result=False):
    """Validate a proposed wire event; user_id must never be supplied by client."""
    owner = uuid_string(session_owner)
    if set(payload) - FIELDS:
        raise ValueError("Unexpected event field (including client user_id)")
    if payload.get("schema_version") != "learning-event.v1" or payload.get("event_type") not in EVENTS:
        raise ValueError("Unsupported event contract/type")
    result = dict(payload)
    result["user_id"] = owner
    for field in ("event_id", "session_id"):
        result[field] = uuid_string(payload.get(field))
    result["timestamp"] = aware(datetime.fromisoformat(payload["timestamp"])).isoformat()
    event_type = result["event_type"]
    content_id = payload.get("content_id")
    if event_type != "learning_session_completed" and (not isinstance(content_id, str) or not content_id):
        raise ValueError("Content identity required; retain original ID")
    rec = payload.get("recommendation_id")
    if event_type in RECOMMENDATION_EVENTS and rec is None:
        raise ValueError("Recommendation event must reference exposure/request identity")
    if rec is not None:
        result["recommendation_id"] = uuid_string(rec)
        if not isinstance(payload.get("algorithm_version"), str) or not payload["algorithm_version"]:
            raise ValueError("Linked recommendation requires algorithm version")
    if event_type == "recommendation_impression":
        if type(payload.get("position")) is not int or payload["position"] < 1:
            raise ValueError("Visible impression requires 1-based position")
    if event_type == "recommendation_feedback" and payload.get("feedback") not in ("helpful", "not_helpful", "dismissed"):
        raise ValueError("Explicit feedback value required")
    duration = payload.get("duration_seconds")
    if duration is not None and (type(duration) not in (int, float) or not math.isfinite(duration) or duration < 0):
        raise ValueError("Invalid measured duration")
    if payload.get("result") is not None and (
            not trusted_result or payload.get("result_source") != "server_assessment"):
        raise ValueError("Assessment result must come from trusted scorer")
    if event_type == "exercise_answered" and payload.get("result") is None:
        raise ValueError("Exercise result event waits for trusted server assessment")
    # Validate JSON serializability and disallow NaN inside trusted result too.
    json.dumps(result, sort_keys=True, allow_nan=False)
    return result


class EventLedger:
    """Technical simulator only; production needs a transactional unique constraint.

    Equal retry is a no-op; changed retry is a conflict. Different owners have
    isolated keys. Identity/consent/lease and content authorization remain server
    dependencies; validating this contract alone does not establish authorization.
    """
    def __init__(self):
        self._events = {}

    def accept(self, payload, session_owner, *, trusted_result=False):
        event = validate_event(payload, session_owner, trusted_result=trusted_result)
        key = (event["user_id"], event["event_id"])
        canonical = json.dumps(event, sort_keys=True, allow_nan=False)
        previous = self._events.get(key)
        if previous is not None:
            if previous != canonical:
                raise ValueError("Idempotency conflict")
            return "duplicate"
        self._events[key] = canonical
        return "accepted"
