import {createSharedCatalogRetriever} from "./shared_catalog_rag.ts";
export type SharedCatalogCallerRpc = {rpc(name:"shared_rag_manifest_v1"|"shared_rag_read_exact_v1",args?:Record<string,unknown>):PromiseLike<{data:unknown;error:unknown}>};
export function createSupabaseSharedCatalogRetriever(_caller: SharedCatalogCallerRpc){return createSharedCatalogRetriever();}
