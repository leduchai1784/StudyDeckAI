import { createSpeakingHandler, type Dependencies } from "../speaking-rubric-isolated/handler.ts";
import { createGeminiShadowingReviewer } from "./provider.ts";

const fixtureModel = "gemini-fixture";
const fixtureModelVersion = "gemini-fixture-revision-001";
const fixtureRaw = "synthetic bytes - never genuine speech";
const fixtureAudio = new TextEncoder().encode(fixtureRaw);
const fixtureDigest = [...new Uint8Array(await crypto.subtle.digest("SHA-256", fixtureAudio))]
  .map((v) => v.toString(16).padStart(2, "0")).join("");
const fixtureBinding = {
  version: "shadowing-read-aloud-v1", promptId: "shd_ht_1",
  requestId: "b".repeat(32), digest: fixtureDigest,
};
const fixtureReference = "I was born and raised in a bustling coastal city that never seems to sleep.";
const fixtureBody = new TextEncoder().encode(JSON.stringify({
  ...fixtureBinding, audio: btoa(fixtureRaw), mime: "audio/m4a",
  consent: true, consentVersion: "local-fixture-v1",
}));
const fixtureClip = {
  ...fixtureBinding, model: fixtureModel, audio: fixtureAudio,
  reference: fixtureReference, durationMs: 2000,
};
function eq(actual: unknown, expected: unknown) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) throw Error("assertion failed");
}
const observation = (signal: string, finding: string) => ({
  signal, finding, startMs: 100, endMs: 900, excerpt: "born and raised",
});
const feedback = () => ({
  ...fixtureBinding, modality: "audio", speech: true,
  transcript: "I was born and raised",
  observations: {
    fidelity: observation("alignment", "aligned"),
    clarity: observation("articulation", "clear"),
    rhythm: observation("pause", "joined"),
    stress: observation("pitch", "fall"),
  },
});
function envelope(
  value: unknown,
  finishReason = "STOP",
  metadata: { modelVersion?: unknown } = { modelVersion: fixtureModelVersion },
) {
  return new Response(JSON.stringify({
    ...metadata,
    candidates: [{ finishReason, content: { parts: [{ text: JSON.stringify(value) }] } }],
  }));
}
function harness(fetcher: typeof fetch) {
  let verified = true;
  let corroborated = 0;
  const grant = {
    owner: "fixture-owner", generation: "fixture-generation", approved: true,
    authenticated: true, enabled: true, expiresAt: Date.now() + 60000,
    model: fixtureModel,
  };
  const deps: Dependencies = {
    enabled: true, current: () => grant, consented: () => true,
    decode: () => Promise.resolve({
      digest: fixtureDigest, container: "M4A", codec: "AAC-LC", tracks: 1,
      channels: 1, encrypted: false, complete: true, durationMs: 2000,
      pcmBytes: 64000, speech: true, nonSilent: true, usable: true,
    }),
    supportsAudio: () => Promise.resolve(true),
    reserve: () => Promise.resolve("reserved"),
    review: createGeminiShadowingReviewer({
      approvedModel: fixtureModel, approvedReportedModelVersion: fixtureModelVersion,
      apiKey: "not-a-real-key", fetcher,
    }),
    corroborate: () => {
      corroborated++;
      return Promise.resolve(verified);
    },
  };
  return {
    deps, grant, disableConfirmation: () => { verified = false; },
    count: () => corroborated,
    send: () => createSpeakingHandler(deps)(fixtureBody, new AbortController().signal),
  };
}
Deno.test("exact actual audio bytes and bounded metadata sent only after trusted gates", async () => {
  let sent = 0;
  const h = harness(((_url: string | URL | Request, init?: RequestInit) => {
    sent++;
    eq(String(_url), "https://generativelanguage.googleapis.com/v1beta/models/gemini-fixture:generateContent");
    eq(init?.redirect, "error");
    const body = JSON.parse(String(init?.body));
    const parts = body.contents[0].parts;
    eq(parts.length, 2);
    eq(JSON.parse(parts[0].text), {
      version: fixtureBinding.version, requestId: fixtureBinding.requestId,
      promptId: fixtureBinding.promptId, digest: fixtureDigest,
      reference: fixtureReference, durationMs: 2000,
    });
    eq(parts[1].inlineData, { mimeType: "audio/m4a", data: btoa(fixtureRaw) });
    return Promise.resolve(envelope(feedback()));
  }) as typeof fetch);
  eq((await h.send()).body, feedback());
  eq(sent, 1);
  eq(h.count(), 1);
});
Deno.test("no model request if actual audio capability, quota or consent is missing", async () => {
  let sent = 0;
  const fetcher = (() => {
    sent++;
    return Promise.resolve(envelope(feedback()));
  }) as typeof fetch;
  for (const change of [
    (d: Dependencies) => { d.supportsAudio = () => Promise.resolve(false); },
    (d: Dependencies) => { d.reserve = () => Promise.resolve("global_quota"); },
    (d: Dependencies) => { d.consented = () => false; },
  ]) {
    const h = harness(fetcher);
    change(h.deps);
    const result = await h.send();
    eq(result.body.observations, undefined);
    eq(h.count(), 0);
  }
  eq(sent, 0);
});
Deno.test("well-shaped provider evidence cannot bypass independent corroboration", async () => {
  const h = harness((() => Promise.resolve(envelope(feedback()))) as typeof fetch);
  h.disableConfirmation();
  eq((await h.send()).body, { status: "unassessed" });
  eq(h.count(), 1);
});
for (const [label, metadata] of Object.entries({
  missing: {},
  malformed: { modelVersion: { version: fixtureModelVersion } },
  different: { modelVersion: "gemini-fixture-revision-002" },
  callable: { modelVersion: fixtureModel },
  padded: { modelVersion: ` ${fixtureModelVersion} ` },
})) {
  Deno.test(`${label} reported model version denies feedback before corroboration`, async () => {
    const h = harness((() => Promise.resolve(envelope(feedback(), "STOP", metadata))) as typeof fetch);
    const result = await h.send();
    eq(result.status, 200);
    if (result.body.observations !== undefined || h.count() !== 0) {
      throw Error(`Expected no feedback and zero corroborations; feedback=${result.body.observations !== undefined}, corroborations=${h.count()}`);
    }
    eq(result.body, { status: "unassessed" });
  });
}
Deno.test("a separately configured reported version is required before any dispatch", () => {
  let sent = 0;
  const fetcher: typeof fetch = () => {
    sent++;
    return Promise.resolve(envelope(feedback()));
  };
  for (const version of [undefined, 1, "", ` ${fixtureModelVersion}`, "x".repeat(129)]) {
    let rejected = false;
    try {
      createGeminiShadowingReviewer({
        approvedModel: fixtureModel, approvedReportedModelVersion: version as string,
        apiKey: "not-a-real-key", fetcher,
      });
    } catch {
      rejected = true;
    }
    eq(rejected, true);
  }
  eq(sent, 0);
});
Deno.test("missing speech, wrong timeline, invented binding or added band is rejected", async () => {
  for (const changed of [
    { speech: false }, { digest: "other" }, { band: 8 },
    { modality: "typed_text" },
    { observations: { ...feedback().observations, rhythm: { ...observation("pause", "break"), endMs: 2001 } } },
    { observations: { ...feedback().observations, fidelity: observation("alignment", "invented") } },
  ]) {
    const h = harness((() => Promise.resolve(envelope({ ...feedback(), ...changed }))) as typeof fetch);
    eq((await h.send()).body, { status: "unassessed" });
    eq(h.count(), 0);
  }
});
Deno.test("truncation, HTTP error, oversized and malformed provider outputs fail closed", async () => {
  for (const response of [
    () => envelope(feedback(), "MAX_TOKENS"),
    () => new Response("", { status: 429 }),
    () => new Response("x".repeat(65537)),
    () => new Response(JSON.stringify({
      modelVersion: fixtureModelVersion,
      candidates: [{ finishReason: "STOP", content: { parts: [{}] } }],
    })),
  ]) {
    const h = harness((() => Promise.resolve(response())) as typeof fetch);
    eq((await h.send()).body, { status: "unassessed" });
    eq(h.count(), 0);
  }
});
Deno.test("wrong model, substituted bytes, duration and oversize rejected even at adapter boundary", async () => {
  let sent = 0;
  const review = createGeminiShadowingReviewer({
    approvedModel: fixtureModel, approvedReportedModelVersion: fixtureModelVersion,
    apiKey: "not-a-real-key",
    fetcher: (() => {
      sent++;
      return Promise.resolve(envelope(feedback()));
    }) as typeof fetch,
  });
  for (const changed of [
    { model: "gemini-other" }, { audio: new Uint8Array([1]) },
    { audio: new Uint8Array(2 * 1024 * 1024 + 1) }, { durationMs: 30001 },
  ]) {
    let rejected = false;
    try { await review({ ...fixtureClip, ...changed }, new AbortController().signal); }
    catch { rejected = true; }
    eq(rejected, true);
  }
  eq(sent, 0);
});
Deno.test("revoked account after provider response cannot release feedback", async () => {
  const h = harness((() => {
    h.grant.generation = "revoked";
    return Promise.resolve(envelope(feedback()));
  }) as typeof fetch);
  eq((await h.send()).status, 403);
  eq(h.count(), 0);
});
