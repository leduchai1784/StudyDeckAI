"""Portable deterministic ranking contracts. Inputs must be trusted offline exports.

Approval is an explicit input, never inferred from publication or answered questions.
Feature dictionaries and arithmetic can be ported to TypeScript without training.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime, timezone
import json
import math
from pathlib import Path
from typing import Mapping

from sklearn.feature_extraction import DictVectorizer
from sklearn.metrics.pairwise import cosine_similarity

LEVELS = ("A1", "A2", "B1", "B2", "C1", "C2")
FEATURES = ("content_similarity", "weakness", "goal_matching",
            "learning_history", "review_urgency")


def unit(value: float) -> float:
    if isinstance(value, bool) or not math.isfinite(value) or not 0 <= value <= 1:
        raise ValueError("Feature must be a finite number in [0, 1]")
    return float(value)


def aware(value: datetime) -> datetime:
    if value.tzinfo is None or value.utcoffset() is None:
        raise ValueError("Timezone-aware timestamp required")
    return value.astimezone(timezone.utc)


@dataclass(frozen=True)
class Candidate:
    content_id: str
    content_type: str
    title: str
    level: str | None = None
    skills: tuple[str, ...] = ()
    topics: tuple[str, ...] = ()
    goals: tuple[str, ...] = ()
    minutes: float | None = None
    prerequisites: tuple[str, ...] | None = None
    review_status: str = "unknown"
    rights_verified: bool = False
    usable: bool = False
    app_ready: bool = False
    expert_approved: bool = False
    access_allowed: bool = False
    independent_unit: bool = False
    # Only a curator-confirmed equivalence group may suppress different IDs.
    duplicate_group: str | None = None
    synthetic: bool = False

    def __post_init__(self):
        if not self.content_id or not self.title or self.level not in (*LEVELS, None):
            raise ValueError("Invalid candidate identity/level")
        if self.minutes is not None and (
                isinstance(self.minutes, bool) or not math.isfinite(self.minutes)
                or self.minutes <= 0):
            raise ValueError("Invalid duration")
        for flag in (self.rights_verified, self.usable, self.app_ready,
                     self.expert_approved, self.access_allowed, self.independent_unit, self.synthetic):
            if type(flag) is not bool:
                raise ValueError("Candidate flags must be booleans")


@dataclass(frozen=True)
class Profile:
    profile_id: str
    level: str | None = None
    skills: tuple[str, ...] = ()
    topics: tuple[str, ...] = ()
    goals: tuple[str, ...] = ()
    max_minutes: float | None = None
    weaknesses: Mapping[str, float] = field(default_factory=dict)
    completed: tuple[str, ...] = ()
    # None = unknown; {} = observed history with no in-progress/due items.
    in_progress: Mapping[str, float] | None = None
    due_at: Mapping[str, datetime] | None = None
    synthetic: bool = False

    def __post_init__(self):
        if not self.profile_id or self.level not in (*LEVELS, None):
            raise ValueError("Invalid profile identity/level")
        if self.max_minutes is not None and (
                isinstance(self.max_minutes, bool) or not math.isfinite(self.max_minutes)
                or self.max_minutes <= 0):
            raise ValueError("Invalid time budget")
        for value in self.weaknesses.values():
            unit(value)
        for value in (self.in_progress or {}).values():
            unit(value)
        for value in (self.due_at or {}).values():
            aware(value)

    @property
    def cold_start(self) -> bool:
        return not self.completed and not self.in_progress and not self.due_at


def eligibility(candidate: Candidate, profile: Profile, now: datetime,
                allow_synthetic: bool = False) -> list[str]:
    """Fail closed. Unknown level/time/prerequisites cannot be treated as a match."""
    now = aware(now)
    reasons = []
    if candidate.synthetic and not allow_synthetic:
        reasons.append("synthetic_excluded")
    if candidate.review_status != "approved":
        reasons.append("not_approved")
    if not candidate.rights_verified:
        reasons.append("rights_unverified")
    if not candidate.usable:
        reasons.append("not_usable")
    if not candidate.app_ready:
        reasons.append("app_not_ready")
    if not candidate.expert_approved:
        reasons.append("expert_not_approved")
    if not candidate.access_allowed:
        reasons.append("access_not_authorized")
    if candidate.content_type not in ("deck", "lesson", "subtopic"):
        reasons.append("unsupported_type")
    if candidate.content_type == "subtopic" and not candidate.independent_unit:
        reasons.append("subtopic_not_independent")
    # Anonymous/level-unknown cold start is restricted to explicitly A1 content.
    target = profile.level or "A1"
    if candidate.level is None:
        reasons.append("level_unknown")
    elif abs(LEVELS.index(candidate.level) - LEVELS.index(target)) > 1:
        reasons.append("level_out_of_range")
    elif profile.level is None and candidate.level != "A1":
        reasons.append("cold_start_requires_a1")
    if candidate.minutes is None:
        reasons.append("duration_unknown")
    elif profile.max_minutes is not None and candidate.minutes > profile.max_minutes:
        reasons.append("over_time_budget")
    if candidate.prerequisites is None:
        reasons.append("prerequisites_unknown")
    elif not set(candidate.prerequisites) <= set(profile.completed):
        reasons.append("prerequisite_missing")
    due = (profile.due_at or {}).get(candidate.content_id)
    if candidate.content_id in profile.completed and not (due and aware(due) <= now):
        reasons.append("completed_without_due_review")
    return reasons


def tokens(level=None, skills=(), topics=(), goals=()):
    """One-hot CEFR category and multi-hot skills/topics/goals; no ordinal band mapping."""
    result = {}
    if level:
        result[f"level={level}"] = 1.0
    for namespace, values in (("skill", skills), ("topic", topics), ("goal", goals)):
        for value in values:
            result[f"{namespace}={value}"] = 1.0
    return result


class Ranker:
    def __init__(self, config: Mapping | None = None):
        if config is None:
            config = json.loads(Path(__file__).with_name("weights.v1.json").read_text())
        self.version = config["version"]
        self.weights = dict(config["weights"])
        if not isinstance(self.version, str) or not self.version:
            raise ValueError("Version required")
        if set(self.weights) != set(FEATURES):
            raise ValueError("Exact feature weight keys required")
        for value in self.weights.values():
            unit(value)
        if not math.isclose(sum(self.weights.values()), 1):
            raise ValueError("Weights must sum to one")

    def candidates(self, catalog, profile, now, allow_synthetic=False):
        # Conflicting records sharing one identity are an invalid catalog.
        unique = {}
        for candidate in catalog:
            key = (candidate.content_type, candidate.content_id)
            if key in unique and unique[key] != candidate:
                raise ValueError(f"Conflicting duplicate identity: {key}")
            unique[key] = candidate
        return sorted((c for c in unique.values()
                       if not eligibility(c, profile, now, allow_synthetic)),
                      key=lambda c: (c.content_type, c.content_id))

    def rank(self, catalog, profile: Profile, method="hybrid", k=5,
             now: datetime | None = None, allow_synthetic=False):
        if method not in ("knowledge", "content", "hybrid"):
            raise ValueError("Unknown ranking method")
        if type(k) is not int or k < 0:
            raise ValueError("k must be a nonnegative integer")
        now = aware(now or datetime.now(timezone.utc))
        candidates = self.candidates(catalog, profile, now, allow_synthetic)
        if not candidates or k == 0:
            return []
        query = tokens(profile.level, profile.skills, profile.topics, profile.goals)
        # Fit on query + eligible items, retaining out-of-catalog query dimensions.
        # No labels, behavior, fit-to-relevance or learned weights are involved.
        vectors = DictVectorizer(sparse=True).fit_transform(
            [query] + [tokens(c.level, c.skills, c.topics, c.goals) for c in candidates])
        similarities = cosine_similarity(vectors[1:], vectors[0]).ravel()
        results = []
        for candidate, similarity in zip(candidates, similarities):
            weakness = [profile.weaknesses[s] for s in candidate.skills
                        if s in profile.weaknesses]
            due = (profile.due_at or {}).get(candidate.content_id)
            urgency = None if profile.due_at is None else 0.0
            if due is not None:
                overdue = (now - aware(due)).total_seconds() / 86400
                urgency = 0.0 if overdue < 0 else min(1.0, 0.5 + overdue / 14)
            values = {
                "content_similarity": float(similarity) if query else None,
                "weakness": max(weakness) if weakness else None,
                "goal_matching": (len(set(profile.goals) & set(candidate.goals)) /
                                  len(set(profile.goals))) if profile.goals and candidate.goals else None,
                "learning_history": (profile.in_progress.get(candidate.content_id, 0.0)
                                     if profile.in_progress is not None else None),
                "review_urgency": urgency,
            }
            allowed = ({"content_similarity"} if method == "content" else
                       set(FEATURES) - {"content_similarity"} if method == "knowledge"
                       else set(FEATURES))
            denominator = sum(self.weights[f] for f in allowed if values[f] is not None)
            breakdown = {}
            for feature, value in values.items():
                if value is not None:
                    # Numerical cosine roundoff may slightly exceed one.
                    value = unit(min(1.0, max(0.0, value)))
                weight = (self.weights[feature] / denominator
                          if denominator and feature in allowed and value is not None else 0.0)
                breakdown[feature] = {"value": value, "effective_weight": weight,
                                      "contribution": weight * (value or 0.0)}
            reasons = [f.upper() for f, part in breakdown.items()
                       if part["contribution"] > 0]
            if profile.cold_start:
                reasons.append("COLD_START")
            if denominator == 0:
                reasons.append("NO_SCORING_EVIDENCE")
            messages = {
                "CONTENT_SIMILARITY": "Encoded metadata overlaps your stated profile.",
                "WEAKNESS": "Targets a supplied weak skill (self-report or measured input).",
                "GOAL_MATCHING": "Matches a supplied learning goal.",
                "LEARNING_HISTORY": "Continues a supplied in-progress learning unit.",
                "REVIEW_URGENCY": "A supplied SRS review timestamp is due.",
                "COLD_START": "No mapped learning history; uses available profile metadata.",
                "NO_SCORING_EVIDENCE": "No scoring evidence; stable identity order is the fallback.",
            }
            results.append({
                "content_id": candidate.content_id, "content_type": candidate.content_type,
                "recommendation_score": sum(p["contribution"] for p in breakdown.values()),
                "score_breakdown": breakdown, "reason_codes": reasons,
                "explanation": " ".join(messages[r] for r in reasons),
                "algorithm_version": f"{self.version}/{method}",
                "generated_at": now.isoformat(), "estimated_minutes": candidate.minutes,
            })
        results.sort(key=lambda r: (-r["recommendation_score"], r["content_type"], r["content_id"]))
        groups = {(c.content_type, c.content_id): c.duplicate_group for c in candidates}
        seen, top = set(), []
        for result in results:
            group = groups[(result["content_type"], result["content_id"])]
            if group is not None and group in seen:
                continue
            if group is not None:
                seen.add(group)
            top.append(result)
            if len(top) == k:
                break
        return top
