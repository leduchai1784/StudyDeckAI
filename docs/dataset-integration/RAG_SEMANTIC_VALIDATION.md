# RAG semantic remediation

## Approved handover status - 2026-12-13

The owner acknowledged Phase 3.6 local testing and approved handing the remediation to Dots for offline Phase 4, limited to two units and ten existing lesson IDs. Offline Pilot Authoring remains **CONDITIONAL GO**; Staging Integration **NO GO**; Production Publishing **NO GO**. [Authoritative scope and acceptance](HANDOVER_TO_DOTS.md).

Publication branch: `review/phase-3-6`, based on application commit `63fb01d917ebffe8a2bda7c8a0613ad3c6618cb9` already pushed by the owner. Local execution results below were recorded before that packaging commit; this documentation publication does not claim a new runtime test. Earlier pending-owner wording is historical and superseded only for this handover/offline scope. Staging, upstream dataset fixes and all production restrictions remain unchanged. No Phase 4.5 execution is authorized.

---

Before: all three original mutated bundles accepted by pinned dataset validator. After: [application guard](../../tool/dataset_contract_guard.py) rejects all three; original validator remains unchanged and still accepts them. **PENDING_DOTS** until a new pinned dataset commit passes its own new negatives. [Before](evidence/phase3_6/contract-before.json), [after](evidence/phase3_6/contract-after.json), [full proposed regression bundles](contract-proposals/rag-semantic-fixtures.json).

Guard runs only after structural validation. Metadata/top-level review_status/content_version/language/license must match. Singular topic must be registered and included in knowledge_tags; all tags must be registered. Document source must appear in metadata.source_ids and source registry; TID blocked. Chunk must resolve a document with matching content version, source URL/ID, license, language, review state and topic; tags must be a subset of parent's tags. ACTIVE chunk cannot point to inactive/withdrawn parent. Scorer-only structured fields are rejected recursively.

Production additionally requires active/non-synthetic reviewed records, evidence reference, APPROVED review, rights ALLOWED, approved source, allowed/non-revoked RAG license and eligible parent. Pinned upstream validator still supplies checksums, release evidence binding, source references, structural types and citation lineage; guard does not replace it. Free text does not prove private-key absence: source classification, private-store exclusion and human content review remain required. Private knowledge authorization remains a later runtime dependency; shared corpus cannot carry arbitrary owner_id.

Dots request: add these same checks to validator semantic branches; add document metadata mismatch, parent-version mismatch, unknown/missing/mismatched topic, unknown tags, source/license mismatch, revoked parent and private-key negatives. Nominal 102 fixtures/5 tests must remain; report new totals. Validation-only fixes may be proposed as a validator patch (1.0.1) without wire changes; schema changes require a separate negotiated version. Do not overwrite reviewed baseline or claim the application guard fixes dataset acceptance.

No retrieval/embedding/RAG engine was implemented. Unit tests verify gate logic and source/privacy negatives. Eight tool tests pass, plus three original bundles rejected by guard. Runtime retrieval isolation/rate/quality still unverified; NO GO for RAG integration.
