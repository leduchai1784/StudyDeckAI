import { type ChunkBinding, createSharedCatalogRetriever, MAX_SHARED_APPROVED_CHUNKS } from "./shared_catalog_rag.ts";

/** Trusted request composition only. Pass a fresh caller-JWT Supabase client;
 * never a service-role client, HTTP-supplied transport or shared session.
 * RPCs themselves run SECURITY INVOKER and enforce auth.uid/current consent.
 * This adapter is not imported by a deployed Edge route.
 */
export type SharedCatalogCallerRpc = {
  rpc(name: "shared_rag_manifest_v1" | "shared_rag_read_exact_v1",
    args?: Record<string, unknown>): PromiseLike<{ data: unknown; error: unknown }>;
};

const keys: readonly (keyof ChunkBinding)[] = [
  "namespace", "courseId", "lessonId", "vocabularyId", "sourceId",
  "sourceRevision", "releaseSha256", "chunkId", "locator", "payloadSha256",
  "excerptSha256",
];

export function createSupabaseSharedCatalogRetriever(caller: SharedCatalogCallerRpc, publicExamples=false) {
  async function loadApproved() {
    const response = await caller.rpc("shared_rag_manifest_v1");
    if (response.error || !Array.isArray(response.data) ||
      response.data.length > MAX_SHARED_APPROVED_CHUNKS) return [];
    return response.data;
  }

  async function readExact(bindings: readonly ChunkBinding[]) {
    if (!bindings.length || bindings.length > MAX_SHARED_APPROVED_CHUNKS) return [];
    // Rebuild the exact fixed-shape parameter object, never forward query text
    // or extra keys. The contract validated these bindings and SQL rechecks.
    const p_bindings = bindings.map((binding) => Object.fromEntries(
      keys.map((key) => [key, binding[key]]),
    ));
    const response = await caller.rpc("shared_rag_read_exact_v1", { p_bindings });
    if (response.error || !Array.isArray(response.data) ||
      response.data.length !== bindings.length) return [];
    return response.data;
  }
  return createSharedCatalogRetriever({ loadApproved, readExact, publicExamples });
}
