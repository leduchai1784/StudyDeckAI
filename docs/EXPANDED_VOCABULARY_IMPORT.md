# Expanded vocabulary import checkpoint — 2026-12-15

**Cloud import INTEGRATION_VERIFIED via authenticated Supabase CLI.** Owner explicitly authorized normalizing/importing `scratch/vocab_by_topic` and `scratch/vocab_cefr`. This bounded import does not authorize pending Phase 3 migrations, app activation, deployments, Git publication or phase acceptance.

## Completed Cloud import — 2026-12-15

`python -B tool/import_expanded_vocabulary.py --apply` exited **0**. Authenticated CLI linked to the single authorized project `sxrbxlsuuqidjrpgzxwb`; no additional ChatGPT connector was needed. Initial read-only snapshot/local comparison confirmed 2 missing courses / 23 missing lessons / 15,099 missing vocabulary with no conflicts.

| Catalog | Before | Added | Verified after |
|---|---:|---:|---:|
| courses | 5 | 2 | **7** |
| lessons | 72 | 23 | **95** |
| vocabulary | 861 | 15,099 | **15,960** |

Uploaded **217 atomic transactions in 51 acknowledged calls**, largest actual request **1,385,636 UTF-8 bytes**. **25/25 bounded verification calls PASS**: exact lesson payload hashes/identity, original-ID bindings, vocabulary projections, pending review and course identity; final full snapshot/local comparison additionally confirmed all expected rows and no unexpected rows inside the new namespaces. Every preexisting course/lesson/vocabulary row outside this import is unchanged in all columns. Aggregate hashes/counts for users, learner_onboarding, decks, flashcards, quiz_results and learning_logs match before/after; no learner rows were downloaded or written.

Actual receipts, before/after catalog snapshots, SQL requests and final `result.json` are in Git-ignored `scratch/expanded-vocab/cli-import/`. `receipts.json` records exact files, request hashes and byte sizes. These files are local evidence; no Cloud recovery/restore test is claimed. Local checks: transport **4 PASS** (27.473s), snapshot comparer **4 PASS**; CEFR normalizer `--check` PASS. Original source/plan hashes, numeric IDs, 19 topic + 4 CEFR lesson identities, missing fields, QA flags and attribution are preserved.

Both new releases remain **pending_review**, `app_ready=false`, `expert_approved=false`; existing RLS applies and is not private quarantine. No new app namespace hookup, migration/DDL/grants/RLS changes, deployment, learner writes, provider request, commit/push, linguistic approval or phase acceptance. The bounded import is verified; overall phase/DONE and app activation remain separate. Sections below preserve the earlier interruption/connection history and are superseded by this completion evidence.

## Historical CLI continuation — Cloud writes started

Owner requested using the Supabase CLI. CLI 2.79.0 supports `db query --linked --file`; existing authentication lists the single healthy StudyDeckAI project. Standard `supabase link --project-ref sxrbxlsuuqidjrpgzxwb` succeeded. No additional ChatGPT connection is required. Read-only Cloud count confirmed 5 courses / 72 lessons / 861 vocabulary.

`tool/import_expanded_vocabulary.py` downloaded a public catalog snapshot into ignored `scratch/expanded-vocab/cli-import/`, with aggregate-only learner hashes/counts. Local comparison found exactly **2 missing courses / 23 missing lessons / 15,099 missing vocabulary**, no identical/partial/conflicting new rows. Local comparison tests **4 PASS**; prior transport tests **4 PASS**.

Authorized `--apply` execution has begun: **217 transactions grouped into 51 bounded CLI calls**, each at most approximately 1.4 MB. Receipts are written after each acknowledged group in `cli-import/receipts.json` with exact file names, SQL hashes and bytes. At least two groups have been acknowledged; read current receipts before continuing after any interruption. Do not treat this checkpoint's interim count as completion. The script will perform 25 bounded verification calls, download the final catalog, compare every desired projection and every preexisting catalog row outside this import, and compare aggregate learner hashes/counts. Only a successful `cli-import/result.json` establishes final Cloud verification. No automatic retry after uncertain CLI failure; take a new snapshot and compare before replay.

## Earlier continuation — bounded transport verified, connection unavailable

Owner requested continuation and suggested smaller upload requests, then downloading a catalog snapshot for local comparison before uploading only missing data. Raw sources and normalized data already exist locally. No fresh Cloud snapshot was downloaded in this continuation: Supabase tools are absent, plugin discovery reports the connection is not installed/connected in this session, and browser inventory failed with host unavailable/native timeout. Connection requested through the available integration flow; no credentials collected. Earlier connection claims below describe the previous session only.

`tool/prepare_expanded_transport.py` validates both original plan/normalized/SQL hashes before preparing `scratch/expanded-vocab/transport-v2/manifest.json`. **217 ordered atomic requests, largest 1,298,098 bytes**, plus **25 separate read-only verification requests**. Execute only files named by this new manifest, in order; do not glob the directory or send old 5–8 MB bundles. Old plans, SQL, normalized data and raw sources are unchanged.

Oversized metadata uses UTF-8-safe content chunks. Only pinned new deterministic lesson IDs under the exact pending-review course can receive guarded prefix appends. Each transaction locks the namespace, checks identity/review state and exact prior/future prefix hashes, and checks the resulting hash. Out-of-order/conflicting/manual content is rejected. Replays preserve completed payloads. Original 19+4 lessons, final content hashes and vocabulary bindings remain unchanged. During upload, an incomplete new lesson contains a partial text payload; it must not be activated in the app. Existing RLS still applies; pending review is not private quarantine.

Actual local checks:

- `python -B tool/test_expanded_transport.py`: **4 PASS, 27.473 seconds**, exit 0. Disposable PostgreSQL/PGlite import and full replay of both real datasets, all 25 verification requests true, preserved preexisting catalog rows and synthetic learner history. Also tested partial/out-of-order replay, changed content/title/review/course conflicts, UTF-8 boundaries and schema without review columns. Fixture counts 3 courses / 24 lessons / 15,100 vocabulary include one synthetic old row, not Cloud observations.
- `python -B tool/normalize_cefr_vocabulary.py --check`: **PASS**, 7,801 records, original normalized SHA256 `4a72ccb3c475d4ce89890794aa0cf10de3edcf08e8f9ea8f81bc5a82706dc0c5` unchanged.
- Earlier full run timed out at 240 seconds; a diagnostic rerun completed import/replay but was stopped after stalling in old CEFR verification. Replaced the expensive two-JSON-array join with materialized word projection and ordered binding aggregation, issuing one verification request per lesson plus course/inventory checks. Final results above apply to this revised verifier. Original verification files remain untouched.

Next steps after connection is available: verify project `sxrbxlsuuqidjrpgzxwb`, fetch a fresh catalog snapshot once and aggregate-only learner counts/hashes, compare the catalog locally against the pinned plans, then execute only missing batches in manifest order. Exact existing rows can be skipped; conflicting rows stop the import. After an uncertain response, inspect the affected lesson/batch before replay. Require every new verification flag true and unchanged old-catalog/learner hashes before reporting Cloud success. Prior baseline hashes below are historical comparison evidence, not a fresh snapshot or restorable backup. No migration, learner writes, provider calls, app hookup, commit/push or phase acceptance occurred.

## Historical resume point — previous SQL connection verified, before first write

Owner requested saving progress after observing low remaining usage. Stop here; do not resume import until requested. The earlier disconnected transport section below is historical: **direct `mcp__codex_apps__supabase_execute_sql` now works**, project `sxrbxlsuuqidjrpgzxwb`. No browser is required. No credentials need to be collected or connection repeated.

Fresh direct SQL preflight: **5 courses / 72 lessons / 861 vocabulary; 2 users / 2 learner_onboarding; 0 decks / flashcards / learning_logs**. Existing catalog has no noninternal triggers on the three import tables. Original schema was read directly and matches existing importer projections; no review_status columns on those tables.

Baseline hashes from this completed SQL preflight (aggregate comparison evidence only, not a restorable backup):

| Data | MD5 aggregate |
|---|---|
| courses, ordered by id | d1c63c95b2ac43a6d8633b0570aa514a |
| lessons, ordered by id | 105b2ab2b0547976120fe9d531db17b0 |
| vocabulary, ordered by id | a4769ca736f2b292086c3958eb7104e9 |
| users, ordered by to_jsonb(row)::text | da5f3e3521a14504401981ebc356ce97 |
| learner_onboarding, ordered by to_jsonb(row)::text | ff8b646db37513dedbea1b277b6637ba |

**New concrete transport limit:** execute_sql rejects queries over about **2 MB**. The six existing upload bundles are 5–8 MB each, and individual metadata SQL reaches 4.585 MB TOPIC / 6.878 MB CEFR. **Do not send these oversized files directly or split SQL arbitrarily.** Original plans and raw datasets remain intact. Need a reviewed/tested transport for oversized metadata before first Cloud write. A possible approach considered but **NOT implemented/tested/approved as an exact package** was guarded incremental upload of only the new deterministic lesson rows, preserving the final exact content hash and original 19+4 lesson identities; any additional UPDATE transport must reject old/manual/conflicting content. No such staging UPDATE, new table/function/schema, lesson splitting or Cloud mutation has occurred.

Next authorized continuation: inspect current instructions/status, confirm fresh Cloud baseline, prepare/test a <=2 MB-per-call transport without changing original datasets/lesson identities or applying Phase 3 migrations, review actual query scope, import and verify both plans plus old-data hashes/learner data. Update this checkpoint with actual receipts. Do not claim upload completion from the existing local tests.

## Prepared inventory

| Source | Original groups | Records |
|---|---:|---:|
| vocab_by_topic | 19 topics | 7,298 |
| vocab_cefr | A1–B2, 4 levels | 7,801 |

The 5,536 enriched CEFR records are a subset of 7,801. The other 2,265 retain missing definitions/examples/IPA. Missing translations stay empty. Original IDs, raw input files, both IPA variants, source information and quality flags are preserved. Structural normalization is not expert linguistic approval; known mismatched examples remain flagged.

Shared compiler: `tool/prepare_expanded_vocabulary.py`; CEFR normalizer: `tool/normalize_cefr_vocabulary.py`. Topic agent reports 17 passing checks, including local PostgreSQL/PGlite import/replay/preservation. Independent CEFR agent reports 23 passing structural/importer checks; root reran normalizer `--check` successfully on the final candidate. These are local results, not Cloud acceptance. The earlier independent review's input/output overwrite finding is resolved by `cefr-import-normalized.json` and the CLI path-equality guard, as recorded in the final topic handoff.

Word Atlas attribution is CC BY 4.0. Root checked the [CEFR-J source use notice](https://cefr-j.org/download_eng.html), which permits research/commercial use with acknowledgement; the proposed payload retains the Version 1.6 / Yukio Tono / TUFS citation. This does not certify individual word/example/translation quality.

## Proposed storage and visibility

Existing `public.courses`, `public.lessons`, `public.vocabulary`, separate namespaces `studydeck.catalog.v1.expanded_topic` and `studydeck.catalog.v1.expanded_cefr`. Deterministic UUID mappings retain source numeric IDs in complete lesson JSON. Plans contain 103 topic and 84 CEFR resumable INSERT-only transactions; no existing rows are overwritten, no DDL/grants/RLS changes or learner writes.

Release state remains `pending_review`, app_ready/expert_approved false. Current Cloud policies allow public SELECT on courses/lessons and system vocabulary: **pending_review is metadata, not private quarantine**. Current Flutter does not load these new namespaces. No app hookup is part of this checkpoint.

## Cloud evidence and concrete blocker

Read-only SQL Dashboard preflight and a fresh public Data API count after failed UI loading both confirm project `sxrbxlsuuqidjrpgzxwb`: **5 courses / 72 lessons / 861 vocabulary / 1 eduwords**; only the four old catalog namespaces exist. No Run action was performed for any import SQL. Large-text entry first failed with an invalid-UTF-8 native pipe error; a paste attempt timed out, and subsequent native access reported pipe unavailable. Existing Cloud content counts are unchanged. A Supabase connection was found but is **not connected** in this session; connection requested, no credentials collected or access changes made.

Preflight aggregate hashes and learner counts are in ignored `scratch/expanded-vocab/cloud-preflight-ui.txt`; no learner records were fetched. These aggregate hashes are comparison evidence, not a full backup or Cloud recovery test. Existing local raw inputs remain intact.

## Historical bundle instructions — superseded by transport-v2 above

1. Confirm a working authorized Supabase connection and target project. Check fresh counts and schema before writing.
2. Verify `scratch/expanded-vocab/upload/manifest.json` hashes, then execute complete bundles `01.sql` through `06.sql` in manifest order. Each contains complete independently committed transactions; after any uncertain response inspect state and replay the same batch safely, never blindly update conflicting content.
3. Run `scratch/expanded-vocab/sql/topic-verify.sql` and `cefr-verify.sql`; require every `*_ok` true, compare old catalog hashes excluding new course IDs and learner counts against preflight.
4. If complete and no concurrent writes, expect **7 courses / 95 lessons / 15,960 vocabulary**, including 15,099 new records. Report actual observed results; do not substitute expectations for verification.

Do not glob the SQL directory: stale/peer artifacts can coexist. SQL payloads and raw datasets remain ignored local files; no secrets/backups are to be committed. No migration/app/DONE claim follows from importing pending-review content.
