# Schema Integration Review — 2026-12-13

Review executed; LOCAL_VERIFIED where evidence is recorded. Owner acceptance pending. Dataset remains READY_FOR_CODEX_REVIEW, not INTEGRATION_READY. Critical security findings prevent integration. This is the owner-requested dataset review label, not a new application roadmap phase or acceptance of Phase 2–5. Existing strict sequential Phase 0–15 governance remains in force.

| Boundary | Verified state |
|---|---|
| Application | `main`, `42a49eee9dd1ef161309becd42a515420d25dbc1`; origin/main same after fetch |
| Dataset | orphan `dataset`, `0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951`; origin/dataset same after fetch |
| Read location | existing clean `scratch/worktrees/dataset`; no checkout in application directory |
| Git | large pre-existing modified/deleted/untracked working set, including application, backend and docs; preserved. New review files and additive documentation notes only. No merge/commit/push |
| Manifest | 138 actual files; 135 listed payload paths + 3 documented self/report exclusions; all 135 byte SHA-256 match |
| Versions | schema/dataset/curriculum/source registry 1.0.0; prior dataset 0.2.0 |
| Counts | 68 schemas, 102 fixture cases, 41 field mapping rows (not 41 tables); 2 courses, 7 levels, 70 units, 350 outlines, 630 objectives, 695 tags, 1,400 activity blueprints, 433 assessment blueprints |
| Graph | 1,483 nodes; 2,993 edges; 280 REQUIRES; 350 lessons reachable; no dangling edges or hard cycles |
| Validation | baseline Windows run 99/102 and unit errors; corrected environment only: 102/102 fixtures, 5/5 unit tests |
| Security | local negative probes 5 PASS / 3 FAIL; extra RAG contract probes 0 PASS / 3 FAIL; staging security unverified |

Architecture: Flutter/Dart with GoRouter, Riverpod/GetIt dependencies, Supabase Flutter SDK, JSON/Dart content repositories and user-scoped SharedPreferences. Python FastAPI gateway is diagnostic security infrastructure only, readiness 503, no provider/Recommendation/RAG/Agent execution. See [pubspec.yaml:1](../../pubspec.yaml#L1), [lib/services/learning_service.dart:8](../../lib/services/learning_service.dart#L8), [lib/core/storage/user_scoped_storage.dart:1](../../lib/core/storage/user_scoped_storage.dart#L1), [backend/gateway.py:195](../../backend/gateway.py#L195).

Four migrations exist: initial schema (32 public tables), onboarding, profile integrity and catalog gates. Local all-migration reconstruction has 33 public tables. Historical snapshots showed initial-only Cloud schema. At final cross-check, the current [login repair report](../AUTH_LOGIN_REPAIR.md) records separately owner-approved onboarding/profile apply, 33 RLS tables, successful single-account survey/Home recovery and catalog gate still pending. That report supersedes the earlier missing-onboarding blocker. No current Cloud connection was made by this review; reported repair evidence is not independently reverified here. No staging credentials/environment supplied; production was never substituted. [docs/database_catalog_20261212.json:1](../../docs/database_catalog_20261212.json#L1), [docs/APP_FUNCTIONAL_SMOKE_20261213.md:1](../../docs/APP_FUNCTIONAL_SMOKE_20261213.md#L1).

Decisions: **Offline Pilot Authoring CONDITIONAL GO**, **Staging Integration NO GO**, **Production Publishing NO GO**. These are technical recommendations for owner approval; Dots Phase 4 has not started. Conditional offline scope excludes real placement keys, private learner data, execution of agent tools and publishing. [Conditions](PHASE_4_READINESS.md), [handover](HANDOVER_TO_DOTS.md).

All 22 review criteria were addressed: branch/commit, manifest, rerun, DB/Flutter comparisons, placement static/local evidence, explicit staging/runtime limitation, identity, graph, three AI contracts, assets, pipeline, evaluation, tests, readiness and handover. This review performed no deployment/import/migration/user-data mutation. The separately documented login repair is outside this review action history. Review completion does not close the blockers or establish owner-accepted DONE.

Read [validation](DATASET_VALIDATION_RESULTS.md), [68-schema / 41-row matrix](SCHEMA_COMPATIBILITY_MATRIX.md), [test results](TEST_RESULTS.md), [blockers](BLOCKERS.md). Supporting scripts are review-only, not production adapters.
