# Gemini read-aloud review adapter (not deployed)

The existing `tool/speaking-rubric-isolated` handler already requires an
authorised grant, exact recording digest, real trusted decoded media, speech,
model audio capability, atomic reservation, and independent acoustic evidence
corroboration. Previously it had no candidate model transport. This module
implements a narrowly scoped `Dependencies.review` adapter for the known
read-aloud contract. The approved model, key, and transport must be injected
explicitly; no environment or network default, live host, or learner data
is included.

The design uses the existing application's Gemini generateContent protocol;
[Google's audio guide](https://ai.google.dev/gemini-api/docs/generate-content/audio)
documents audio transcription and timestamps and supported M4A media.
This is a candidate transport, not evidence that the currently deployed model
accepts the actual format or can assess the four read-aloud dimensions.
The request sends bounded M4A bytes inline, avoiding a separate persistent
Files API upload; model and digest are rechecked, redirects fail closed and
response bytes are capped. No text-only fallback or scoring band is allowed.
The existing handler still independently verifies all returned observations
and refuses the entire result without corroboration.

## Results and remaining boundaries

All tests use a synthetic byte string (not speech), mocked decoder and
corroborator, fake key and fake HTTP transport. Deno denies network and
environment access. Model responses from the fixture have no acoustic validity.
Local fixture consent cannot authorize any real network upload. Live use still
requires a reviewed new consent/retention policy, authenticated capability and
quota, exact verified provider audio support, a trusted actual decoder/VAD,
and independently calibrated acoustic review with authorized audio clips. The
adapter alone is not production readiness or a validated IELTS scoring model.
