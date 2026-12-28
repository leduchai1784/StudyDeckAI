# Shared learning-material RAG — offline retrieval contract

Scope: exact existing Supabase learning catalog rows only. This package has no
learner-facing corpus, route, live reader, provider call, new schema, source
insert, or feature enablement. The injected allowlist defaults to empty.
Synthetic tests establish contract behavior, not live retrieval or rights.

## Why the current catalog cannot be treated as a RAG corpus

- [Catalog publication](../PHASE3_CATALOG_PUBLICATION.md) records 894 vocabulary
  owner approvals for cleaned app use, not independent expert review or AI
  rights. The publishing migration explicitly distinguishes pending reference
  access from approval. Parent course/lesson metadata may still be pending.
- [Expanded import](../EXPANDED_VOCABULARY_IMPORT.md) preserves Word Atlas and
  CEFR-J attribution, original identities and source provenance; the import
  itself was pending review. [Pruning](../VOCABULARY_PRUNING.md) retained complete
  rows without expert review. Rights to a bare headword/list do not establish
  rights or accuracy for its enriched definitions, examples and translations.
- [Word Atlas notice](../../tool/content_sources/WORD_ATLAS_LICENSE.md) is
  source-specific CC BY 4 evidence to the extent the contributors can grant;
  [its import](../../tool/content_sources/README.md) labels AI-assisted
  translations pending human review. IELTS-open entries cannot be considered
  approved merely from this license. Do not use excluded IELTS Dictionary
  material or assume another catalog inherits this license.
- [Catalog compiler](../../tool/publish_learning_catalog.py) preserves release
  source_sha256, original numeric word to UUID bindings and known attribution.
  Its owner authorization is for upload/display. A system vocabulary row and
  release hash are not a RAG permission or an exact post-cleanup excerpt hash.
- [Reading import](../READING_CATALOG_IMPORT.md) records an owner attestation
  for Cloud storage/display, not independent publisher permission. Grammar's
  answer-free public reader is useful for practice, but [its report](../GRAMMAR_CATALOG_DOWNLOAD.md)
  explicitly does not certify all raw lesson grants. Do not index raw lesson
  JSON, scorer keys, answer banks, assessment transcripts or private records.
- [Access design](RAG_ACCESS_DESIGN.md) separates shared and owner-private
  material. The existing documents/document_chunks are owner-private uploads,
  not the shared learning corpus. This contract does not use those tables.

No current source-specific, version-bound RAG permission and approved chunk
evidence has been verified in this audit. Therefore the production allowlist
is empty until the project owner/curator supplies exact evidence. Existing
approved learning access and corpus row counts are not substituted for it.

## Minimal shared source projection

Start with a deliberately narrow exact vocabulary lookup, not a generic
grammar/exam/document search. Existing public vocabulary rows have explicit
term, meaning, example, pronunciation and part_of_speech fields; stable UUID
and lesson/course joins can identify one approved source. The lexical key is
term; the quote is exactly one approved field, never a generated sentence or
raw lesson payload. Limit to 32 explicitly allowed chunks, at most three
citations, each at most 1000 characters, and a 300-character/32-token query.
No broad search of the catalog is accepted. Ambiguous headwords/comparisons,
unrelated questions and no match abstain. Response only says the excerpt is
related, never a full explanation, IELTS judgment or AI score.

For every approved chunk a trusted curator registry must supply the following
(not caller JSON, not inferred from publication):

| Evidence | Exact meaning |
|---|---|
| namespace, courseId, lessonId, vocabularyId | Current canonical allowed vocabulary namespace and UUID joins; confirm exact original-ID binding against server metadata, not title matching |
| sourceId, sourceRevision, releaseSha256 | Stable source registry identity, reviewed revision and pinned course release hash; verify source provenance and current revision, including post-import alterations |
| chunkId, locator, payloadSha256, excerptSha256 | Stable chunk id, one allowed field, SHA256 of versioned ordered safe-row projection and SHA256 of exact UTF-8 quote bytes. Do not normalize source text for hashing |
| reviewStatus=approved, reviewReference | Authorized content/field reviewer and version-bound review receipt (identity/date/scope stored in evidence registry, not arbitrary claim) |
| rightsStatus=allowed, rightsScope=shared_learning_extract_v1, rightsReference | Source-specific permission evidence covering retrieval and display of this exact excerpt/version; distinct from upload/storage/display, model-provider permission and generic app approval |
| sourceUrl, licenseId, licenseUrl, attribution | Verified source and license plus required contributor attribution/modification notice; no placeholder or excluded origin |
| active=true, withdrawn=false | Withdrawal/revocation overrides prior approval and release rollbacks |

A future trusted current request reader must supply explicit safe fields with
course/lesson/vocabulary review approved, release ready, active/not withdrawn,
and current request access checked and allowed. The pure adapter checks exact
bindings, exact field/hash, shape (no extra scorer/private fields), duplicate
and missing-row failures, and bounded complete inventory. It never asserts
that the injected evidence itself was obtained from a real role or curator.

## Reuse and future runtime boundary (not implemented/deployed)

- Reuse the source/version binding principle from
  [recommendation_evidence.ts](../../supabase/functions/_shared/recommendation_evidence.ts),
  not REC readiness/duration flags as RAG rights. Reuse the existing isolated
  Tutor authentication, request limits, canonical origin and short-lived
  capability when a live pilot is separately approved. Keep ordinary
  Gemini ai-gateway unchanged. Do not import the original local Tutor corpus,
  its hardcoded notes/aliases, or a DeepSeek model call into this contract.
- Use a server-owned shared curator manifest (proposed additive metadata-only
  registry referencing existing vocabulary IDs, not a new copy of lesson
  content or a fake private owner). Client roles cannot insert/approve rights.
  Start empty. Registry must provide active/withdrawn state and exact evidence
  references; a future reviewed SQL/RLS migration is separate and explicitly
  authorized, not created or applied here.
- A future isolated authenticated adapter validates session/current learner
  consent and capability, reads only active current manifest IDs, and queries
  existing canonical public vocabulary safe columns with caller JWT/RLS,
  parameterized equality on vocabulary/lesson/course UUID and namespace.
  It verifies parent approval, release SHA/version, exact word binding and
  source/rights metadata. Any check of original-ID binding inside a vocabulary
  envelope is a bounded server-side boolean only; never return raw lessons.
  No service-role bulk read, arbitrary dynamic SQL/table/URL, user-provided
  filter or cross-learner query. The learner's query stays in the pure bounded
  lexical layer, not in a database SQL string. Existing vector(1536) private
  chunks are unnecessary; no embedding/provider cost or model key required.
- Before returning a quote, reload the current curator manifest and reread the
  exact selected source under the same request scope. On changed/missing
  approval, release, rights, hash or access, abstain rather than serve stale
  or partial evidence. Citation opens require exact chunk/source/revision and
  both hashes and independently recheck manifest, access and bytes. A future
  UI must use a new typed shared-catalog citation (UUID/source/hash) instead
  of loosening the legacy sd-* original-note parser, keep ordinary chat
  history separate, and recheck fresh citation lookup. A previously delivered
  quote may have been copied by a learner; do not promise instant erasure.
- Current shared extraction does not call an AI provider. To add DeepSeek
  later, require explicit rights for that downstream processing and exact
  provider/model metadata plus reviewed answer-grounding evaluation; use only
  bounded approved excerpts and enforce citations against current bytes.
  Provider failure must fall back to related verified quotes or abstention.
  A provider alias, successful connectivity or valid citation ID is not
  evidence of the requested model build or faithful generated prose.

## Acceptance sequence

1. Offline Deno tests use synthetic-only fake metadata, quote and injected
   reader, no network/secret permission and no real source rows. Verify
   default empty, exact field hashes, deterministic lexical matching and
   cap, unrelated/ambiguous no-hit, pending/rejected/withdrawn/foreign or changed
   identities, missing rights/review, excluded source, duplicate or incomplete
   inventory, extra private/scorer fields, in-flight revocation/drift, exact
   citation re-open and no error/source leakage. Query never reaches reader.
2. A reviewed future server/SQL adapter needs disposable PostgreSQL RLS tests:
   authenticated current consent+exact approved source allowed, anon/expired/
   unapproved/withdrawn/altered or hidden parent denied, clients cannot write
   manifest rights, query/filter injection and raw scorer/learner data denied.
   Verify current source/version/digest and revocation before return and again
   at citation opening; no arbitrary reader or permission expansion.
3. Before any live change, owner/curator selects exact existing source rows
   (small vocabulary slice), verifies source-specific rights and derivative
   display permission, reviewers and current canonical hash/UUID binding,
   records the manifest approval, verifies current live schema/policies without
   reading private learner rows, and approves only additive registry/adapter
   deployment on the existing project. No rows inserted just to pass tests.
4. Use an authorized QA identity and actual current eligible source subset
   to verify retrieval and source opening, no-hit, denied alternate account
   or expired capability, revoked source and unchanged ordinary chat. Record
   exact revision, eligible source count, retrieval/citation outcomes and
   latency. Separate local fixtures from actual source tests and any later
   provider-generation test. A reviewed evaluation set can measure Hit Rate,
   MRR, Context Precision/Recall, citation correctness and Unauthorized
   Retrieval Rate; target zero unauthorized retrieval. Do not claim learner
   outcomes or model quality from the offline contract.
