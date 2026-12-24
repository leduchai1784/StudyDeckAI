import { createSpeakingHandler, type Dependencies } from "./handler.ts";
function check(ok: unknown): asserts ok {
  if (!ok) throw Error("unexpected fixture result");
}
const json = (x: unknown) => new TextEncoder().encode(JSON.stringify(x));
const raw = "synthetic decoder input";
async function digestOf(s: string) {
  const hash = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(s),
  );
  return Array.from(
    new Uint8Array(hash),
    (v) => v.toString(16).padStart(2, "0"),
  ).join("");
}
const digest = await digestOf(raw);
const binding = {
  digest,
  requestId: "a".repeat(32),
  promptId: "shd_ht_1",
  version: "shadowing-read-aloud-v1",
};
const request = {
  ...binding,
  mime: "audio/m4a",
  audio: btoa(raw),
  consent: true,
  consentVersion: "local-fixture-v1",
};
const event = (signal: string, finding: string) => ({
  signal,
  finding,
  startMs: 100,
  endMs: 1000,
  excerpt: "born and raised",
});
function evidence() {
  return {
    ...binding,
    modality: "audio",
    speech: true,
    transcript: "I was born and raised",
    observations: {
      fidelity: event("alignment", "aligned"),
      clarity: event("articulation", "clear"),
      rhythm: event("pause", "joined"),
      stress: event("pitch", "fall"),
    },
  };
}
function fixture() {
  const grant = {
    authenticated: true,
    owner: "fixture",
    generation: "g1",
    approved: true,
    enabled: true,
    expiresAt: Date.now() + 60000,
    model: "audio-fixture",
  };
  const media = {
    digest,
    container: "M4A",
    codec: "AAC-LC",
    tracks: 1,
    channels: 1,
    encrypted: false,
    complete: true,
    durationMs: 2500,
    pcmBytes: 80000,
    speech: true,
    nonSilent: true,
    usable: true,
  };
  const calls: string[] = [];
  const cancel = new AbortController();
  const state = {
    consent: true,
    capable: true,
    confirmed: true,
    result: json(evidence()),
    after: (_stage: string) => {},
  };
  function stage(s: string) {
    calls.push(s);
    state.after(s);
  }
  const deps: Dependencies = {
    enabled: true,
    current: () => grant,
    consented: (a) =>
      state.consent && a.owner === "fixture" && a.generation === "g1" &&
      a.promptId === binding.promptId && a.digest === digest &&
      a.requestId === binding.requestId &&
      a.consentVersion === "local-fixture-v1",
    decode: (bytes) => {
      stage("decode");
      check(new TextDecoder().decode(bytes) === raw);
      bytes.fill(0);
      return Promise.resolve(media);
    },
    supportsAudio: (model) => {
      stage("capability");
      return Promise.resolve(state.capable && model === "audio-fixture");
    },
    reserve: (a) => {
      stage("reserve");
      check(Object.isFrozen(a) && a.digest === digest && a.owner === "fixture");
      return Promise.resolve("reserved");
    },
    review: (c) => {
      stage("review");
      check(
        new TextDecoder().decode(c.audio) === raw &&
          c.reference ===
            "I was born and raised in a bustling coastal city that never seems to sleep." &&
          !("owner" in c) && !("generation" in c),
      );
      return Promise.resolve(state.result);
    },
    corroborate: (_clip, _evidence) => {
      stage("confirm");
      return Promise.resolve(state.confirmed);
    },
  };
  const send = (body = json(request)) =>
    createSpeakingHandler(deps)(body, cancel.signal);
  return { deps, grant, media, calls, cancel, state, send };
}
Deno.test("default off and independent trusted audience, authentication and expiry", async () => {
  check(
    (await createSpeakingHandler()(json(request), new AbortController().signal))
      .status === 403,
  );
  for (
    const patch of [
      { enabled: false },
      { approved: false },
      { authenticated: false },
      { owner: "" },
      { generation: "" },
      { model: "" },
      { expiresAt: Date.now() },
      { expiresAt: Infinity },
    ]
  ) {
    const f = fixture();
    Object.assign(f.grant, patch);
    check((await f.send()).status === 403 && !f.calls.length);
  }
  const f = fixture();
  delete f.deps.enabled;
  check((await f.send()).status === 403 && !f.calls.length);
  f.deps.enabled = true;
  f.deps.current = () => null;
  check((await f.send()).status === 403 && !f.calls.length);
});
Deno.test("consent bound to owner, request, prompt and actual digest before decoding", async () => {
  for (
    const patch of [
      { consent: false },
      { consentVersion: "old" },
      { requestId: "b".repeat(32) },
      { digest: "0".repeat(64) },
      { promptId: "unknown" },
      { reference: "override" },
      { owner: "fixture" },
      { transcript: "typed" },
      { durationMs: 2000 },
      { audio: btoa("different bytes") },
      { mime: "audio/mp3" },
      { version: "old" },
    ]
  ) {
    const f = fixture();
    const r = await f.send(json({ ...request, ...patch }));
    check(!r.body.observations && !f.calls.length);
  }
  const f = fixture();
  f.state.consent = false;
  check((await f.send()).status === 403 && !f.calls.length);
});
Deno.test("reject missing, malformed, oversize encoded, decoded and envelope input", async () => {
  for (
    const bytes of [
      new Uint8Array(),
      new Uint8Array(3000000),
      json({}),
      new Uint8Array([255]),
      ...[
        "",
        "!!",
        request.audio + " ",
        "A".repeat(2796208),
        btoa("a".repeat(2097153)),
      ].map((audio) => json({ ...request, audio })),
    ]
  ) {
    const f = fixture();
    check(
      (await f.send(bytes)).body.status === "unassessed" && !f.calls.length,
    );
  }
});
Deno.test("decoder required, exact digest, bounded PCM, duration, single unencrypted AAC-LC and usable speech", async () => {
  for (
    const patch of [
      { digest: "wrong" },
      { container: "MOV" },
      { codec: "AAC-HE" },
      { tracks: 2 },
      { channels: 3 },
      { encrypted: true },
      { complete: false },
      { durationMs: 1499 },
      { durationMs: 30001 },
      { durationMs: 2500.5 },
      { pcmBytes: 0 },
      { pcmBytes: 5760001 },
      { nonSilent: false },
      { speech: false },
      { usable: false },
    ]
  ) {
    const f = fixture();
    Object.assign(f.media, patch);
    check(
      (await f.send()).body.status === "unassessed" &&
        f.calls.join() === "decode",
    );
  }
  const f = fixture();
  f.deps.decode = () => {
    throw Error("private decoder error");
  };
  check(
    JSON.stringify((await f.send()).body) === '{"status":"unassessed"}' &&
      !f.calls.length,
  );
});
Deno.test("missing dependencies and unsupported model cannot dispatch", async () => {
  for (
    const key of [
      "decode",
      "supportsAudio",
      "reserve",
      "corroborate",
      "consented",
      "current",
      "review",
    ]
  ) {
    const f = fixture();
    Reflect.deleteProperty(f.deps, key);
    check(!(await f.send()).body.observations && !f.calls.includes("review"));
  }
  const f = fixture();
  f.state.capable = false;
  check(
    (await f.send()).status === 403 && f.calls.join() === "decode,capability",
  );
});
Deno.test("external quota and reservation failure fail closed", async () => {
  for (
    const decision of [
      "owner_quota",
      "global_quota",
      "replay",
      "denied",
      "error",
    ] as const
  ) {
    const f = fixture();
    f.deps.reserve = () =>
      decision === "error"
        ? Promise.reject(Error())
        : Promise.resolve(decision);
    const r = await f.send();
    check(
      !r.body.observations && !f.calls.includes("review") &&
        (r.status === 429) === (decision.endsWith("_quota")),
    );
  }
});
Deno.test("external atomic reservation rejects concurrent duplicate, reused ID or digest even after provider error", async () => {
  const f = fixture();
  f.deps.consented = () => true;
  const ids = new Set<string>(), digests = new Set<string>();
  f.deps.reserve = (a) => {
    if (ids.has(a.requestId) || digests.has(a.digest)) {
      return Promise.resolve("replay");
    }
    ids.add(a.requestId);
    digests.add(a.digest);
    return Promise.resolve("reserved");
  };
  f.state.result = new Uint8Array();
  const results = await Promise.all([f.send(), f.send()]);
  check(
    results.some((r) => r.status === 403) &&
      results.some((r) => r.body.status === "unassessed"),
  );
  check(
    (await f.send(json({ ...request, requestId: "c".repeat(32) }))).status ===
      403,
  );
  const other = await digestOf("second synthetic clip");
  f.deps.decode = () => Promise.resolve({ ...f.media, digest: other });
  check(
    (await f.send(
      json({ ...request, audio: btoa("second synthetic clip"), digest: other }),
    )).status === 403,
  );
  check(f.calls.filter((c) => c === "review").length === 1);
});
for (const stage of ["decode", "capability", "reserve", "review", "confirm"]) {
  Deno.test(
    "recheck grant, consent, account and cancellation after " + stage,
    async () => {
      for (
        const change of [
          "owner",
          "generation",
          "expiry",
          "consent",
          "audience",
          "model",
          "cancel",
        ]
      ) {
        const f = fixture();
        f.state.after = (s) => {
          if (s !== stage) return;
          switch (change) {
            case "expiry":
              f.grant.expiresAt = 0;
              break;
            case "owner":
              f.grant.owner = "other";
              break;
            case "generation":
              f.grant.generation = "g2";
              break;
            case "consent":
              f.state.consent = false;
              break;
            case "audience":
              f.grant.approved = false;
              break;
            case "model":
              f.grant.model = "other";
              break;
            case "cancel":
              f.cancel.abort();
              break;
          }
        };
        check((await f.send()).status === 403 && f.calls.at(-1) === stage);
      }
    },
  );
}
Deno.test("abort before entry and during stalled decoder prevents late dispatch", async () => {
  const f = fixture();
  f.cancel.abort();
  check((await f.send()).status === 403 && !f.calls.length);
  const g = fixture();
  const started = Promise.withResolvers<void>(),
    waiting = Promise.withResolvers<typeof g.media>();
  g.deps.decode = () => {
    started.resolve();
    return waiting.promise;
  };
  const pending = g.send();
  await started.promise;
  g.cancel.abort();
  check((await pending).status === 403);
  waiting.resolve(g.media);
  await Promise.resolve();
  check(!g.calls.length);
});
Deno.test("strict response binding, audio modality, transcript and four observations only", async () => {
  for (
    const patch of [
      { speech: false },
      { modality: "text" },
      { requestId: "wrong" },
      { promptId: "unknown" },
      { digest: "wrong" },
      { version: "old" },
      { band: 8 },
      { prose: "extra" },
      { transcript: "unrelated" },
      { transcript: "unborn and raised" },
      { transcript: "x".repeat(1001) },
      { observations: {} },
      { observations: { ...evidence().observations, more: {} } },
    ]
  ) {
    const f = fixture();
    f.state.result = json({ ...evidence(), ...patch });
    check(
      (await f.send()).body.status === "unassessed" &&
        f.calls.at(-1) === "review",
    );
  }
});
Deno.test("exact whole words, criterion vocabulary, bounded timestamps, no scores or prose", async () => {
  for (
    const patch of [
      { excerpt: "orn" },
      { excerpt: "I was born and" },
      { excerpt: "born.*raised" },
      { excerpt: "born " },
      { excerpt: "wrong" },
      { finding: "joined" },
      { signal: "pitch" },
      { score: 8 },
      { feedback: "extra" },
      { startMs: -1 },
      { startMs: 1000 },
      { startMs: 100.5 },
      { endMs: 2501 },
    ]
  ) {
    const f = fixture(), e = evidence();
    e.transcript = "born and raised";
    Object.assign(e.observations.fidelity, patch);
    f.state.result = json(e);
    check(
      (await f.send()).body.status === "unassessed" &&
        f.calls.at(-1) === "review",
    );
  }
});
Deno.test("empty, malformed or oversized output, missing acoustic confirmation and thrown errors are unassessed", async () => {
  for (
    const result of [
      new Uint8Array(),
      new Uint8Array([255]),
      json(null),
      new TextEncoder().encode(JSON.stringify(evidence()) + " ".repeat(16384)),
    ]
  ) {
    const f = fixture();
    f.state.result = result;
    check((await f.send()).body.status === "unassessed");
  }
  const f = fixture();
  f.state.confirmed = false;
  check(
    (await f.send()).body.status === "unassessed" &&
      f.calls.at(-1) === "confirm",
  );
  f.deps.review = () => Promise.reject(Error("private"));
  check(JSON.stringify((await f.send()).body) === '{"status":"unassessed"}');
});
Deno.test("synthetic #138 review reaches only four observations after all checks", async () => {
  for (const durationMs of [1500, 30000]) {
    const f = fixture();
    f.media.durationMs = durationMs;
    const r = await f.send();
    check(
      r.status === 200 && JSON.stringify(r.body) === JSON.stringify(evidence()),
    );
    check(f.calls.join() === "decode,capability,reserve,review,confirm");
  }
});

Deno.test("grant must expire within 24 hours at entry and throughout review", async () => {
  const day = 24 * 60 * 60 * 1000;
  const distant = fixture();
  distant.grant.expiresAt = Date.now() + day + 60000;
  check((await distant.send()).status === 403 && !distant.calls.length);
  const boundary = fixture();
  boundary.grant.expiresAt = Date.now() + day;
  check((await boundary.send()).body.observations);
  const extended = fixture();
  extended.state.after = (stage) => {
    if (stage === "reserve") extended.grant.expiresAt = Date.now() + 2 * day;
  };
  check(
    (await extended.send()).status === 403 &&
      extended.calls.at(-1) === "reserve",
  );
});
