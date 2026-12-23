// Copy as index.ts in the isolated production pilot bundle ONLY.
// Never deploy this entrypoint under the ordinary ai-gateway slug.
import { createIsolatedRagQaHandler } from './qa_handler.ts';

Deno.serve(createIsolatedRagQaHandler({ production: true }));
