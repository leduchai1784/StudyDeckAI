# Gemini read-aloud review adapter (not deployed)

The existing `tool/speaking-rubric-isolated` handler already requires an
authorised grant, exact recording digest, real trusted decoded media, speech,
model audio capability, atomic reservation, and independent acoustic evidence
corroboration. Previously it had no candidate model transport. This module
implements a narrowly scoped `Dependencies.review` adapter for the known
read-aloud contract. The default-off handler remains isolated. The approved
request model, separately approved reported model version, key, and transport
must all be injected explicitly. The adapter has no environment or network default.

The design uses the existing application's Gemini generateContent protocol;
[Google's audio guide](https://ai.google.dev/gemini-api/docs/generate-content/audio)
documents audio transcription and timestamps and supported M4A media.
This is a candidate transport, not evidence that the currently deployed model
accepts the actual format or can assess the four read-aloud dimensions.
The request sends bounded M4A bytes inline, avoiding a separate persistent
Files API upload. The clip model must match `approvedModel`, which sets the
`generateContent` URL. The bounded JSON response must carry a top-level
[`modelVersion`](https://ai.google.dev/api/generate-content) that exactly matches
the separately configured `approvedReportedModelVersion`. Missing, malformed,
or different versions stop the handler before candidate feedback is read or sent
for acoustic corroboration. A provider version change requires separate approval
and a configuration update. The adapter performs no normalization, callable
substitution, or fallback. Reported model metadata establishes what the provider
reported for the response. It does not establish acoustic assessment quality.
The adapter rechecks the clip digest and rejects redirects. No text-only fallback
or scoring band is allowed.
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
