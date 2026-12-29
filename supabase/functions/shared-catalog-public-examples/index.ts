import {createSharedCatalogLookupHandler} from "../_shared/shared_catalog_rag_handler.ts";
Deno.serve(createSharedCatalogLookupHandler({publicExamples:true}));
