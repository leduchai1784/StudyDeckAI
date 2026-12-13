# Test execution record

2026-12-13. No production DB/provider call, dataset write, migration or device test. Status separates observation expectations from functional acceptance. Tool invocation transcripts contain Flutter/backend results; durable review-specific evidence is linked below.

| Test / command | Expected | Actual / status | Time / evidence |
|---|---|---|---|
| git fetch origin main dataset | Pin refs | PASS, main/dataset match supplied hashes | command transcript; fetch retried with approval after .git write denial |
| Python dataset validator, README flags first Windows run | 102 PASS | FAIL: 99 PASS/3 TIMEZONE | 9.792 s; [initial](evidence/dataset-validator.json) |
| Dataset unittest initial | 5 methods PASS | FAIL: 3 methods pass, 1 method fail (3 subtests), 1 ERROR UTF-8/cp1258 | 11.511 s; [initial](evidence/dataset-unittest.txt) |
| validator -B -X utf8 with tzdata | 102 fixtures PASS | PASS 102/102, no fixture skips | 9.096 s; [output](evidence/validator-utf8-tzdata.txt) |
| unittest -B -X utf8 with tzdata | 5 methods PASS | PASS 5/5, no skips | 10.862 s; [output](evidence/unittest-utf8-tzdata.txt) |
| independent manifest SHA/inventory | no mismatches | PASS 135 entries, 138 files incl exclusions | [evidence](evidence/independent-manifest.json), review_checks.py |
| independent graph DAG/reference traversal | no missing/cycles | PASS, 350 reachable / 280 hard edges | [evidence](evidence/independent-graph.json) |
| node docs/dataset-integration/placement_probe.mjs | 8 security expectations pass | **FAIL 3**, PASS 5 | 1.818 s; [results](evidence/local-placement-probe.json) |
| contract_probes.py identity SQLite model | 8 invariants pass | PASS 8 | 0.747 s including schema probes; [results](evidence/contract-probes.json) |
| contract_probes.py extra RAG negatives | 3 inconsistencies rejected | **FAIL 3** (all accepted) | same results; fixture-mode gaps, no production bypass claim |
| dart docs/dataset-integration/model_probe.dart | adapter need + current null/date behavior | PASS 4 observations; three expected raw-payload rejections and one null/date roundtrip; expected rejection is not adapter PASS | 0.096 s final rerun; [results](evidence/flutter-model-probe.json) |
| flutter analyze --no-pub | no issues | PASS, no issues found | 14.1 s baseline; 5.3 s final, tool transcript |
| flutter test --no-pub --reporter expanded | regression clean | PASS 171 unit/widget tests | runner 52 s, tool transcript |
| python -B -m pytest backend/tests -q -p no:cacheprovider | signed-token local checks pass | PASS 61 | 19.26 s, tool transcript; mocked JWKS, no actual Supabase JWT |
| python -B -m unittest discover -s tool -p test_*.py -v | tools pass | PASS 25 | 0.927 s, tool transcript |
| Schema→DB importer dry run / actual PostgreSQL ID race | implemented importer and authorized target | BLOCKED, no importer/staging; SQLite sketch only | designed in IMPORT_PIPELINE_DESIGN.md |
| Direct Supabase REST anon/A/B/scorer, private Storage, real JWT/RLS | actual authorization denial | BLOCKED: STAGING_SECURITY_NOT_VERIFIED | no authorized isolated Supabase runtime/credentials; no production substitute |
| Existing emulator/physical integration tests | authorized test target/device | SKIPPED, review changes no app UI/runtime; prior smoke not rerun | no DEVICE_VERIFIED claim |
| Dart/PostgreSQL canonical SHA equivalence | golden parity | SKIPPED; Python-only v1 authority selected | vectors supplied, no cross-language dedup claim |
| Pilot AVAILABLE media byte/MIME/license tests | real asset supplied | BLOCKED/NOT_APPLICABLE to schema-only release | no pilot media; no fake availability |

No failing assertion or fixture was weakened. Initial environment failures retained and traced; final environment pinning is a corrective setup, not a dataset edit. Existing security failures are pre-existing schema behavior, extra RAG failures are baseline validator coverage gaps; no app behavior changed in this review. Reviews/scripts do not form a complete dataset importer or production acceptance suite.

Dart direct run initially stalled under sandbox and was cancelled; authorized escalated offline rerun completed successfully. The local placement probe reconstructs all four repository migrations, including the catalog migration that remains pending in the separate Cloud repair report. It does not replicate current Cloud deployment.

Final review-tool lint: adding the standalone Dart probe initially introduced three avoid_relative_lib_imports info findings. Changed only review probe imports to package imports; final flutter analyze reports no issues (5.3 s), and four model observations pass again (0.096 s). No application source changed. Required 19 documents exist, evidence JSON parses, 537 local Markdown links checked with zero missing targets; dataset working tree clean.
