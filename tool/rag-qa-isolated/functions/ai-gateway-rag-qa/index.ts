import { createIsolatedRagQaHandler } from './qa_handler.ts';
Deno.serve(createIsolatedRagQaHandler());
