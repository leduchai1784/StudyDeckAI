# Speaking typed-answer formative review: isolated, default-off

The normal Speaking screen does not call this contract. It supports learner
self-review independently. This package and the Dart
`SpeakingTypedReviewPilot.fixture` constitute a proposed **typed text only**
review boundary. No production listener, endpoint, capability flag, real
credential, account grant, data write or live network transport is included.
The fixture consent string cannot authorize network transmission.

## Exact contract

Only an authenticated, approved, unexpired fixture grant bound to the same
owner and generation may prepare an attempt. The request contains a canonical
text snapshot, prompt ID/part, newly generated request ID, SHA-256 of exact text,
consent and version. It never contains a microphone recording, path, actual
account ID, catalogue question text or sample answer. The only accepted prompt
is looked up independently by the host's reviewed catalogue. Part 2 requires
its actual cue points. Inadequate text (fewer than eight A–Z word tokens or
under 24 characters) is unassessed; no missing answer is filled from a sample.
Durable replay and quota reservation is required before provider dispatch.
Every async boundary rechecks the exact owner, grant, generation, model, expiry
and consent. A cancelled request cannot release a response.

The candidate provider boundary is the same Gemini text `generateContent`
protocol used in ordinary StudyDeck AI chat, but a separate injected adapter
and exact explicitly approved model/key are required. It does not select a live
fetcher, read environment secrets or invoke ordinary chat. Tests inject a
synthetic fetcher and key; Deno denies network and environment access.
The model prompt requests only four formative criteria about the **typed
answer**: relevance, organization, vocabulary, and grammar. Each requires a
bounded verbatim answer excerpt, specific feedback, and an integer 0–2
formative score. Every excerpt must occur exactly in the submitted text and
all criteria and bindings must match. A separate calibrated corroborator must
judge the criterion, evidence and score against the actual approved question
and typed answer before returning anything. Schema/quote matching alone is
not that corroboration. No audio, fluency, pronunciation, spoken proficiency,
official IELTS band or automatic learning progress is inferred. The Dart
debug fixture derives a simple /8 indicator only after four valid rows.

## Real release prerequisites (not done by this package)

1. Approve a dedicated synthetic QA owner/account, exact permitted model,
   bounded validity and quota; review actual provider capability and cost.
2. Establish a distinct authenticated endpoint, live capability check and
   truthful per-attempt upload disclosure/consent version. Bind consent to
   owner/generation, prompt ID and immutable text digest. Do not reuse
   fixture consent or ordinary chat.
3. Use the reviewed source-approved speaking catalogue resolver with verified
   question/cue identities, atomic durable request/digest replay and
   global/owner rate-limit transaction, revocation and deletion/retention
   policy. No raw answer or account ID in provider logs.
4. Implement and independently calibrate criterion corroboration on authorized
   labelled responses. Include irrelevant, very short, copied, mixed-language,
   prompt-injection, malformed and ambiguous examples. Report actual agreement,
   rejection, latency and repeatability; no model/human equivalence is assumed.
5. Inspect the exact enabled application revision and real dedicated test
   account, verify disclosure/rejection/revocation, and only then decide whether
   to connect the UI. Native audio and actual speaking are a different problem;
   follow the existing shadowing audio contract for real signal evidence.

The tests in this directory establish contract behavior and synthetic provider
envelope handling only. They do not establish production deployment, true
model generation, calibrated assessment, or real user outcomes.
