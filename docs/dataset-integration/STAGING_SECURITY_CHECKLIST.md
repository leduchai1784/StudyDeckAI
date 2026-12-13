# Staging security verification

## Approved handover status - 2026-12-13

The owner acknowledged Phase 3.6 local testing and approved handing the remediation to Dots for offline Phase 4, limited to two units and ten existing lesson IDs. Offline Pilot Authoring remains **CONDITIONAL GO**; Staging Integration **NO GO**; Production Publishing **NO GO**. [Authoritative scope and acceptance](HANDOVER_TO_DOTS.md).

Publication branch: `review/phase-3-6`, based on application commit `63fb01d917ebffe8a2bda7c8a0613ad3c6618cb9` already pushed by the owner. Local execution results below were recorded before that packaging commit; this documentation publication does not claim a new runtime test. Earlier pending-owner wording is historical and superseded only for this handover/offline scope. Staging, upstream dataset fixes and all production restrictions remain unchanged. No Phase 4.5 execution is authorized.

---

**STAGING_SECURITY_NOT_VERIFIED. NO GO.** No authorized staging runtime/credentials provided; production project sxrbxlsuuqidjrpgzxwb is never a substitute. Do not create another Cloud/paid project automatically. Local Supabase is acceptable later if provisioned and authorized. PGlite is not GoTrue/PostgREST/Storage.

Preparation for an authorized operator (not executed here):

1. Confirm isolated target URL/ref, permission and backup/restore plan; inspect all pending migration dependencies, including still-pending catalog gate. Never replay separately applied onboarding/profile files blindly.
2. Apply reviewed migrations only under separate authorization. Verify private schema is not in Data API exposed schemas, grants and SECURITY DEFINER owner/search_path/EXECUTE privileges; run Supabase database advisors. Check raw table, column and inherited-role privileges. Ensure service key remains server/operator-only.
3. Provision real staging A/B sessions with current consent and synthetic approved quiz/reading fixtures. B must have a result visible to scorer; private key and transcript fixtures must exist before testing. Enable only the synthetic exact-v1 test in private reading_scoring_tests. Confirm no production content/user data is copied.
4. Set process environment only: STUDYDECK_STAGING_AUTHORIZED=YES, STUDYDECK_STAGING_REF, STUDYDECK_STAGING_URL, STUDYDECK_STAGING_PUBLIC_KEY, STUDYDECK_STAGING_A_TOKEN, STUDYDECK_STAGING_B_TOKEN, STUDYDECK_STAGING_SCORER_KEY. Never put actual values in shell history, Git, report, client/assets or logs.
5. Run `python -B tool/verify_schema_staging.py --execute`. Script validates URL/ref and explicit opt-in before requests, rejects production, disables redirects and does not print response bodies/tokens/identities. It checks anon/A key denial, nonempty safe DTO, scorer key read, non-vacuous A/B result isolation and direct-score INSERT denial. 404 is not accepted as successful authorization denial. A missing fixture or endpoint blocks acceptance.
6. Complete the remaining RPC matrix below using staging A/B JWT clients; the small HTTP script is not the full matrix. Keep safe status/field/count evidence and runtime versions. No authenticated 404 can be counted as successful security.

Mandatory RPC matrix: anonymous begin/submit denied; authenticated missing consent denied; A begins synthetic attempt; B cannot submit A; score/user_id/extra args/malformed/oversized answers rejected; correct/wrong/unanswered scoring matches known synthetic fixture; replay same response + one row; changed replay conflicts; expired/revoked tests denied; direct result INSERT/UPDATE/DELETE denied; A cannot SELECT B results or nested relation; raw/composite/select=* cannot expose key; safe view fields only; active service role reads private keys only through approved backend/direct DB channel; private-schema REST not exposed. Verify actual transaction race with parallel requests and rollback count.

Storage (if configured in target): private bucket key/transcript fetch denied to anon/A/B, authorized scorer works, signed URL scope/expiry/revocation and no public-object copy. No bucket or policy was added in this remediation, so Storage tests require an explicit fixture and authorization; missing objects are BLOCKED rather than denied PASS.

Exit gate: every mandatory negative passes against actual runtime; no private fields in bodies/caches/logs; known B fixture remains unchanged; actual history preserved; no security advisor blocker; reviewed content/assets and importer/mapping concurrency acceptance. Full raw evidence must stay private if it contains tokens or answers. Publish only redacted counts/statuses. Production remains NO GO regardless of staging outcome in this phase.
