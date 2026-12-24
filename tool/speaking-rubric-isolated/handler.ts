// In-process contract only. No listener, environment, persistence or transport.
const version = "shadowing-read-aloud-v1";
// #138 catalogue snapshot. No caller-supplied reference or transcript.
const promptId = "shd_ht_1";
const reference =
  "I was born and raised in a bustling coastal city that never seems to sleep.";
const maxBytes = 2 * 1024 * 1024;
const encodedLimit = Math.ceil(maxBytes / 3) * 4;
const rules = {
  fidelity: ["alignment", "aligned", "repeat"],
  clarity: ["articulation", "clear", "unclear_ending"],
  rhythm: ["pause", "break", "joined"],
  stress: ["pitch", "rise", "fall"],
};
type Fields = Record<string, unknown>;
function exact(x: unknown, keys: string[]): x is Fields {
  return !!x && typeof x === "object" && !Array.isArray(x) &&
    Object.keys(x).length === keys.length &&
    keys.every((k) => Object.hasOwn(x, k));
}
type Binding = Readonly<
  { version: string; promptId: string; requestId: string; digest: string }
>;
type Attempt =
  & Binding
  & Readonly<
    { owner: string; generation: string; consentVersion: string; model: string }
  >;
type Media = {
  digest: string;
  container: string;
  codec: string;
  tracks: number;
  channels: number;
  encrypted: boolean;
  complete: boolean;
  durationMs: number;
  pcmBytes: number;
  speech: boolean;
  nonSilent: boolean;
  usable: boolean;
};
type Clip = Binding & {
  audio: Uint8Array;
  reference: string;
  durationMs: number;
  model: string;
};
export interface Dependencies {
  enabled?: boolean;
  // Bound by the host to this authenticated session, never derived from JSON.
  current(): {
    authenticated: boolean;
    owner: string;
    generation: string;
    approved: boolean;
    enabled: boolean;
    expiresAt: number;
    model: string;
  } | null;
  // Live lookup of explicit consent for this exact immutable attempt.
  consented(attempt: Attempt): boolean;
  decode(audio: Uint8Array, signal: AbortSignal): Promise<Media>;
  supportsAudio(model: string, signal: AbortSignal): Promise<boolean>;
  // One durable transaction. Both unique constraints and owner and global quotas must succeed.
  reserve(
    attempt: Attempt,
    signal: AbortSignal,
  ): Promise<"reserved" | "owner_quota" | "global_quota" | "replay" | "denied">;
  review(clip: Clip, signal: AbortSignal): Promise<Uint8Array>;
  // Independent acoustic check of all four time-aligned observations.
  corroborate(
    clip: Clip,
    evidence: Fields,
    signal: AbortSignal,
  ): Promise<boolean>;
}
function parse(bytes: Uint8Array, limit: number): unknown {
  if (!(bytes instanceof Uint8Array) || !bytes.length || bytes.length > limit) {
    throw Error();
  }
  return JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
}
function validEvidence(x: unknown, b: Binding, duration: number): x is Fields {
  if (
    !exact(x, [
      ...Object.keys(b),
      "modality",
      "speech",
      "transcript",
      "observations",
    ]) ||
    Object.entries(b).some(([k, v]) => x[k] !== v) || x.modality !== "audio" ||
    x.speech !== true ||
    typeof x.transcript !== "string" || x.transcript.length > 1000 ||
    !exact(x.observations, Object.keys(rules))
  ) return false;
  for (const [name, [signal, ...findings]] of Object.entries(rules)) {
    const item = x.observations[name];
    if (
      !exact(item, ["signal", "finding", "startMs", "endMs", "excerpt"]) ||
      item.signal !== signal || typeof item.finding !== "string" ||
      !findings.includes(item.finding)
    ) return false;
    const { startMs: s, endMs: e, excerpt: q } = item;
    if (
      typeof s !== "number" || typeof e !== "number" || !Number.isInteger(s) ||
      !Number.isInteger(e) ||
      s < 0 || s >= e || e > duration || typeof q !== "string" ||
      q.length > 100 || q.trim() !== q || !/[A-Za-z]{2}/.test(q)
    ) return false;
    const span = new RegExp(
      "\\b" + q.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "\\b",
    );
    if (!span.test(reference) || !span.test(x.transcript)) return false;
  }
  return true;
}
const missing = Object.freeze({
  status: 200,
  body: Object.freeze({ status: "unassessed" }),
});
const denied = Object.freeze({
  status: 403,
  body: Object.freeze({ status: "unavailable" }),
});
export function createSpeakingHandler(d?: Dependencies) {
  return async function handle(
    input: Uint8Array,
    cancel: AbortSignal,
  ): Promise<{ status: number; body: Fields }> {
    if (d?.enabled !== true || cancel.aborted) return denied;
    const signal = AbortSignal.any([cancel, AbortSignal.timeout(12000)]);
    const stop = Promise.withResolvers<typeof denied>();
    const abort = () => stop.resolve(denied);
    signal.addEventListener("abort", abort, { once: true });
    async function run(dep: Dependencies) {
      const initial = dep.current();
      if (!initial) return denied;
      const { owner, generation, model, expiresAt } = initial;
      function live(attempt?: Attempt) {
        const g = dep.current();
        const now = Date.now();
        return !signal.aborted && dep.enabled === true &&
          g?.authenticated === true && g.enabled === true &&
          g.approved === true &&
          typeof owner === "string" && owner.trim().length > 0 &&
          g.owner === owner &&
          typeof generation === "string" && generation.length > 0 &&
          g.generation === generation &&
          typeof model === "string" && model.trim().length > 0 &&
          g.model === model &&
          Number.isSafeInteger(expiresAt) && expiresAt === g.expiresAt &&
          expiresAt > now && expiresAt - now <= 24 * 60 * 60 * 1000 &&
          (!attempt || dep.consented(attempt) === true);
      }
      if (!live()) return denied;
      const x = parse(input, encodedLimit + 1024);
      if (
        !exact(x, [
          "version",
          "promptId",
          "requestId",
          "digest",
          "mime",
          "audio",
          "consent",
          "consentVersion",
        ]) ||
        x.version !== version || x.promptId !== promptId ||
        x.mime !== "audio/m4a" ||
        x.consent !== true || x.consentVersion !== "local-fixture-v1" ||
        typeof x.requestId !== "string" ||
        !/^[a-f0-9]{32}$/.test(x.requestId) ||
        typeof x.digest !== "string" || !/^[a-f0-9]{64}$/.test(x.digest)
      ) return missing;
      const binding = Object.freeze({
        version,
        promptId,
        requestId: x.requestId,
        digest: x.digest,
      });
      const attempt: Attempt = Object.freeze({
        ...binding,
        owner,
        generation,
        model,
        consentVersion: x.consentVersion,
      });
      if (!live(attempt)) return denied;
      if (
        typeof x.audio !== "string" || !x.audio.length ||
        x.audio.length > encodedLimit
      ) return missing;
      const raw = atob(x.audio);
      if (!raw.length || raw.length > maxBytes || btoa(raw) !== x.audio) {
        return missing;
      }
      const audio = Uint8Array.from(raw, (c) => c.charCodeAt(0));
      const hash = await crypto.subtle.digest("SHA-256", audio);
      if (!live(attempt)) return denied;
      const digest = Array.from(
        new Uint8Array(hash),
        (n) => n.toString(16).padStart(2, "0"),
      ).join("");
      if (digest !== binding.digest) return missing;
      const m = await dep.decode(audio.slice(), signal);
      if (!live(attempt)) return denied;
      const durationMs = m.durationMs;
      if (
        m.digest !== digest || m.complete !== true || m.container !== "M4A" ||
        m.codec !== "AAC-LC" || m.tracks !== 1 ||
        ![1, 2].includes(m.channels) || m.encrypted !== false ||
        m.speech !== true || m.nonSilent !== true || m.usable !== true ||
        !Number.isSafeInteger(m.pcmBytes) || m.pcmBytes <= 0 ||
        m.pcmBytes > 30 * 48000 * 2 * 2 ||
        !Number.isInteger(durationMs) || durationMs < 1500 || durationMs > 30000
      ) return missing;
      const capable = await dep.supportsAudio(model, signal);
      if (
        !live(attempt) || capable !== true ||
        typeof dep.corroborate !== "function" ||
        typeof dep.review !== "function"
      ) return denied;
      const clip = () => ({
        ...binding,
        audio: audio.slice(),
        reference,
        durationMs,
        model,
      });
      const reservation = await dep.reserve(attempt, signal);
      if (!live(attempt)) return denied;
      if (reservation === "owner_quota" || reservation === "global_quota") {
        return { status: 429, body: { status: "quota" } };
      }
      if (reservation !== "reserved") return denied;
      const submission = clip();
      if (!live(attempt)) return denied;
      const result = await dep.review(submission, signal);
      if (!live(attempt)) return denied;
      const evidence = parse(result, 16384);
      if (!validEvidence(evidence, binding, durationMs)) return missing;
      const confirmed = await dep.corroborate(
        clip(),
        structuredClone(evidence),
        signal,
      );
      if (!live(attempt)) return denied;
      return confirmed === true ? { status: 200, body: evidence } : missing;
    }
    try {
      return await Promise.race([run(d), stop.promise]);
    } catch {
      return missing;
    } finally {
      signal.removeEventListener("abort", abort);
    }
  };
}
