# Shadowing read-aloud contract

This directory provides an offline, default-off function for the #138 debug fixture.
There is no route, deployment entry point, client wiring, model adapter or persistent state.
The synthetic input in the tests is deliberately **not playable audio**. The passing
example demonstrates dependency order and response shape only.

## Local boundary

Call `createSpeakingHandler(dependencies)(utf8JsonBytes, abortSignal)`.
The fixture supplies exactly `version`, `promptId`, `requestId` (32 lowercase hex),
`digest` (SHA-256), `mime` (audio/m4a), canonical base64 `audio`, `consent: true`
and `consentVersion` (local-fixture-v1). The only accepted reference is
`shd_ht_1` from SpeakingShadowingData at 4e2a82e6697f1b5352cdeebafe910c71d6292f64.
This intentionally narrow snapshot needs release/version review before expansion.
No user-supplied prompt text, duration, identity or transcript is accepted.

The input cap is 2,796,204 base64 characters plus 1,024 envelope bytes.
Decoded file size is at most 2 MiB. A trusted decoder must enforce limits while
decoding, attest to the same digest, and reject incomplete, encrypted, multitrack,
unusable or silent input. The accepted profile is mono/stereo M4A with AAC-LC,
1.5–30 seconds, up to 5,760,000 PCM bytes (30 s at 48 kHz stereo 16-bit).
Apply stream caps before buffering at any future ingress and model adapter.
The response cap is 16 KiB. The overall cancellation signal expires after 12 seconds.
Adapters must respect it and enforce their own CPU, memory and wall-clock limits.

A successful fixture returns the eight #138 fields. Fidelity, clarity, rhythm and
stress each require a permitted signal and finding, an exact whole span in the
reference and transcript, and integer times within the independently decoded clip.
Independent corroboration must accept all four observations. Invalid audio,
absent evidence and exceptions return an unassessed body at 200 so #138 cannot
render a review. Quota returns 429 and unavailable or replay returns 403.
No retry, text fallback, band, free-form feedback, log or progress write occurs.

The grant must have more than zero and at most 24 hours remaining at entry
and every subsequent check. A changed expiry invalidates the active attempt.

## Unimplemented trust boundaries

- A host must authenticate the current owner, track changes via a session/grant
  generation, and enforce short-lived audience approval, expiry in epoch ms,
  exact permitted model and revocation. Bind the live consent lookup to the
  frozen attempt including owner, generation, request ID, digest, model, version
  and prompt. Cancel in-flight work on revocation. Local fixture consent can
  never authorize a network upload. A real release requires separate disclosure,
  permission, retention and deletion rules.
- An external store must atomically revalidate authorization, reject either
  previously used (owner, request ID) or (owner, digest), and enforce both owner
  and global quotas in one transaction with a specified retention window.
  Keep reservations consumed after errors or cancellation. The Sets in one test
  simulate decisions only. Cross-process safety and durability are untested.
- Real decoding, speech detection, model capability verification, audio review
  and acoustic corroboration are absent. A valid schema cannot establish timing,
  truth, pronunciation quality or calibration. Require independent human review
  on authorized device samples, including noise and silence, and measure errors,
  repeatability and latency before any live decision. No learner data was used.

## Local verification

From this directory with Deno 2.5.6 cached, both files passed lint and typecheck.
The offline suite passed 18 tests, 0 failed, with network and environment denied.

```sh
npm exec --offline --package=deno@2.5.6 -- deno fmt --check *.ts
npm exec --offline --package=deno@2.5.6 -- deno lint *.ts
npm exec --offline --package=deno@2.5.6 -- deno check --no-remote *.ts
npm exec --offline --package=deno@2.5.6 -- deno test --no-remote --deny-net --deny-env handler_test.ts
```
