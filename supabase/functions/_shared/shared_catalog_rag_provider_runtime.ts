/**
 * Private composition layer for the exact DeepSeek selection lane, not a live
 * handler. All security-critical ports must come from a trusted server-side
 * authenticated invocation. Default off. No SQL, credentials storage, network
 * beyond the isolated provider adapter, or learner/service-role shortcuts.
 */
import { createSharedCatalogRetriever, sha256Utf8, type SharedCatalogCitationRef } from "./shared_catalog_rag.ts";
import {
  createSharedGroundedSynthesis,
  REQUESTED_SHARED_SYNTHESIS_MODEL as MODEL,
  type SharedProviderAuthorizationRequest,
  type SharedProviderAuthorization,
  type SharedSelectionRequest,
  type SharedSelectionResponse,
  type SharedSynthesisReply,
} from "./shared_catalog_rag_synthesis.ts";
import { createExactDeepSeekSelectionTransport, withinSignal, type SharedDeepSeekDiagnostic } from "./shared_catalog_rag_deepseek.ts";

const SCOPE = "shared_catalog_deepseek_extract_v2";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const IDENT = /^[A-Za-z0-9._:-]{1,80}$/;
const SHA = /^[0-9a-f]{64}$/;
const REF_KEYS = ["chunkId", "sourceId", "sourceRevision", "payloadSha256", "excerptSha256"] as const;
const record = (x: unknown): x is Record<string, unknown> =>
  !!x && typeof x === "object" && !Array.isArray(x);
const exact = (x: Record<string, unknown>, keys: readonly string[]) =>
  Object.keys(x).length === keys.length && keys.every((key) => Object.hasOwn(x, key));
const matches = (x: unknown, regex: RegExp): x is string =>
  typeof x === "string" && regex.exec(x)?.[0] === x;
const text = (x: unknown, max: number): x is string =>
  typeof x === "string" && !!x.trim() && x.length <= max;
const ref = (x: unknown): x is SharedCatalogCitationRef =>
  record(x) && exact(x, REF_KEYS) && matches(x.chunkId, UUID) &&
  matches(x.sourceId, IDENT) && matches(x.sourceRevision, IDENT) &&
  matches(x.payloadSha256, SHA) && matches(x.excerptSha256, SHA);
const sameRef = (a: SharedCatalogCitationRef, b: SharedCatalogCitationRef) =>
  REF_KEYS.every((key) => a[key] === b[key]);
type Retriever = Pick<ReturnType<typeof createSharedCatalogRetriever>, "retrieve" | "openCitation">;

/** Never construct this from arbitrary HTTP body fields. Trusted gateway owns
 * session/owner, bounded deadline and stable idempotency ID for the invocation.
 * Replaying the same ID must never yield another durable reservation. */
export type SharedProviderInvocation = {
  invocationId: string;
  expiresAtMs: number;
  signal?: AbortSignal;
};
export type SharedProviderReservationBinding = {
  invocationId: string;
  expiresAtMs: number;
  authorization: SharedProviderAuthorization;
  bindingSha256: string;
};
export type SharedProviderPermit = {
  reservationId: string;
  invocationId: string;
  expiresAtMs: number;
  bindingSha256: string;
  state: "reserved" | "consumed" | "settled";
};
/** Integration contract, not proof of a deployed budget implementation.
 * reserve: atomically admit one stable invocation ID (reject replay), bind
 * owner, exact source/rights/consent, expiry, and enforce durable quotas.
 * consume: transactionally re-check auth.uid, active session/consent/epoch,
 * exact current source revision & payload/excerpt hashes, DeepSeek-specific
 * grant revisions, expiry, admission and quota. Compare-and-set one reserved
 * row once, charge even on timeout/invalid provider output.
 * settle: bookkeeping only; never refund or reopen a consumed/uncertain
 * reservation. Failed/abandoned reservations expire server-side; no retries.
 * A database implementation with concurrent/replay tests is required before
 * enabling any actual route; a fixture port or in-memory Set is not sufficient.
 */
export type SharedProviderReservationPort = {
  reserve(binding: SharedProviderReservationBinding, signal: AbortSignal): Promise<unknown>;
  consume(binding: SharedProviderReservationBinding, reservationId: string, signal: AbortSignal): Promise<unknown>;
  settle(
    binding: SharedProviderReservationBinding, reservationId: string,
    observedSelection: boolean, signal: AbortSignal,
  ): Promise<unknown>;
};
type Options = {
  enabled?: boolean;
  configuredModel?: string;
  providerKey?: string;
  retriever?: Retriever;
  authorizeProvider?: (request: SharedProviderAuthorizationRequest, signal: AbortSignal) => Promise<unknown>;
  reservations?: SharedProviderReservationPort;
  fetcher?: typeof fetch;
  diagnostic?: (category: SharedDeepSeekDiagnostic) => void;
  now?: () => number;
};
const missing = (): SharedSynthesisReply => ({
  grounding: "insufficient_evidence",
  text: "Chưa đủ nguồn được phép để tổng hợp câu trả lời.",
  citations: [],
});

/** Normalize fresh server proof to an exact immutable binding, not merely the
 * caller's asserted permission. The pure selector also independently checks it. */
function copyAuthorization(
  proof: unknown, req: SharedProviderAuthorizationRequest,
): SharedProviderAuthorization | undefined {
  if (!record(proof) || !exact(proof, [
    "model", "rightsScope", "accountEpoch", "consentVersion", "consentCurrent", "grants",
  ]) || req.model !== MODEL || req.rightsScope !== SCOPE ||
    proof.model !== MODEL || proof.rightsScope !== SCOPE ||
    proof.consentCurrent !== true || !matches(proof.accountEpoch, IDENT) ||
    !matches(proof.consentVersion, IDENT) || !Array.isArray(proof.grants) ||
    req.references.length < 1 || req.references.length > 3 ||
    proof.grants.length !== req.references.length) return undefined;
  const grants: SharedProviderAuthorization["grants"][number][] = [];
  for (let i = 0; i < req.references.length; i++) {
    const r = req.references[i];
    const grant: unknown = proof.grants[i];
    if (!ref(r) || !record(grant) ||
      !exact(grant, ["reference", "rightsReference", "rightsRevision", "allowed"]) ||
      !ref(grant.reference) || !sameRef(r, grant.reference) || grant.allowed !== true ||
      !text(grant.rightsReference, 300) || !matches(grant.rightsRevision, IDENT)) return undefined;
    grants.push({
      reference: {
        chunkId: r.chunkId, sourceId: r.sourceId, sourceRevision: r.sourceRevision,
        payloadSha256: r.payloadSha256, excerptSha256: r.excerptSha256,
      },
      rightsReference: grant.rightsReference, rightsRevision: grant.rightsRevision, allowed: true,
    });
  }
  if (new Set(grants.map((g) => g.reference.chunkId)).size !== grants.length) return undefined;
  return {
    model: MODEL, rightsScope: SCOPE, accountEpoch: proof.accountEpoch,
    consentVersion: proof.consentVersion, consentCurrent: true, grants,
  };
}
function permit(
  raw: unknown, binding: SharedProviderReservationBinding,
  state: SharedProviderPermit["state"], reservationId?: string,
): SharedProviderPermit | undefined {
  if (!record(raw) || !exact(raw, ["reservationId", "invocationId", "expiresAtMs", "bindingSha256", "state"]) ||
    !matches(raw.reservationId, UUID) || (reservationId && raw.reservationId !== reservationId) ||
    raw.invocationId !== binding.invocationId || raw.expiresAtMs !== binding.expiresAtMs ||
    raw.bindingSha256 !== binding.bindingSha256 || raw.state !== state) return undefined;
  return {
    reservationId: raw.reservationId, invocationId: binding.invocationId,
    expiresAtMs: binding.expiresAtMs, bindingSha256: binding.bindingSha256, state,
  };
}
const copy = <T>(x: T): T => structuredClone(x);
const same = (a: unknown, b: unknown): boolean => JSON.stringify(a) === JSON.stringify(b);

export function createSharedProviderRuntime({
  enabled = false, configuredModel, providerKey, retriever, authorizeProvider,
  reservations, fetcher = fetch, now = Date.now, diagnostic,
}: Options = {}) {
  // Local concurrent duplicate guard only; durable reserve/consume is mandatory.
  const inFlight = new Set<string>();
  return {
    async synthesize(query: unknown, invocation: SharedProviderInvocation): Promise<SharedSynthesisReply> {
      if (!enabled || configuredModel !== MODEL || !providerKey || providerKey.length > 4096 ||
        /\s/.test(providerKey) || !retriever || !authorizeProvider || !reservations ||
        typeof reservations.reserve !== "function" || typeof reservations.consume !== "function" ||
        typeof reservations.settle !== "function" || !invocation ||
        !matches(invocation.invocationId, UUID) || !Number.isSafeInteger(invocation.expiresAtMs) ||
        invocation.signal?.aborted || inFlight.has(invocation.invocationId)) return missing();
      const current = now();
      const remaining = invocation.expiresAtMs - current;
      if (!Number.isFinite(current) || remaining <= 0 || remaining > 12000) return missing();
      const deadline = AbortSignal.timeout(Math.ceil(remaining));
      const signal = invocation.signal ? AbortSignal.any([deadline, invocation.signal]) : deadline;
      const invocationId = invocation.invocationId;
      const expiresAtMs = invocation.expiresAtMs;
      inFlight.add(invocationId);
      let initial: SharedProviderAuthorization | undefined;
      let initialRequest: SharedProviderAuthorizationRequest | undefined;
      let selectionCount = 0;
      try {
        const transport = createExactDeepSeekSelectionTransport({
          enabled: true, configuredModel: MODEL, key: providerKey, fetcher, diagnostic,
        });
        const authorize = async (request: SharedProviderAuthorizationRequest, s: AbortSignal) => {
          const normalized = copy(request);
          const raw = await withinSignal(() => authorizeProvider(copy(normalized), s), s);
          return s.aborted ? undefined : copyAuthorization(raw, normalized);
        };
        const synthesis = createSharedGroundedSynthesis({
          enabled: true, configuredModel: MODEL, retriever,
          authorizeProvider: async (request) => {
            if (signal.aborted || now() >= expiresAtMs) return undefined;
            const proof = await authorize(request, signal);
            if (!proof) return undefined;
            if (!initial) {
              initial = copy(proof);
              initialRequest = copy(request);
            } else if (!same(request, initialRequest) || !same(proof, initial)) return undefined;
            return copy(proof);
          },
          selectExtracts: async (request: SharedSelectionRequest, providerSignal: AbortSignal) => {
            if (++selectionCount !== 1 || !initial || !initialRequest || signal.aborted ||
              providerSignal.aborted || request.excerpts.length !== initialRequest.references.length ||
              !request.excerpts.every((e, i) => sameRef(e.reference, initialRequest!.references[i]))) return undefined;
            const attemptSignal = AbortSignal.any([signal, providerSignal]);
            const firstProof = copy(initial);
            const proofRequest = copy(initialRequest);
            const material = {
              invocationId, expiresAtMs, authorization: firstProof,
            };
            const binding: SharedProviderReservationBinding = {
              ...material, bindingSha256: await sha256Utf8(JSON.stringify(material)),
            };
            let reserved: SharedProviderPermit | undefined;
            let selected: SharedSelectionResponse | undefined;
            let settlementOk = false;
            try {
              selected = await transport.selectExtracts(request, attemptSignal, async (duringMetadata) => {
                // Metadata handshake has completed without source disclosure.
                if (duringMetadata.aborted || now() >= expiresAtMs) return false;
                const latest = await authorize(proofRequest, duringMetadata);
                if (!latest || !same(latest, firstProof) || duringMetadata.aborted ||
                  now() >= expiresAtMs) return false;
                const rawReservation = await withinSignal(
                  () => reservations.reserve(copy(binding), duringMetadata), duringMetadata,
                );
                reserved = permit(rawReservation, binding, "reserved");
                if (!reserved || duringMetadata.aborted || now() >= expiresAtMs) return false;
                const id = reserved.reservationId;
                const rawConsumption = await withinSignal(
                  () => reservations.consume(copy(binding), id, duringMetadata), duringMetadata,
                );
                return !!permit(rawConsumption, binding, "consumed", id) &&
                  !duringMetadata.aborted && now() < expiresAtMs;
              });
            } finally {
              // If reserve/consume was delayed beyond deadline, its durable TTL
              // owns cleanup. Never retry or refund an ambiguous consumption.
              if (reserved) {
                const cleanupSignal = AbortSignal.any([attemptSignal, AbortSignal.timeout(1000)]);
                const id = reserved.reservationId;
                const rawSettlement = await withinSignal(
                  () => reservations.settle(copy(binding), id, !!selected, cleanupSignal), cleanupSignal,
                );
                settlementOk = !!permit(rawSettlement, binding, "settled", id);
              }
            }
            return !attemptSignal.aborted && settlementOk && now() < expiresAtMs ? selected : undefined;
          },
        });
        // Also bound a stalled retriever/authorization dependency. The pure
        // selector sees the same abort and declines any late provider dispatch.
        const result = await withinSignal(() => synthesis.synthesize(query, signal), signal);
        return !signal.aborted && now() < expiresAtMs ? result ?? missing() : missing();
      } catch {
        return missing();
      } finally {
        inFlight.delete(invocationId);
      }
    },
  };
}
