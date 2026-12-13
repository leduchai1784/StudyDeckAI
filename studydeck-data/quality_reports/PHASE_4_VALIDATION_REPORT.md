# Phase 4 validation, offline only

Pinned `dataset` root commit `0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951`; Codex input `95df4885f54049ffdbb11f3247a286bcd20cf038`. Python 3.12.16, jsonschema 4.26.0, referencing 0.37.0, attrs 26.1.0, rpds-py 2026.6.3, jsonschema-specifications 2025.9.1, tzdata 2026.6. See [machine report](PHASE_4_VALIDATION_REPORT.json) for independent counts, commands and statuses.

| Check | Outcome |
|---|---|
| Pinned baseline before changes: main dataset CLI and original unit methods | PASS 102/102 and 5/5; 16.501s / 20.718s wall |
| `python -B -X utf8 validators/validate_dataset.py` | PASS 102/102, schema count 68, manifest + baseline graph/IDs, 19.731s recorded |
| `python -B -X utf8 -m unittest discover -s tests -v` | PASS 6/6 methods (5 unchanged plus 18 RAG negative subtests in a new method), 22.375s recorded |
| `python -B -X utf8 validators/validate_pilot.py` | PASS 21 pilot payload/sidecar hashes and cross-file references, 4.706s recorded |
| `python -B -X utf8 agent/proposals/1.1.0/validate_agent_proposals.py agent/proposals/1.1.0/source schemas/agent` | PASS 8/8 original fixtures, 0.327s recorded; closed nine v1 variants unchanged |
| Scope, IDs, relation integrity, assessment display, source/license metadata and evaluation split | PASS bounded technical checks; no pilot IDs added to curriculum or graph; 20 registry records, 41 historical mapping rows preserved |
| Canonical Python hashes | PASS 11 record vectors and 3 original-byte vectors from Codex; no native serializer equivalence claim |
| Changed-file secret/domain scan | PASS 0 findings with bounded patterns. No third-party corpus or credentials were added |
| Windows runtime | SKIPPED; README enables UTF-8 and pinned Windows tzdata. No runtime pass claimed |
| Media availability/decoder/MIME, expert approvals and downstream license | BLOCKED: nothing produced for 3 listening assets, no human approval evidence or serving license |
| Staging, GoTrue/REST/RPC/Storage, DB import, actual AI quality/operations | BLOCKED or SKIPPED; no authority or runtime scope for those checks |

The pinned validator reproduced the three defects by accepting the untouched, hash-valid probes. They are rejected by the upstream-patch path for the intended semantic causes; 15 additional negative variants are verified without structural/checksum noise. Development checks surfaced test setup gaps (missing review metadata in intentionally malformed ACTIVE fixture, probe citations without metadata) and repeated practice form labels across dialogues. Tests now construct valid synthetic envelopes and preserve checksum assertions; labels distinguish dialogue context. No lowered baseline constraints or deleted tests.

No media, scoring, integration or human-verified learning quality is inferred from a technical PASS. Payload hashes cover exact bytes; the root manifest and historical exclusions are documented separately.
