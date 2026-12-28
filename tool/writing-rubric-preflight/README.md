# Writing Task 2 — private batch preflight, no provider calls

Companion to the isolated Writing handler, not a new deployment or a grader.
Use it on the owner's **four approved synthetic technical essays** only, after
the owner supplies their private locator; never commit essays, prompt text,
private plans, keys, user details or human labels. Tests generate their own
short/repeated technical strings, not the owner's four essays or learner work.
There is no claim of correct linguistic grading.

## Prepare the exact code bundle (no deployment)

```sh
git rev-parse HEAD
bash tool/package_writing_rubric_pilot.sh NEW_DIR
(cd NEW_DIR/supabase/functions/ai-writing-rubric-pilot && sha256sum -c ../../../SHA256SUMS)
npm exec --yes --package=deno@2.5.6 -- deno check NEW_DIR/supabase/functions/ai-writing-rubric-pilot/index.ts
npm exec --yes --package=deno@2.5.6 -- deno test --no-remote --deny-net --deny-env tool/writing-rubric-isolated/handler_test.ts
```
Check pending reservation SQL in **disposable PGlite** via
`node tool/test_writing_rubric_reservation.mjs` per existing Writing CI.
Package only the isolated function; do not apply pending SQL, deploy or change
secrets here. Keep the exact SHA, bundle checksums, test evidence and rollback
steps. Writing AI is Web-only, canonical HTTPS + compile/capability gate; APK
can exercise local review but not Writing AI.

## Private inputs

Both JSON files use closed field sets. Prepare them **privately**, never put
them under Git. No user IDs, credentials, raw transcripts, uploaded documents,
provider keys or human rubric scores in these files.

- Batch: `schema: writing-rubric-private-batch-v1`, `mode: approved_synthetic_private`
  (technical tests use `technical_fixture`), `rubric_version: studydeck-writing-task2-v1`,
  `cases`: exactly four rows with unique generic `case_id` (case-NNN),
  `prompt_id`, exact pinned `prompt_text`, `essay`, `consent_scenario`
  (`would_confirm` or `would_cancel`, **not a real upload consent**),
  `expected` (`eligible`, `short`, `cancelled`, `prompt_unavailable`, or
  `oversize`). User-authored or synthetic source must have confirmed rights;
  this utility cannot prove it. Use only the approved synthetic evaluation
  batch in the initial smoke.
- Catalog pin: `schema: writing-rubric-prompt-pin-v1`, same `mode`,
  `catalog_sha256`, `release_sha256` (lowercase SHA-256 of approved snapshot
  and exact release metadata), `prompts`: 1–50 rows with `prompt_id`,
  `prompt_sha256` (SHA-256 of exact UTF-8 prompt text, without trimming or
  additional newline), `task_type` (task1/task2), integer `min_words`,
  boolean `has_image`. These are operator-provided pins, **not** proof of live
  RLS visibility, release, rights or eligibility. Recheck exact approved live
  prompt through the existing owner/QA preflight before any authorized call.

Run (inside this directory with Python stdlib):
```sh
python3 -m unittest -v test_prepare.py
python3 prepare.py /private/batch.json /private/catalog-pin.json \
  --revision EXACT_GIT_SHA --as-of-utc YYYY-MM-DDTHH:MM:SSZ
```
Unknown quota defaults to **hold all**. Only if an authorized operator has read
the remaining reservation counts, pass both `--account-remaining 0..2` and
`--global-remaining 0..6`. Output is a private inventory of case IDs, exact
digests, both the original whitespace wire `normalized_word_count` and the
letter-containing token `practice_word_count` used by the UI/server minimum,
estimated request size, eligible/no-call/held cases and
quota boundary. No raw inputs or scores are emitted; use private output only.
Exit 3 means declared case expectations did not match structural classification;
selection is empty. Exit 2 means invalid structure. Selection is never permission
to execute. Actual handler authorization is stronger than this local check.

## First real run (separate approval required)

The pending SQL uses UTC-day quota **2/account, 6/global**, and 1 reservation
per account per minute. A failed reserved attempt may consume quota. Next reset
is midnight UTC / 07:00 Vietnam. With four eligible essays and one approved QA
account, a first smoke can be at most two (or fewer if current allowance is
lower); keep the rest. Space requests by >60 seconds, use explicit consent for
each, no automatic retry and no parallel-account workaround. If all four essays
are positive, add no-call controls separately: <250 words, consent cancelled,
wrong/unreleased prompt, denied account. Do not call provider for controls.

Freeze the private four-case inventory and exact rubric version before outputs.
Two independent blinded human raters assess each eligible Task 2 draft; record
disagreement, adjudicate separately, and freeze labels before unblinding the
model. No reference scores are created by this script. Use the aggregate
evaluator (#152) only once reference and outcomes are checked; never use a
fixture or a rejected essay as a real score. A two-case smoke tests transport,
gates, failure handling and draft retention only, not rubric accuracy.

**Approval gate:** exact release/function package, private audience/auth,
consent, approved provider/model tier and cost, effective ACL/quota inspection,
data handling and retention, expiry, canonical Web flag/capability and rollback.
No endpoint activation or key access here. Signed-in QA should verify allowed,
non-pilot denied, local review still works, expiry, stale account, consent cancel,
valid four criteria with verbatim quotes, error/no score/draft preserved, and
explicit retry under quota. No official IELTS band or learner history result
from this tiny formative pilot; no Android AI claim.

### Metadata-only handoff (no raw corpus access)

If AAA supplies only private inventory hashes and word counts, **do not**
retrieve the corpus or invent prompt approval/reference scores. Use
`python3 prepare.py --metadata-only /private/inventory.json --revision EXACT_GIT_SHA --as-of-utc YYYY-MM-DDTHH:MM:SSZ`.
The closed schema is `writing-rubric-metadata-inventory-v1`, with
`inventory_sha256`, `private_manifest_sha256`, exactly four
`cases` (`case_alias`, `word_count`), `human_reference: not_provided`,
`provider_execution: not_authorized`. The tool reports only the observed
metadata and maps the declared order to generic case IDs. Hashes are caller
attestations, **not recomputed**; reported whitespace counts meeting >=250 are not proof
of an exact available prompt or eligible essay. It holds all four, does not
propose a call without input validation, and leaves references and eligibility
unknown. A conditional ceiling of two is not a quota check or authorization.
Do not commit the private inventory or plan.
