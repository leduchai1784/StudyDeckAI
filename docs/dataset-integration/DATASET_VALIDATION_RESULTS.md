# Dataset validation

Pinned dataset `0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951`; Python 3.11.9. Venv at `scratch/schema-review-venv`, outside dataset. README read before execution. No validator/fixture/schema changes. No `--skip-manifest`. `-B` prevents bytecode writes; dataset Git status remained clean.

Commands from dataset root (replace `$reviewPython` with absolute review venv executable):

```powershell
& $reviewPython -B -X utf8 validators/validate_dataset.py
& $reviewPython -B -X utf8 -m unittest discover -s tests -v
```

Direct requirements: jsonschema 4.26.0, referencing 0.37.0. Windows supplement tzdata 2026.6. Full transitive versions and execution timings: [environment](evidence/python-environment.json), [executions](evidence/executions.json). Installation initially failed under sandbox socket restrictions; approved escalated venv installation succeeded. No global dependency modification.

Initial documented-README-equivalent Windows run: 99/102 fixture PASS; three plan/create/update cases failed TIMEZONE. Unit suite ran 5 methods: 3 passed, one failed with 3 failing subtests, one errored cp1258 UnicodeDecodeError. Evidence retained in [initial validator](evidence/dataset-validator.json) and [initial unit output](evidence/dataset-unittest.txt). Root causes: Windows lacks an IANA database by default; test_manifest_tamper_fails uses locale-dependent Path.read_text/write_text on a temporary copy. Adding tzdata and UTF-8 mode, without changing tests, produced 102/102 fixtures (9.096 s), 5/5 units (10.862 s). [Final validator](evidence/validator-utf8-tzdata.txt), [final unit output](evidence/unittest-utf8-tzdata.txt). Dots must document/pin Windows support and explicit UTF-8 I/O; final pass does not erase initial portability failure.

Independent manifest audit recomputes raw byte SHA-256 without using Engine.manifest: 135 payload paths, 0 duplicate/missing/unlisted paths, 0 hash mismatches. 138 actual files include manifest and two generated validation reports excluded to avoid self-reference. Their hashes and Git tree are pinned separately: [evidence](evidence/independent-manifest.json). Manifest SHA-256 `b2d609defe007bb3e5abdc6212e2dcbe218d4b623ddaf5801abf8ae3af74b35b`.

Source Registry: 20 records: 7 APPROVED_SOURCE, 8 REFERENCE_ONLY, 1 RESTRICTED, 3 LICENSE_UNVERIFIED, 1 REJECTED. Original fixture source is registered by validator separately; it is not a 21st audited upstream source. Source approval is not per-asset redistribution approval. [research/SOURCE_REGISTRY.csv:1](../../scratch/worktrees/dataset/studydeck-data/research/SOURCE_REGISTRY.csv#L1).

Independent graph traversal, catalog review-state counts and SHA baseline checks agree with the upstream counts. All 350 outlines are DRAFT, not completed lessons. 12 profiles and 4 plans are synthetic. No publishable lesson corpus, real users, real audio library or AI-quality results are established by this release.

Additional reviewer probes reveal missing semantic checks despite nominal PASS: mismatched top-level RAG review_status versus metadata, content_version versus metadata/parent, and unknown singular topic are accepted in fixture mode. Recomputed valid checksum avoids testing only tamper detection. [Reproduction](contract_probes.py), [results](evidence/contract-probes.json). This is validation coverage debt, not a demonstrated production authorization bypass. Require fixes and negative fixtures from Dots before RAG integration.
