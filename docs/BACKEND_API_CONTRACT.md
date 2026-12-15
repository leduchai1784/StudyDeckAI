# Backend/client handoff — 2026-12-15

Codex 1 owns SQL/Edge/backend. Codex 2 owns Flutter/services/Learning Engine/storage.
This document separates **available APIs** from **local DTO preparation**. Do not wire a proposed API into production or create progress from fixtures.

## Available Auth and catalog APIs

Call RPCs with the current Supabase SDK session and public client key. The server derives ownership from `auth.uid()`. `p_expected_user_id` is a stale-account guard checked against that identity; it never selects an arbitrary owner.

| RPC | Request | Response/status |
|---|---|---|
| `sync_learner_profile` | `{}` | void; Cloud present. Syncs presentation from Auth identity, never role from editable metadata |
| `accept_learner_consent` | `p_expected_user_id`, `p_terms_version:1`, `p_privacy_version:1`, `p_age_declaration:"over16_or_guardian_consent"` | void; Cloud present |
| `complete_learner_onboarding_priority` | `p_expected_user_id`, `p_draft_id`, `p_responses`, `p_study_minutes`, optional `p_replace:false`, `p_expected_draft_id:null` | void; Cloud present. Read back own `learner_onboarding` before clearing guest draft/navigation |
| `get_catalog_lessons` | `p_course_id` UUID, `p_offset:0`, `p_limit:10` (1–50) | JSON array of `{id,order_index,content}`; content is sanitized serialized lesson JSON. Current Cloud implementation serves the bounded grammar release; this is not a universal paged summary API |

Current four-question responses contain `goal`, `level`, `time`, `practice_priority`.
`time` is exactly `"5 phút/ngày"`, `"10 phút/ngày"`, `"15 phút/ngày"` or `"30 phút/ngày"`, matching integer `p_study_minutes`.
Priority codes: `vocabulary`, `grammar`, `listening`, `speaking`, `reading`, `writing`, `no_preference`.
Survey labels are self-assessment, not a verified CEFR/IELTS result. Preserve old referral/six-question records when reading existing accounts.

Keep draft ID stable on retry. A different payload with the same draft ID is an error. Replacing a completed/legacy profile requires explicit user intent and the previously read draft ID; never silently set `p_replace:true`.

The local `20261215161426_backend_auth_guard.sql` proposal additionally blocks anonymous Auth on legacy completion/consent/profile RPCs and makes old/new completion entry points project priority consistently. **Not applied to Cloud.** Prefer the priority RPC already used by the app.

| SQLSTATE | Client behavior |
|---|---|
| `42501` | Auth/owner/consent denial; inspect current session/consent, do not retry under another account |
| `22023` | Invalid draft/page or same draft ID with changed answers; retain draft, offer repair |
| `23505` | Existing-profile or stale-replacement conflict; refresh own profile and ask before replacement |
| `55000` | Assessment unavailable/expired/content changed or deployment prerequisite missing; do not award progress |
| PostgREST `PGRST202` | RPC absent from deployed schema/cache; unavailable state, never success fallback |

These codes do not uniquely identify one UI message. Retain operation context; do not expose raw database error details or log session tokens.

## Assessment availability

`list_server_assessments`, `get_server_assessment`, `begin_assessment_attempt`, `submit_assessment_answers`, `get_assessment_review` exist in the local assessment proposal. The three begin/submit/review names were **absent in the fresh Cloud inspection**. Do not use raw answer columns or calculate trusted Cloud scores in Flutter as a fallback.

Local assessment tests enforce session ownership, consent, approved/enabled scoring, stable attempt identity and immutable replay. Answer/explanation/transcript review is available only to the owner after submission in that proposal. This is not live acceptance. Existing catalog preview/self-practice is not equivalent to trusted assessment.

## Prepared catalog DTO — no endpoint yet

Type definitions: `supabase/functions/_shared/backend-contracts.ts`.

`Page<CatalogSummary>` contains `items`, nullable opaque `next_cursor`, and `catalog_version`.
Each summary contains `ref`, `title`, nullable `level`/`estimated_minutes`, `preview_only`, `production_eligible` and `eligibility_reasons`. Listings must omit exercise bodies, answer material and transcripts. Details must resolve exactly the requested reference/version and page large subunits separately.

`ContentRef` binds `content_type`, original logical `content_id`, Cloud `lesson_id` UUID, original `source_id` and `content_version`. Source IDs may be numeric/string IDs; preserve them instead of generating new IDs. A trusted server resolver must establish this binding from existing catalog metadata. No client-supplied binding grants access. Canonical mapping artifacts remain proposals until reviewed.

Summary/detail resolver, cursor authentication and catalog-version storage are **BLOCKED on schema/package review**, not deployed here. Existing client catalog transports remain unchanged.

## Learning Event v1 — local validation only

Reuse [existing event contract](RECOMMENDATION_EVENT_CONTRACT.md). TypeScript validation rejects unexpected keys (including `user_id`), client correctness/provenance, invalid IDs/duration/timezone and incomplete recommendation references. `validateClientLearningEvent` returns only the validated client observation; it does not attach ownership or return an acknowledgement.

Future successful durable ingest response:

```json
{
  "schema_version": "learning-event-ack.v1",
  "event_id": "11111111-1111-4111-8111-111111111111",
  "status": "accepted",
  "received_at": "2026-12-15T12:00:00Z"
}
```

This is a **synthetic contract illustration**, not a real receipt. Retry must return `duplicate` with the original stored `received_at`. Reused owner/event ID with a different canonical payload must return `409 event_conflict` without overwrite. Invalid wire data maps to `422 invalid_event`; unauthorized references to `403 forbidden`; unavailable durable storage to `503 event_store_unavailable`. No production event endpoint, table or durable acknowledgement exists in this change.

Server prerequisites: verified session, current consent, content/exposure/attempt ownership, explicit clock-skew policy, transactional append and unique `(auth_uuid,event_id)`. Only a trusted scorer can emit canonical correctness. Null unmeasured duration remains null. Do not reinterpret self-rating as scored accuracy.

Client: capture owner+lease before async operations; keep queued UUID/payload stable; flush only for the original owner and current consent; invalidate stale reads/writes on A→B; do not transfer guest history or retag queues. Codex 2 owns this implementation and device evidence.

## Recommendation preparation

`supabase/functions/_shared/recommendation.ts` directly ports the existing Python Ranker; it does not introduce a new algorithm. Inputs are trusted normalized `Candidate[]` and `Profile` snapshots, method `knowledge|content|hybrid`, `k`, and timezone-aware server timestamp. Missing history stays unknown; empty observed history stays empty. Scores/reasons/version/duration preserve Python semantics, including cold start and approved-content gates.

Outputs contain original `content_id`, `content_type`, `recommendation_score`, `score_breakdown`, `reason_codes`, `explanation`, `algorithm_version`, `generated_at`, `estimated_minutes`. Before a future response, attach authorized `ContentRef`, request/exposure UUID and catalog version. No HTTP handler, DB profile adapter, persisted exposure or deployment is included. Synthetic opt-in is a local test argument; it must never become a request field or production flag. An empty eligible catalog yields `[]`, never pending or fabricated lessons.

Parity fixture: `docs/fixtures/recommendation-parity.synthetic.json`, generated by the unchanged Python engine using `tool/export_recommendation_parity.py`. All approval booleans in that fixture describe synthetic tests only. It contains no authorized production curriculum or real learner records.

## RAG / Agent integration gates

Existing `ai-gateway` accepts chat `{operation:"chat",request_id:<UUIDv4>,input:{text,mode,history}}`; history contains only user/assistant messages. Existing Auth, consent and durable quota checks must remain in that shared server boundary. `mode` does not make ordinary chat a grounded Tutor or an Agent.

RAG must add a dedicated authenticated operation after retrieval acceptance. Return explicit `status: answered|insufficient_context`, grounded answer and citations bound to retrieved `ContentRef`/chunk/source/version. Citation IDs/URLs must come from authorized retrieval, never an arbitrary model URL. No-context handling must avoid a fabricated grounded answer and may avoid generation entirely.

Existing `documents`/`document_chunks` have owner RLS and a `vector(1536)` column. They are not an approved catalog index: rights/review/source-version/model metadata and a catalog-to-chunk authorization contract are missing. Do not upload pending content there or claim a working retrieval pipeline. Embedding model/dimension compatibility, authorized corpus, local retrieval migration and quota authorization need concrete review before ingestion/provider work.

Agent read tools must use session-scoped profile/history and eligible recommendation IDs. A proposed plan is not saved progress. Important writes require an owner-bound, expiring, single-use server confirmation bound to the exact proposal/version, plus transactional replay protection. Durable plan/confirmation contracts and accepted learning events do not yet exist. Do not substitute an in-memory confirmation flag or client boolean for this guarantee.
