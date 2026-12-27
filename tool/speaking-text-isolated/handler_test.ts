import { createSpeakingTextHandler, criteria, sha256, version } from "./handler.ts";
import type { Dependencies, Fields, Grant, ReviewInput } from "./handler.ts";
import { createGeminiSpeakingTextReviewer } from "./gemini.ts";

const answer = "The library is a useful place because it is quiet and welcoming.";
const model = "gemini-fixture";
const encoder = new TextEncoder();
const bytes = (value: unknown) => encoder.encode(JSON.stringify(value));
function equal(actual: unknown, expected: unknown) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw Error("assertion failed");
  }
}
const signal = () => new AbortController().signal;
async function input(extra: Fields = {}) {
  return {
    version, promptId: "prompt-fixture", part: "part2",
    requestId: "0".repeat(32), digest: await sha256(answer),
    typedAnswer: answer, consent: true,
    consentVersion: "typed-review-local-fixture-v1", ...extra,
  };
}
function output(value: ReviewInput) {
  return {
    version, promptId: value.promptId, part: value.part,
    requestId: value.requestId, digest: value.digest,
    modality: "typed_text", kind: "formative_content",
    criteria: criteria.map((criterion) => ({
      criterion, score: 1, excerpt: "The library is a useful place",
      feedback: "Synthetic feedback to exercise the contract.",
    })),
  };
}
function fixture() {
  const calls: string[] = [];
  let grant: Grant | null = {
    owner: "A", generation: "1", authenticated: true, enabled: true,
    approved: true, expiresAt: Date.now() + 60000, model,
  };
  const dep: Dependencies = {
    enabled: true,
    current: () => grant,
    consented: () => { calls.push("consent"); return true; },
    resolvePrompt: (id, part) => {
      calls.push("prompt");
      return Promise.resolve({
        id, part, question: "Describe a useful place.",
        cuePoints: ["What it is", "Why it matters"], approved: true,
      });
    },
    reserve: () => { calls.push("reserve"); return Promise.resolve("reserved"); },
    review: (value) => { calls.push("review"); return Promise.resolve(bytes(output(value))); },
    corroborate: () => { calls.push("corroborate"); return Promise.resolve(true); },
  };
  return {
    dep, calls, block: () => { grant = null; },
    changeGeneration: () => { grant = grant && { ...grant, generation: "2" }; },
    longGrant: () => { grant = grant && { ...grant, expiresAt: Date.now() + 90000000 }; },
  };
}
Deno.test("default-off, cancelled, unbounded grant all deny before work", async () => {
  const body = bytes(await input());
  equal((await createSpeakingTextHandler()(body, signal())).status, 403);
  const f = fixture();
  f.longGrant();
  equal((await createSpeakingTextHandler(f.dep)(body, signal())).status, 403);
  equal(f.calls, []);
  const cancel = new AbortController();
  cancel.abort();
  equal((await createSpeakingTextHandler(f.dep)(body, cancel.signal)).status, 403);
});
Deno.test("success requires order consent, trusted prompt, quota reservation, review and independent check", async () => {
  const f = fixture();
  const result = await createSpeakingTextHandler(f.dep)(bytes(await input()), signal());
  equal(result.status, 200);
  equal(f.calls.filter((call) => call !== "consent"), ["prompt", "reserve", "review", "corroborate"]);
  equal(Object.keys(result.body), ["output"]);
});
Deno.test("no unchecked prompt, audio, short answer, wrong digest or missing consent version", async () => {
  for (const changed of [
    { promptText: "untrusted prompt" }, { audio: "not allowed" },
    { typedAnswer: "short" }, { digest: "a".repeat(64) },
    { consentVersion: "unknown" }, { consent: false },
    { typedAnswer: answer + "\u0000" },
  ]) {
    const f = fixture();
    const result = await createSpeakingTextHandler(f.dep)(bytes(await input(changed)), signal());
    equal(result.body, { status: "unassessed" });
    equal(f.calls.includes("review"), false);
  }
});
Deno.test("unknown or unapproved prompt refuses before reserve", async () => {
  const f = fixture();
  f.dep.resolvePrompt = () => Promise.resolve(null);
  equal((await createSpeakingTextHandler(f.dep)(bytes(await input()), signal())).body,
    { status: "unassessed" });
  equal(f.calls.includes("reserve"), false);
});
Deno.test("consent revoked, quota and replay never dispatch", async () => {
  for (const state of ["quota", "replay", "denied"] as const) {
    const f = fixture();
    f.dep.reserve = () => Promise.resolve(state);
    const result = await createSpeakingTextHandler(f.dep)(bytes(await input()), signal());
    equal(result.status, state === "quota" ? 429 : 403);
    equal(f.calls.includes("review"), false);
  }
  const f = fixture();
  f.dep.consented = () => false;
  equal((await createSpeakingTextHandler(f.dep)(bytes(await input()), signal())).status, 403);
  equal(f.calls, []);
});
Deno.test("late owner/generation change cannot release a validated response", async () => {
  const f = fixture();
  f.dep.review = (value) => {
    f.changeGeneration();
    return Promise.resolve(bytes(output(value)));
  };
  equal((await createSpeakingTextHandler(f.dep)(bytes(await input()), signal())).status, 403);
  equal(f.calls.includes("corroborate"), false);
});
Deno.test("wrong binding, audio modality, missing criteria, fabricated quote and band rejected", async () => {
  const changes = [
    (v: ReturnType<typeof output>) => ({ ...v, requestId: "other" }),
    (v: ReturnType<typeof output>) => ({ ...v, modality: "audio" }),
    (v: ReturnType<typeof output>) => ({ ...v, criteria: v.criteria.slice(1) }),
    (v: ReturnType<typeof output>) => ({ ...v, overallBand: 8 }),
    (v: ReturnType<typeof output>) => ({ ...v, criteria: [{...v.criteria[0], excerpt: "fake quote"}, ...v.criteria.slice(1)] }),
    (v: ReturnType<typeof output>) => ({ ...v, criteria: [{...v.criteria[0], score: 2.5}, ...v.criteria.slice(1)] }),
  ];
  for (const change of changes) {
    const f = fixture();
    f.dep.review = (value) => Promise.resolve(bytes(change(output(value))));
    equal((await createSpeakingTextHandler(f.dep)(bytes(await input()), signal())).body,
      { status: "unassessed" });
    equal(f.calls.includes("corroborate"), false);
  }
});
Deno.test("structure alone cannot release feedback when independent check refuses", async () => {
  const f = fixture();
  f.dep.corroborate = () => Promise.resolve(false);
  equal((await createSpeakingTextHandler(f.dep)(bytes(await input()), signal())).body,
    { status: "unassessed" });
});
Deno.test("Gemini adapter sends typed answer and trusted question only to selected model", async () => {
  const f = fixture();
  f.dep.review = createGeminiSpeakingTextReviewer({
    approvedModel: model, apiKey: "not-a-real-key",
    fetcher: ((_url: string | URL | Request, init?: RequestInit) => {
      equal(String(_url), "https://generativelanguage.googleapis.com/v1beta/models/gemini-fixture:generateContent");
      equal(init?.redirect, "error");
      const message = JSON.parse(String(init?.body));
      const typed = JSON.parse(message.contents[0].parts[0].text);
      equal(Object.keys(typed), ["version", "requestId", "promptId", "part", "digest", "question", "cuePoints", "typedAnswer"]);
      equal(typed.typedAnswer, answer);
      const payload = output({ ...typed, model, prompt: {
        id: typed.promptId, part: typed.part, question: typed.question,
        cuePoints: typed.cuePoints, approved: true,
      }});
      return Promise.resolve(new Response(JSON.stringify({
        candidates: [{
          finishReason: "STOP",
          content: { parts: [{ text: JSON.stringify(payload) }] },
        }],
      })));
    }) as typeof fetch,
  });
  equal(Object.keys((await createSpeakingTextHandler(f.dep)(bytes(await input()), signal())).body), ["output"]);
});
Deno.test("Gemini truncated, blank, wrong candidate or oversized result is unassessed", async () => {
  for (const response of [
    '{"candidates":[{"finishReason":"MAX_TOKENS","content":{"parts":[{"text":"{}"}]}}]}',
    '{"candidates":[]}', "{}",
    "x".repeat(65537),
  ]) {
    const f = fixture();
    f.dep.review = createGeminiSpeakingTextReviewer({
      approvedModel: model, apiKey: "not-a-real-key",
      fetcher: (() => Promise.resolve(new Response(response))) as typeof fetch,
    });
    equal((await createSpeakingTextHandler(f.dep)(bytes(await input()), signal())).body,
      { status: "unassessed" });
  }
});

Deno.test("parallel identical requests require one atomic replay reservation", async () => {
  const f = fixture();
  const used = new Set<string>();
  f.dep.reserve = (attempt) => {
    const key = attempt.owner + ":" + attempt.digest;
    if (used.has(key)) return Promise.resolve("replay");
    used.add(key);
    return Promise.resolve("reserved");
  };
  const handler = createSpeakingTextHandler(f.dep);
  const request = bytes(await input());
  const results = await Promise.all([handler(request, signal()), handler(request, signal())]);
  equal(results.map((r) => r.status).sort(), [200, 403]);
  equal(f.calls.filter((call) => call === "review").length, 1);
});

Deno.test("cancelled provider attempt returns unavailable and cannot corroborate a late response", async () => {
  const f = fixture();
  const cancel = new AbortController();
  f.dep.review = (value) => {
    cancel.abort();
    return Promise.resolve(bytes(output(value)));
  };
  equal((await createSpeakingTextHandler(f.dep)(bytes(await input()), cancel.signal)).status, 403);
  equal(f.calls.includes("corroborate"), false);
});
