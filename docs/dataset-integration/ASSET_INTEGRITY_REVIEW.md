# OPEN-04 — hash and asset integrity

| Hash | Definition / result |
|---|---|
| File | SHA-256 original bytes, including UTF-8/BOM/CRLF; all 135 manifest payload entries match |
| Record | Python JSON UTF-8, ensure_ascii=False, sorted keys, separators comma/colon, allow_nan=False; remove metadata.checksum only |
| RAG content | SHA-256 UTF-8 content string; distinct from record hash; locator uses Unicode codepoints |
| Asset | SHA-256 downloaded/file bytes; unavailable fixture has no checksum claim |
| Manifest | Hash separately pinned to review/Git commit; no self-reference hash inside itself |

Authority: [validators/validate_dataset.py:54](../../scratch/worktrees/dataset/studydeck-data/validators/validate_dataset.py#L54). [Python vectors](evidence/canonical-vectors.json): integer 1 and float 1.0 differ; composed é and decomposed e+accent differ. Record hashing does not normalize Unicode. Vocabulary normalized_lemma uses NFKC + whitespace collapse + casefold only for lemma matching; never silently apply that transform to file or record hashes. Sorting/object key order, escaping, decimal/exponent/negative-zero, null/bool, supplementary characters and Unicode offsets require golden parity vectors before another language computes hashes.

Decision: keep Python canonicalizer as v1 import authority, store algorithm ID and computed hash; Dart transports opaque hashes and SQL stores/verifies supplied authority values. No Dart/SQL canonical JSON hashing found/implemented; cross-language hash parity **SKIPPED**, not claimed. PostgreSQL jsonb::text and Dart jsonEncode must not be assumed byte-equivalent. If future multi-language hashing is required, version canonicalization with golden vectors (consider a formal canonical format) and pin dependencies first.

Asset union requires AVAILABLE: HTTPS URL, SHA-256, allowed MIME, source references and duration_seconds for audio; NOT_PRODUCED/UNAVAILABLE/WITHDRAWN have no playable URL. Listening duration_ms/transcript segments must convert units explicitly; bytes and actual decoded duration must be verified, not only schema numeric fields. [schemas/common/asset.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/common/asset.schema.json#L1), [schemas/skills/listening.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/skills/listening.schema.json#L1).

This release contains schemas/blueprints/synthetic fixtures, not pilot audio/image/pronunciation/reading attachments. Valid listening fixture has NOT_PRODUCED audio; no playable media accepted. No remote asset download, MIME sniff, URL availability, license or duration validation was performed against an AVAILABLE pilot asset because none is supplied as releasable pilot content. Negative fixtures are deliberately invalid and must never be treated as assets. Existing application assets/audio are legacy, outside the new release and not implicitly approved.

Future storage: quarantine upload by admin importer, verify allowed URL/domain and redirect policy without SSRF, download with size/time cap, sniff MIME/decoder, hash exact bytes, verify provenance/license, store immutable content-addressed object under release/asset revision. Private bucket for draft/restricted/user data with owner RLS; optional public approved media only when rights and revocation policy permit. Use short-lived authorized links for private content. No fabricated URLs or AVAILABLE flag on missing audio; missing listening assets block listening publish, not offline drafting. Original transcripts authored with missing audio remain CONTENT_DRAFT and private where assessment-sensitive.

Schema limitation: AVAILABLE mime_type is currently only a nonempty string; it is not an allowlisted MIME enum or a byte-signature check. Listening semantics verifies audio duration within 100 ms when AVAILABLE, but actual MIME/file existence is deferred. Dots should document importer MIME allowlists and add negative cases; a structurally valid MIME string must never count as media validation.
