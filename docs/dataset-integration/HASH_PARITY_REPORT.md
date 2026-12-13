# SHA-256 parity measurement

Python 3.11.9 canonicalization remains unchanged: remove metadata.checksum only; json.dumps ensure_ascii=False, sort_keys=True, separators comma/colon, allow_nan=False; UTF-8 encode, SHA-256. No Unicode normalization for record/file hashes. [Vectors](evidence/phase3_6/hash-vectors.json), [generator](../../tool/hash_parity_vectors.py).

11 record vectors cover Vietnamese UTF-8, object key ordering/nesting, null/bool, int 1 versus float 1.0, negative zero, decimal 0.5, small/large exponent, composed/decomposed accents and control/emoji characters. Three raw byte vectors cover UTF-8 CRLF, UTF-8 BOM and binary asset-like bytes (synthetic test data, not publishable media).

| Check | Result |
|---|---|
| Dart SHA-256 of Python canonical bytes | PASS 11/11 |
| PostgreSQL SHA-256 of Python canonical bytes | PASS 11/11 |
| Raw file/asset bytes, Dart and PostgreSQL | PASS 3/3 each |
| Native Dart sorted JSON versus Python | **2 mismatches / 11**: exponent formatting and large float notation |
| Native PostgreSQL recursive sorted jsonb versus Python | **3 mismatches / 11**: negative zero, small exponent, large exponent |

[Dart actual output](evidence/phase3_6/hash-dart.json), [PostgreSQL actual output](evidence/phase3_6/hash-postgres.json). Tests used installed crypto 3.0.8, now an explicit pinned dev dependency; no new runtime crypto package or checksum algorithm. PostgreSQL is PGlite 19.0, not the Cloud version.

Decision: byte-level SHA-256 parity **LOCAL_VERIFIED** (28/28 comparisons). Native cross-language JSON canonicalization **NOT_EQUIVALENT**, with five measured mismatches, not PASS. Hashing a supplied canonical string verifies bytes, not whether the sender canonicalized a different object correctly. Future importer must validate records and compute canonical bytes/hash using the trusted Python v1 implementation; Dart/SQL transport/store or independently hash those exact bytes. They must not recompute record hashes using jsonEncode/jsonb::text for dedup. No production hash utility is enabled by these measurement scripts.

Full independent arbitrary-JSON canonicalizer parity remains unresolved, not a missing-runtime blocker: all three runtimes were available and exercised. Version any future replacement and run shared golden vectors, including unsupported Unicode keys/number limits, before changing the contract. File checksum and asset checksum always use original bytes, never JSON/text normalization. No real pilot AVAILABLE media was provided; asset MIME/rights/availability publication verification remains BLOCKED, without fake URLs/audio.
