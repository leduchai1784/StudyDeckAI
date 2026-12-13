# Dataset Phase 4 pilot decision

## Approved handover status - 2026-12-13

The owner acknowledged Phase 3.6 local testing and approved handing the remediation to Dots for offline Phase 4, limited to two units and ten existing lesson IDs. Offline Pilot Authoring remains **CONDITIONAL GO**; Staging Integration **NO GO**; Production Publishing **NO GO**. [Authoritative scope and acceptance](HANDOVER_TO_DOTS.md).

Publication branch: `review/phase-3-6`, based on application commit `63fb01d917ebffe8a2bda7c8a0613ad3c6618cb9` already pushed by the owner. Local execution results below were recorded before that packaging commit; this documentation publication does not claim a new runtime test. Earlier pending-owner wording is historical and superseded only for this handover/offline scope. Staging, upstream dataset fixes and all production restrictions remain unchanged. No Phase 4.5 execution is authorized.

---

## Phase 3.6 decision update

Offline Pilot Authoring **CONDITIONAL GO**, limited to unit.a1.first-meeting and unit.if.campus-registration (10 exact existing lesson IDs in handover), draft shared/practice/original/licensed content only. This is a technical scope recommendation awaiting owner acceptance, not execution of Phase 4. Required upstream RAG validator fixes and contract version proposals must be resolved before calling resulting pilot validated/integration-ready.

Staging Integration **NO GO**: security mitigation is local-only, real REST/RPC/GoTrue/Storage/concurrency acceptance absent, dataset corrections/importer acceptance pending. Production Publishing **NO GO**. No automatic expansion to 4 units/20 lessons and no real private placement keys in public content. [Current report](PHASE_3_6_REMEDIATION_REPORT.md).

---

Historical Phase 3.5 findings below are retained; the Phase 3.6 update above supersedes their current remediation status.


| Scope | Decision | Conditions |
|---|---|---|
| Offline Pilot Content Authoring | CONDITIONAL GO (technical recommendation, owner approval pending) | Original/shared practice content only; preserve IDs; no real placement/private user corpus; versioned Dots fixes and validators before handback |
| Staging Integration | NO GO | Critical key/score boundaries and actual Supabase runtime tests unresolved; importer/migrations/adapters absent |
| Production Publishing | NO GO | Explicitly excluded from review |

The proposed 4 units / 20 complete lessons is a reasonable final pilot target, not current content readiness. Build a smaller first review slice: **2 existing units / 10 lesson contents**, 50 vocabulary senses, 100 independently sourced examples, 5 grammar concepts, 100 practice questions, 2 reading passages, 2 listening authoring exercises (audio NOT_PRODUCED until real), 5 writing prompts, 5 speaking tasks, 40 shared RAG chunks, and 10 cases each for Recommendation/RAG/Agent. Do not auto-approve even this reduced pilot. Expand to the user's proposed totals only after first-slice review and explicit owner approval; no exact totals imply expert validity.

Use existing `unit.a1.first-meeting` (Introducing Yourself/First meetings) plus the verified Foundation personal-information unit selected in HANDOVER_TO_DOTS. Each has existing lesson outlines; no regeneration of IDs, graph, objectives or prerequisite structure. Keep min requirements/type-appropriate assets: Writing Task 1 needs real licensed/original visual, Speaking Part 2 needs valid cue/preparation fields. Do not force A1 material into unsupported IELTS rubric/band claims.

Usable now for offline drafts: curriculum catalogs, lesson_content, vocabulary_sense, grammar_concept, learning_activity, public practice question + synthetic/example private key, skill authoring, shared RAG and evaluation schemas v1.0.0. Need Dots adjustments before validated delivery: Windows instructions, RAG duplicate-field/version/topic checks; explicit event semantics if authored; missing tools deferred or extended by version proposal; review evidence/case-origin semantics. Private RAG is out of first slice. Fields/versions and asset/security rules in handover.

Import gate is separate: complete schema validation, approved identity/DTO/DB mapping and migration design acceptance; actual isolated runtime and role negative tests; rights/review/assets; importer dry-run and transaction/progress-preservation tests. Publish gate additionally requires owner approval, accepted main-roadmap dependencies and production-specific rollout/rollback verification. Offline authoring never grants permission for either gate.
