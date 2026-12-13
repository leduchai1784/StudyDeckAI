# Import pipeline — design, no importer deployed

Dataset GitHub → pinned release fetch → manifest verification → schema/semantic validation → normalization → typed ID mapping → read-only dry run → authorized isolated staging transaction → verification → owner approval → publish in later phase. Never merge orphan branches.

| Mode | Behavior / authority |
|---|---|
| Validate Only | Read pinned files, no DB writes; current review scripts implement validation/inventory only |
| Dry Run | Read authorized target snapshot and calculate INSERT/UPDATE/SKIP/CONFLICT/REJECTED per typed identity/version/hash; no DB writes. Full importer dry-run not implemented |
| Staging Import | Separate explicit environment/credentials/approval, transactionally persist eligible reviewed import; blocked here |
| Production Publish | Action-specific owner approval in later phase; NO GO here |

Pin repository URL, dataset branch, full commit, manifest byte hash, schema/dataset/curriculum/registry versions and importer version. Fetch in detached worktree/clone after checking path; require clean pinned tree. Recompute listed file hashes, exact inventory plus documented exclusions, verify baseline hashes and local $ref registry. A checksum proves integrity, not trusted authorship/license. Do not load arbitrary schema URLs or execute unreviewed scripts from a moving branch.

Validate UTF-8/duplicate JSON keys/finite numbers/required fields/closed enums; resolve all typed references across the release (not fixtures independently), hard graph DAG and parent course/unit consistency. Require content license and reviewed evidence per record/field/asset and permitted surface, current revocation state. Reject fixtures/synthetic profiles as production content. No automatic approval of ORIGINAL_HUMAN/AI_ASSISTED. Gate ready body/assets and immutable private scoring split.

Normalize only documented adapter fields (locale projection, explicit enums, units); do not mutate IDs, raw checksum inputs or curriculum files. Resolve mapping before writes. Dry-run categories: no identity→INSERT; same version+hash→SKIP; newer permitted content version→UPDATE same key; same version+different hash/ambiguous existing target/downgrade→CONFLICT; invalid refs/license/readiness/private split→REJECTED. Empty publishable set is a valid report, never forced successful import.

Future transaction: lock release/import run; recheck target snapshot/version and all constraints; insert referenced identities/content in topological order; record import_run and per-record before/after hashes with safe error codes; commit only if count/FK/private-key/review gates pass. Large releases may stage immutable revisions in batches but atomically switch published release pointer only after full verification. No partial public exposure, no progress/user tables in mutation allowlist. Concurrency requires actual PostgreSQL tests, not SQLite prototype.

Incremental update uses manifest diff + content_version/hash with tombstones. Rollback uses transactional failure or switches to previously authorized revisions while preserving identity/user evidence; never drops user data, force-resets Git or resurrects revoked license content. Preserve old immutable assets until retention decision. Logs contain run/commit/path/entity IDs/counts/hash/error code only, no user answers, keys, tokens or raw private payloads. Error report separates dataset errors, target conflicts, infrastructure failures and security denials.

Verification tests: first/repeat/version import, FK/sequence/type conflicts, same-version hash drift, concurrent duplicate, failed halfway rollback, withdrawn release, no user-row diff, no premature public answers, exact source/license/citation lineage, manifest tamper. [Identity prototype](evidence/contract-probes.json) proves eight narrow invariants only. Staging and production import are blocked; no synthetic report counts represented as actual DB dry run.
