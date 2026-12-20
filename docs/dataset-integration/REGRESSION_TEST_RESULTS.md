# Phase 3.6 regression results

## Approved handover status - 2026-12-13

The owner acknowledged Phase 3.6 local testing and approved handing the remediation to Dots for offline Phase 4, limited to two units and ten existing lesson IDs. Offline Pilot Authoring remains **CONDITIONAL GO**; Staging Integration **NO GO**; Production Publishing **NO GO**. [Authoritative scope and acceptance](HANDOVER_TO_DOTS.md).

Publication branch: `review/phase-3-6`, based on application commit `63fb01d917ebffe8a2bda7c8a0613ad3c6618cb9` already pushed by the owner. Local execution results below were recorded before that packaging commit; this documentation publication does not claim a new runtime test. Earlier pending-owner wording is historical and superseded only for this handover/offline scope. Staging, upstream dataset fixes and all production restrictions remain unchanged. No Phase 4.5 execution is authorized.

---

| Command / check | Actual | Evidence / limits |
|---|---|---|
| Original placement_probe.mjs before edits | 5 PASS / 3 FAIL reproduced | [security before](evidence/phase3_6/security-before.json) |
| Original contract_probes.py before edits | 8 identity PASS, 3 RAG negatives FAIL reproduced | [before](evidence/phase3_6/contract-before.json) |
| node tool/test_schema_remediation.mjs | 49 PASS / 0 FAIL, 2.015 s final | [after](evidence/phase3_6/security-after.json); SQL grants/RLS/scorer/replay/FK/identity/rollback, synthetic claims |
| node tool/test_database.mjs | PASS clean/upgrade and existing onboarding/consent/RLS regressions | [SQL report](../database_test_results.json); every legacy field compared, excludes additive review/provenance columns only |
| Dataset validator -B -X utf8 | PASS 102/102 fixtures | [output](evidence/phase3_6/dataset-validator.txt), 12.905 s |
| Dataset unit tests -B -X utf8 | PASS 5/5 methods | [output](evidence/phase3_6/dataset-unittest.txt), 14.547 s |
| validate_contract_changes.py | 3 guard negatives PASS, 8 Agent proposal fixtures PASS | [result](evidence/phase3_6/contract-after.json); upstream 3 negatives still accepted, PENDING_DOTS |
| python -B -m unittest discover -s tool -p test_*.py -v | PASS 41 (25 baseline + 16 new), 0.852 s | Tool transcript; added RAG, identity adapter, staging safety tests |
| python -B -m pytest backend/tests -q -p no:cacheprovider | PASS 61, 23.50 s | Signed-token/JWKS fixtures, not Cloud JWT/provider |
| flutter test --no-pub --reporter expanded | PASS 178 (171 baseline + 7), 52 s final | Public DTO + mocked submission/account-switch tests; no device/Cloud claim |
| flutter analyze --no-pub | PASS no issues, 4.5 s final | No suppressed assertions/lints |
| dart model_probe.dart | PASS four baseline observations, 0.126 s | [baseline model observation](evidence/flutter-model-probe.json); not adapter integration |
| Python/Dart/PostgreSQL hash comparisons | 28 canonical-byte/file comparisons PASS; 5/22 native serializer mismatches | [hash report](HASH_PARITY_REPORT.md); native parity is NOT established |
| source secret scanner | PASS 0 findings | Bounded working-tree scanner, not complete credential certification |
| Actual staging REST/RPC/GoTrue/Storage, real concurrency | BLOCKED | STAGING_SECURITY_NOT_VERIFIED; no production substitution |
| Physical device/emulator integration and APK build | NOT RUN in this phase | Changes verified by compile/unit/widget/static checks; no DEVICE_VERIFIED claim |

Failures during development retained: initial new Reading submission mocks lacked originating request required by PostgREST response parsing, causing 3 tests to fail (175 pass in initial full run). Added request metadata to mock responses; all security expectations unchanged; targeted 3/3 and final full 178 pass. Initial analyzer found one missing-braces info in hash measurement tool; fixed and analyze clean. Sandbox Flutter test invocation stalled before output and was cancelled; approved outside-sandbox rerun provided results. These are not dataset/security fixes hidden by test changes.

No dataset validator/schema/fixture was modified. Existing 102 fixtures/5 methods remain baseline PASS, while independent new semantic requirements are explicitly pending Dots. Byte SHA parity must not be misreported as independent native-JSON equivalence. No failing test was deleted, disabled or weakened.
