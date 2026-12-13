# Recommendation readiness

Contract structurally usable for offline cases; engine and real interaction corpus absent. [lib/services/recommendation_service.dart:1](../../lib/services/recommendation_service.dart#L1): empty service. [supabase/migrations/20261212044447_studydeck_initial_schema.sql:178](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L178): owner, optional vocabulary_id, type, retention/text/dismissal; no lesson/rank/algorithm version. [lib/services/learning_service.dart:46](../../lib/services/learning_service.dart#L46): generic event writer; no caller outside definition located. Tables/models do not establish collected training data.

| Features | Actual availability / gap |
|---|---|
| Content IDs/hierarchy/skills/topic/tags/difficulty/minutes/prerequisites/threshold | Present in outlines/features; adapters and DB links missing |
| CEFR / IELTS target | Nullable independent fields; Foundation is not CEFR or an official IELTS band |
| Content readiness | Feature contract has readiness; baseline outlines DRAFT/BLUEPRINT_ONLY; no approved complete corpus |
| User identity | SDK UUID/session and scoped local stores exist; never accept profile.user_id as identity authority |
| Level/goals/time/preferences | Survey and typed onboarding exist; separate login repair reports onboarding/profile applied; self_assessed_level is not verified proficiency; broad runtime acceptance remains incomplete |
| Completions/history/due reviews | Local per-user stores exist; no canonical server feature aggregation/freshness contract |
| Skill/knowledge mastery, weak skills | No implemented evidence-based aggregation; optional profile weakness is self-report |
| Interaction events | DB enum flashcard_review/quiz_attempt/lesson_view etc; dataset VIEW/START/COMPLETE/SCORE/REVIEW/SKIP are different |

Missing required event semantics: question answered/correct/incorrect and recommendation shown/accepted. SKIP alone does not identify a recommendation or exposure. Add optional question_id, attempt_id, recommendation_id/request_id and event source/algorithm version with documented schema-compatible evolution; add explicit event types with version bump, negative tests and ingestion allowlist. Server derives correctness after scoring and user_id from session, deduplicates event_id scoped to owner and validates timestamps/content versions. No fake server history from local summaries.

Later sequence: cold start by stated goal, level uncertainty and time; documented rule baseline; content-based ranking with real tags/skills; evidence-based mastery/due review; hybrid only after enough real interactions. No collaborative filtering/training here. Synthetic profiles are evaluation fixtures, excluded from production counts/features/models.

Proposed API `POST /v1/recommendations`: public input request_id, curriculum_version, limit, available_minutes override with validation; owner/profile/history loaded by backend. Output ordered real lesson_id, rank, score with documented scale, reason codes, estimated_minutes, algorithm_version, as_of and feature/version provenance; empty result + eligibility reasons if no ready lessons. No fabricated recommendations. Filter rights/readiness/ownership/prerequisites before ranking; enforce time/diversity and revalidate before plan execution. Use [schemas/recommendation/recommendation_request.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/recommendation/recommendation_request.schema.json#L1) and result schema as internal contract; strip client-provided profile authority.

Database needs versioned eligible catalog features, real events, trusted assessment/attempt evidence, owner mastery, recommendation exposure/decision rows and dismissal rules. Evaluation requires independent relevance judgements and constraint violations; schema tests are not recommendation-quality evidence. Implementation remains in main-roadmap Recommendation phase, not this review.
