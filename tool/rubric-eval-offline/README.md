# Offline rubric benchmark report (Writing Task 2 / Shadowing)

This tool **never calls a model, decodes audio, opens a database, or grades a learner**.
It aggregates a frozen, independently validated outcome table. The checked-in
fixtures contain arithmetic labels only; zero real participants, zero real model
requests, no audio, prompts, essay, transcript, user ID or model accuracy result.
No synthetic score enters the app or learner history.

## Run locally

From this directory, with Python 3.12+ (stdlib only):
```sh
python -m unittest -v test_evaluate.py
python evaluate.py fixtures/writing.manifest.json fixtures/writing.run.json
python evaluate.py fixtures/shadowing.manifest.json fixtures/shadowing.run.json
```
The reports are explicitly labelled `fixture_arithmetic_only` and do not report
latency. A nonzero exit indicates invalid input; no partial result is produced.

## Inputs and report

- Manifest: schema, task, data class, reference kind, corpus SHA-256, exact
  rubric version, and frozen unique case IDs (`case-NNN`) with expected
  `assess` or `abstain` and reference labels (null for abstention).
  Use technical reference labels only in mock fixtures; real evaluation needs
  independent human adjudication. Hash the actual approved corpus externally;
  fixture corpus pins identify technical arithmetic only, not speech.
- Run: schema, canonical manifest SHA-256, execution type, model alias,
  model-build verification attestation and exactly one row per declared case.
  Each row has a status `assessed`, `unassessed`, `failure`, `invalid`, or
  `missing`; criteria and evidence-valid flag; provider-called boolean and
  optional actual provider latency in milliseconds. Explicitly list missing
  cases rather than dropping them. Field sets, case IDs, rubric version,
  labels, score range/half-step and hash are checked; duplicate JSON keys and
  extra fields are rejected. Successful **authorized-provider** rows require
  the caller to attest an actual provider call and validated evidence. The
  evaluator cannot itself verify consent, provider execution, human truth,
  speech, alignment, evidence validity or model version. Keep execution and
  authorization evidence in a separately approved private record.
- Writing: four Task 2 criterion half-step scores 1–9; MAE and agreement within
  0.5/1.0 are calculated only on valid assessed eligible cases, each with its
  denominator. Coverage is valid assessed / all expected assessable; failed,
  missing or unassessed results are not scored zero. Do not use this result
  as an official IELTS band.
- Shadowing: exact category agreement on fidelity, clarity, rhythm and stress
  (#138/#146). Not a free-response Speaking rubric; no lexical/grammar
  proficiency or numeric IELTS score. Audio observations must be corroborated
  by a separate trusted validation process **before** evidence-valid is set.
- Negative cases: correct no-call abstention / all expected abstain cases,
  plus negative provider calls and false assessments. Failure is not correct
  abstention. Report status counts by expected category, coverage, per-criterion
  sample count and optional nearest-rank p50/p95 on actual recorded provider
  latencies (including failed provider requests where measured). Mock runs
  cannot provide call or latency values. No report contains per-case rows or
  raw learner material; use only sanitized aliases in inputs.

## Before the first authorized real-provider benchmark

1. AAA/owner approves exact prompt/release and synthetic corpus, test account,
   provider model/tier/data handling, spending cap, expiry, retention and
   rollback. Never paste keys into files/logs. Freeze reference labels and
   evaluation protocol before seeing model predictions; do not relabel successes
   later. For prospective learners, obtain separate authorization and consent.
2. Writing: choose approved Task 2 text-only prompts and bounded synthetic
   essays (>=250 words) spanning different quality and deliberately invalid
   input. Two independent human assessors use the four criteria **without
   seeing model outputs**, then adjudicate disagreements; record per-criterion
   rater disagreement as a separate baseline. Separate any calibration set
   from held-out evaluation. For a first approved technical smoke, propose
   at most 2 eligible synthetic essays and 2 no-call negatives under the
   current 2-per-account/day, 1-minute reservation spacing and 6-global/day
   quota. This is a proposal, **not permission** or a statistically conclusive
   study. No quota bypass or automatic retry. Confirm #145 fail-closed
   pre/post gates and exact quote validation on actual response; local
   review remains available on failure. Task 1 is out of scope.
3. Shadowing: start with the pinned reference in isolated handler #146,
   only authorized recorded samples with actual M4A/AAC-LC decode, bounds,
   speech/non-silence and independently verified time-aligned evidence.
   Collect human criterion categories and evidence separately; include no-speech,
   corrupt/missing file and unsupported codec negatives, and multiple device/
   noise conditions before claiming coverage. Do not call existing chatbot
   gateway or infer pronunciation from text/transcript. Actual provider audio
   capability, trusted decoder/corroboration, atomic quota, per-attempt upload
   consent and approved audience are prerequisites, not present in this patch.
4. Only after authorization execute the approved frozen cases, keeping no-call
   negatives separate, no raw content or keys in evaluation report, record
   model alias/build (unverified if unavailable), exact digest, status, criterion
   values and validated evidence outcome. Report all failures, coverage and
   denominators; do not retry only failed cases to improve metrics. Agree
   acceptance thresholds with owner/human specialists before judging; the
   utility imposes no invented model-quality threshold. Fixture agreement does
   not demonstrate reliability; no real model or human benchmark has run here.
