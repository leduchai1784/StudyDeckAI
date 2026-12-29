# Writing Task 2: isolated operator acceptance checklist

**Default state: disabled.** This checklist is not approval to deploy an Edge
function, apply SQL, change a secret or Vercel setting, or submit an essay.
Local Task 2 completion and local draft review are separate from an AI practice
estimate. Android remains local-only in the current contract.

## 1. Before requesting a live QA window

- [ ] Pin exact main SHA, review the isolated package and manifest using
  `tool/package_writing_rubric_pilot.sh NEW_DIR`. Verify every SHA256SUMS
  entry and run Deno check/test plus the disposable reservation SQL regression.
  The package is **only** for `ai-writing-rubric-pilot`, never ordinary Tutor chat.
- [ ] Confirm the existing Supabase project and inspect whether the dedicated
  endpoint and exact pending reservation contract are deployed. No new project,
  OAuth redirect, credential disclosure, unrelated ACL or table change.
- [ ] Obtain explicit owner approval for the exact release, a dedicated QA
  account (no borrowed real learner identity), approved audience, expiry
  (at most 24 hours), model/tier/cost and data handling/retention. Verify
  `GEMINI_MODEL` identifier and provider API availability; the current isolated
  handler defaults to `gemini-3.5-flash-lite`, not proof of deployed model/tier.
  Do not retrieve or print `GEMINI_API_KEY`.
- [ ] Select only approved synthetic technical essays, exact current published
  RLS-visible text Task 2 prompt and private test dataset. No attachments,
  sample essays, real learner text, identifiers, or external source without
  authority. Follow the [private preflight](../tool/writing-rubric-preflight/README.md):
  freeze cases/digests, both word counts, exact rubric version, independent
  blinded human ratings if accuracy is studied, and current quota inventory.
  Minimum letter-containing words is max(250, source minimum), essay at most
  16,000 characters, prompt at most 4,000, no image.
- [ ] Inspect effective ACL for the isolated private release/audience/requests
  tables and the two RPC wrappers. Default off, only approved account and
  consented current learner; deny anonymous, another learner, stale/revoked
  permit, replay, unavailable source. Confirm no ordinary chat quota reused.
  Dedicated UTC limits: 2/account/day, 6/global/day, 1 request/minute/account.

## 2. Explicitly approved limited activation only

- [ ] Apply only the reviewed isolated contract if absent and owner authorizes
  this exact scope; inspect and test effective permissions before anything
  else. Keep release off on any mismatch. Configure finite
  `WRITING_RUBRIC_PILOT_UNTIL` matching the approved window and least-privilege
  QA audience; never expose the service for arbitrary accounts.
- [ ] The canonical Web build can include `ENABLE_WRITING_RUBRIC=true` only
  when an operator **explicitly** opts in and Vercel metadata matches the
  existing project/repository, production target, main and production domain.
  Leave it unset/false otherwise. This build flag alone is not an audience
  grant. No Preview or APK enablement, no automatic activation when merging.
- [ ] From the dedicated signed-in QA account, verify the **metadata-only**
  `writing_availability` capability on the exact revision. No essay/provider
  request yet. Check a non-allowlisted account is denied and default local
  review still works; short/invalid prompt and cancelled consent must not send
  anything. If any control fails, stop before a provider request.

## 3. First real provider acceptance (separate consent per essay)

- [ ] Obtain explicit per-case consent for the selected synthetic draft,
  exact prompt, configured Gemini recipient and cost. Start at most one
  controlled request, no automatic retry. The handler must reserve quota,
  revalidate the same permit and exact source before sending. No ordinary
  Chat endpoint, no attachment or unrelated history.
- [ ] Record exact main/Web SHA, function package hash, actual model/version,
  generic case ID and latency/status (no raw essay, credentials or account
  details in logs). Require exactly four distinct criterion rows (Task
  Response, Coherence & Cohesion, Lexical Resource, Grammatical Range &
  Accuracy), half-steps 1–9, each quote verbatim from that draft, bounded
  feedback and optional valid corrections. The deterministic equal-weight
  mean is only a **formative practice estimate**, not an official IELTS band.
- [ ] Verify timeout/invalid response/provider error gives no score, retains
  draft; account switch/expiry/revocation invalidates late results. Explicit
  retry only under remaining confirmed allowance with >60s spacing. Do not
  retry a paid/reserved request automatically.
- [ ] Keep local confirmation receipt and score separate; do not claim essay
  retention or model accuracy from a one/two-case smoke. Accuracy needs
  blinded reference labels and criterion MAE/agreement/evidence error analysis
  on eligible cases; no fabricated score or learner outcome.

## 4. Close the approved QA window

- [ ] Disable the isolated release/expire the permit and remove temporary
  audience after the approved window, turn explicit build opt-in false and
  verify QA capability off on the canonical Web revision. If specified by
  approved rollback, remove only the temporary dedicated endpoint. Preserve
  local learner history; do not touch normal AI Tutor or RAG settings.
- [ ] Report exact evidence and remaining limitations separately: fixture
  tests, signed-in metadata, real provider request (authorized synthetic only),
  model-quality evaluation, Android/device support. Do not infer deployment or
  production readiness from mocked numbers or a build flag.
