# Learning Agent tool compatibility

## Approved handover status - 2026-12-13

The owner acknowledged Phase 3.6 local testing and approved handing the remediation to Dots for offline Phase 4, limited to two units and ten existing lesson IDs. Offline Pilot Authoring remains **CONDITIONAL GO**; Staging Integration **NO GO**; Production Publishing **NO GO**. [Authoritative scope and acceptance](HANDOVER_TO_DOTS.md).

Publication branch: `review/phase-3-6`, based on application commit `63fb01d917ebffe8a2bda7c8a0613ad3c6618cb9` already pushed by the owner. Local execution results below were recorded before that packaging commit; this documentation publication does not claim a new runtime test. Earlier pending-owner wording is historical and superseded only for this handover/offline scope. Staging, upstream dataset fixes and all production restrictions remain unchanged. No Phase 4.5 execution is authorized.

---

## Phase 3.6 precise change request to Dots

Confirmed missing names from required 11 minus actual nine call variants: **get_knowledge_mastery**, **get_assessment_results**. Not inferred replacements. No Agent runtime added.

| Contract | get_knowledge_mastery | get_assessment_results |
|---|---|---|
| Input | entities[{kind OBJECTIVE/KNOWLEDGE_TAG,external_id}], as_of | assessment_ids[], bounded limit, nullable cursor |
| Output | items with entity, nullable mastery, evidence_count/IDs, method_version/as_of; no evidence means unknown/null | actual attempt/assessment IDs/content_version/completed_at, score/total_points, trusted-or-legacy origin, local score scope and feedback release state; no keys/raw answers |
| Auth | Verified session owner/current consent, server builds scoped query; input has no user_id | Same; attempts/results must belong to current subject; feedback only when released |
| Database | Future objective/tag mastery + trusted attempt evidence and typed identity; not currently implemented | Existing quiz/reading/listening outcomes + trusted score_origin and future unified assessment alias/attempt adapter |
| Errors | Typed safe UNAUTHENTICATED/FORBIDDEN/CONSENT_REQUIRED/INVALID_ARGUMENT/NOT_FOUND/DEPENDENCY_UNAVAILABLE/VERSION_CONFLICT/RATE_LIMITED | Same; absent dependency is error/unknown, never fake score |
| Side effects | None; no materialized mastery write | None; never start/regrade/update attempt |
| Idempotency | Read-only as_of snapshot; cache key includes verified owner/version; no cross-user cache | Read-only cursor bound to verified owner/version; no replay mutation |
| Fixtures | Valid input, forged user field, unknown output, fabricated mastery without evidence | Valid input, forged owner field, dependency error, answer-key leak |

Four closed-schema JSON proposals in [contract-proposals](contract-proposals/get_knowledge_mastery.input.schema.json), paired output and assessment schemas; eight executable fixtures at [agent-fixtures.json](contract-proposals/agent-fixtures.json), all pass structurally. Proposal IDs deliberately use /proposals/, not approved v1 IDs. Proposed 1.1 extension requires Dots/owner review and consumer negotiation; approved pinned v1.0.0 remains unchanged. Schema validation cannot prove runtime owner isolation, cursor signing or evidence truth. Additional runtime negative requirements: A requests B evidence, stale consent, forged cursor, private rubric/key leak, and no synthetic results promoted to real evidence. These stay pending until the tool service exists.

---

Historical Phase 3.5 findings below are retained; the Phase 3.6 update above supersedes their current remediation status.


No Agent runtime exists. FastAPI diagnostic gateway and chat UI are not tools or a planning loop. Dataset has nine typed call variants; requested get_knowledge_mastery and get_assessment_results are missing. All tools require validated JWT/session, current consent where applicable, bounded payload/timeout/results and safe error envelopes. Internal user_id fields are assertions only: injected by backend or checked against verified subject, never passed through from LLM/client as authority.

| Tool | Existing piece / missing | Input → output | Dependencies / side effect / idempotency |
|---|---|---|---|
| get_user_profile | LearnerSetup/UserService partial; no agent binding | session → goal/level/time snapshot | users + pending onboarding; read only, as_of |
| get_learning_progress | scoped local services; no server aggregator | session, as_of → real completions/progress | future events/progress + content identity; read only |
| get_skill_mastery | missing calculation/tool | session, skills → evidence/unknown, as_of | trusted attempts/mastery; read only |
| get_knowledge_mastery | missing schema and implementation | session, objective/tag IDs → mastery evidence | owner objective mastery; read only |
| get_due_reviews | FlashcardProgressService local only | session, as_of → due items/minutes | SRS identity/state; read only |
| search_lessons | LearningService basic fetch; no eligibility search | query/version/limit/skills → ready eligible real lessons | approved catalog/graph; bounded read |
| recommend_lessons | empty RecommendationService | backend profile/time/limit → candidates/reasons | accepted recommendation service; read only |
| retrieve_knowledge | DocumentService CRUD only | question/authorized filters/k → chunks/citations/abstain | RAG ACL/version/license; read only |
| create_study_plan | schema only | proposed plan + idempotency key + confirmation → saved plan/version | owner plans/tasks, eligibility/graph; mutation; durable owner+key/hash |
| update_study_plan | schema only | plan_id/expected_version/replacement/reason + confirmation → new version | owner CAS transaction; mutation; add idempotency key, not currently a top-level argument |
| get_assessment_results | result models/tables; no unified tool/schema | session, assessment/attempt filter → authorized released outcomes | trusted scorer/owner results; never private keys; read only |

Inputs/result shapes in [schemas/agent/agent_tool_call.schema.json:1](https://github.com/leduchai1784/StudyDeckAI/blob/0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951/studydeck-data/schemas/agent/agent_tool_call.schema.json#L1), [schemas/agent/agent_tool_result.schema.json:1](https://github.com/leduchai1784/StudyDeckAI/blob/0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951/studydeck-data/schemas/agent/agent_tool_result.schema.json#L1). Search/recommend/retrieve schemas cannot enforce authorization. Missing tools should be deferred in pilot scenarios rather than inventing unrecognized tool_name. Dots may propose a versioned extension with positive/negative fixtures before including them. Plan mutations need an explicit confirmation reference binding user, proposal hash, goal/time scope and expiry; unknown/stale/replayed confirmation is rejected. expected_version is concurrency control, not a substitute for idempotency or user confirmation.

Errors: UNAUTHENTICATED, FORBIDDEN, CONSENT_REQUIRED, NOT_FOUND, NOT_READY, INVALID_ARGUMENT, VERSION_CONFLICT, DEPENDENCY_UNAVAILABLE, RATE_LIMITED; sanitized message, retryability and request correlation, no tokens/private evidence. Exact wire enum extension requires schema versioning. Never return zero mastery as known or fake assessment when upstream fails.

Observe (real profile/history) → Analyze (uncertainty/constraints) → Plan (real eligible IDs and time) → Execute (bounded authorized tools, confirmed mutations) → Evaluate (actual outcome) → Adapt (propose, never silently change goals). Revalidate prerequisites at execution, not only planning; scheduled prerequisites do not establish passes. Keep goals stable absent explicit owner action. No unrestricted SQL, hidden writes or cross-user data. Tools/runs/logs and evaluation remain future implementation.
