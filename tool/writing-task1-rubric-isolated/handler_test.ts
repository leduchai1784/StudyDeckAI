import { chartJson, createTask1RubricHandler, criteria, digest, originalChartDigest, promptId, version } from "./handler.ts";
import type { Chart, Dependencies, Fields, Grant, ReviewInput } from "./handler.ts";
import { createGeminiTask1Reviewer } from "./gemini.ts";

// Original StudyDeck fictional chart; not real visits or a protected IELTS test.
const fixtureChart: Chart = {
  "promptId": "studydeck-original-task1-community-visits-v1",
  "promptText": "The bar chart shows the number of visits to a fictional community centre from January to June. Summarise the information by selecting and reporting the main features, and make comparisons where relevant.",
  "title": "Monthly visits to a fictional community centre",
  "unit": "visits",
  "maximum": 500,
  "points": [
    {
      "label": "Jan",
      "value": 240
    },
    {
      "label": "Feb",
      "value": 270
    },
    {
      "label": "Mar",
      "value": 210
    },
    {
      "label": "Apr",
      "value": 320
    },
    {
      "label": "May",
      "value": 390
    },
    {
      "label": "Jun",
      "value": 360
    }
  ]
};
const model = "gemini-fixture";
const excerpt = "May recorded 390 visits, 150 more than January.";
// Synthetic technical text, NOT a benchmark essay or valid quality judgment.
const essay = Array(25).fill(excerpt).join(" ");
const bytes = (value: unknown) => new TextEncoder().encode(JSON.stringify(value));
function eq(actual: unknown, expected: unknown) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) throw Error("assertion failed");
}
const signal = () => new AbortController().signal;
async function input(extra: Fields = {}) {
  return {
    version, promptId, requestId: "a".repeat(32), chartDigest: originalChartDigest,
    essayDigest: await digest(essay), essay, consent: true,
    consentVersion: "task1-local-fixture-v1", ...extra,
  };
}
function output(value: ReviewInput) {
  return {
    version, promptId, requestId: value.requestId, chartDigest: value.chartDigest,
    essayDigest: value.essayDigest, kind: "practice_estimate", taskType: "task1_bar",
    criteria: criteria.map((criterion) => ({
      criterion, score: 6.5, excerpt, feedback: "Synthetic feedback for contract testing.",
    })),
    chartClaims: [
      { kind: "value", left: "May", right: null, chartDerived: 390, excerpt },
      { kind: "difference", left: "May", right: "Jan", chartDerived: 150, excerpt },
    ],
  };
}
function fixture() {
  const calls: string[] = [];
  let grant: Grant | null = {
    owner: "QA-fixture", generation: "1", authenticated: true, enabled: true,
    approved: true, expiresAt: Date.now() + 60000, model,
  };
  const dep: Dependencies = {
    enabled: true, current: () => grant, consented: () => true,
    resolveChart: (id) => {
      calls.push("chart");
      return Promise.resolve(id === promptId ? structuredClone(fixtureChart) : null);
    },
    reserve: () => { calls.push("reserve"); return Promise.resolve("reserved"); },
    review: (value) => { calls.push("review"); return Promise.resolve(bytes(output(value))); },
    corroborate: () => { calls.push("corroborate"); return Promise.resolve(true); },
  };
  return {
    dep, calls,
    revoke: () => { grant = null; },
    longGrant: () => { grant = grant && { ...grant, expiresAt: Date.now() + 90000000 }; },
  };
}
Deno.test("only exact frozen original prompt and chart digest; valid arithmetic fixture", async () => {
  eq(await digest(chartJson(fixtureChart)), originalChartDigest);
  const f = fixture();
  const r = await createTask1RubricHandler(f.dep)(bytes(await input()), signal());
  eq(Object.keys(r.body), ["output"]);
  eq(f.calls, ["chart", "reserve", "review", "corroborate"]);
});
Deno.test("default off, no trusted grant or consent, no transport", async () => {
  const raw = bytes(await input());
  eq((await createTask1RubricHandler()(raw, signal())).status, 403);
  const f = fixture();
  f.longGrant();
  eq((await createTask1RubricHandler(f.dep)(raw, signal())).status, 403);
  eq(f.calls, []);
  const missing = fixture();
  missing.dep.consented = () => false;
  eq((await createTask1RubricHandler(missing.dep)(raw, signal())).status, 403);
  eq(missing.calls, []);
});
Deno.test("client chart data injection, different chart, digest or essay under 150 words rejected", async () => {
  for (const extra of [
    { chart: fixtureChart }, { promptId: "other" }, { chartDigest: "f".repeat(64) },
    { essayDigest: "f".repeat(64) }, { essay: "Too short." }, { consent: false },
  ]) {
    const f = fixture();
    eq((await createTask1RubricHandler(f.dep)(bytes(await input(extra)), signal())).body,
      { status: "unassessed" });
    eq(f.calls, []);
  }
});
Deno.test("trusted chart mismatch is refused before reserve even if same prompt ID", async () => {
  const f = fixture();
  f.dep.resolveChart = () => Promise.resolve({
    ...fixtureChart, points: fixtureChart.points.map((p) =>
      p.label === "May" ? { ...p, value: 391 } : p),
  });
  eq((await createTask1RubricHandler(f.dep)(bytes(await input()), signal())).body,
    { status: "unassessed" });
  eq(f.calls.includes("reserve"), false);
});
Deno.test("quota, replay and revocation never produce an estimate", async () => {
  for (const state of ["quota", "replay", "denied"] as const) {
    const f = fixture();
    f.dep.reserve = () => Promise.resolve(state);
    eq((await createTask1RubricHandler(f.dep)(bytes(await input()), signal())).status,
      state === "quota" ? 429 : 403);
    eq(f.calls.includes("review"), false);
  }
  const f = fixture();
  f.dep.review = (value) => {
    f.revoke();
    return Promise.resolve(bytes(output(value)));
  };
  eq((await createTask1RubricHandler(f.dep)(bytes(await input()), signal())).status, 403);
});
Deno.test("fabricated chart value/difference, false extrema, unknown label, duplicate or absent claims rejected", async () => {
  const edits = [
    (out: ReturnType<typeof output>) => [{ ...out.chartClaims[0], chartDerived: 400 }],
    (out: ReturnType<typeof output>) => [{ ...out.chartClaims[1], chartDerived: -150 }],
    (out: ReturnType<typeof output>) => [{ ...out.chartClaims[0], kind: "lowest" }],
    (out: ReturnType<typeof output>) => [{ ...out.chartClaims[0], left: "July" }],
    (out: ReturnType<typeof output>) => [out.chartClaims[0], out.chartClaims[0]],
    (_out: ReturnType<typeof output>) => [],
  ];
  for (const edit of edits) {
    const f = fixture();
    f.dep.review = (value) => {
      const out = output(value);
      return Promise.resolve(bytes({ ...out, chartClaims: edit(out) }));
    };
    eq((await createTask1RubricHandler(f.dep)(bytes(await input()), signal())).body,
      { status: "unassessed" });
    eq(f.calls.includes("corroborate"), false);
  }
});
Deno.test("exact chart arithmetic and excerpt still require independent semantic confirmation", async () => {
  const f = fixture();
  f.dep.corroborate = () => Promise.resolve(false);
  eq((await createTask1RubricHandler(f.dep)(bytes(await input()), signal())).body,
    { status: "unassessed" });
  eq(f.calls.includes("review"), true);
});
Deno.test("wrong binding, fractional score steps, missing criterion, ungrounded excerpt or official band rejected", async () => {
  const edits = [
    (out: ReturnType<typeof output>) => ({ ...out, chartDigest: "unknown" }),
    (out: ReturnType<typeof output>) => ({ ...out, kind: "official_band" }),
    (out: ReturnType<typeof output>) => ({ ...out, overallBand: 8 }),
    (out: ReturnType<typeof output>) => ({ ...out, criteria: out.criteria.slice(1) }),
    (out: ReturnType<typeof output>) => ({ ...out, criteria: [{...out.criteria[0], score: 6.25}, ...out.criteria.slice(1)] }),
    (out: ReturnType<typeof output>) => ({ ...out, criteria: [{...out.criteria[0], excerpt: "fake claim"}, ...out.criteria.slice(1)] }),
  ];
  for (const edit of edits) {
    const f = fixture();
    f.dep.review = (value) => Promise.resolve(bytes(edit(output(value))));
    eq((await createTask1RubricHandler(f.dep)(bytes(await input()), signal())).body,
      { status: "unassessed" });
    eq(f.calls.includes("corroborate"), false);
  }
});
Deno.test("Gemini adapter sends exact approved chart and essay only; no account, image, sample", async () => {
  const f = fixture();
  f.dep.review = createGeminiTask1Reviewer({
    approvedModel: model, apiKey: "not-a-real-key",
    fetcher: ((url: string | URL | Request, init?: RequestInit) => {
      eq(String(url), "https://generativelanguage.googleapis.com/v1beta/models/gemini-fixture:generateContent");
      eq(init?.redirect, "error");
      const body = JSON.parse(String(init?.body));
      const payload = JSON.parse(body.contents[0].parts[0].text);
      eq(Object.keys(payload), ["version", "requestId", "promptId", "chartDigest", "essayDigest", "chart", "essay"]);
      eq(payload.chart, fixtureChart);
      eq(payload.essay, essay);
      return Promise.resolve(new Response(JSON.stringify({
        candidates: [{ finishReason: "STOP", content: { parts: [{
          text: JSON.stringify(output({ ...payload, model })),
        }] } }],
      })));
    }) as typeof fetch,
  });
  eq(Object.keys((await createTask1RubricHandler(f.dep)(bytes(await input()), signal())).body), ["output"]);
});
Deno.test("malformed and truncated provider envelope is unassessed", async () => {
  for (const response of ["{}", "x".repeat(131073), '{"candidates":[{"finishReason":"MAX_TOKENS","content":{"parts":[{"text":"{}"}]}}]}']) {
    const f = fixture();
    f.dep.review = createGeminiTask1Reviewer({
      approvedModel: model, apiKey: "not-a-real-key",
      fetcher: (() => Promise.resolve(new Response(response))) as typeof fetch,
    });
    eq((await createTask1RubricHandler(f.dep)(bytes(await input()), signal())).body,
      { status: "unassessed" });
    eq(f.calls.includes("corroborate"), false);
  }
});
