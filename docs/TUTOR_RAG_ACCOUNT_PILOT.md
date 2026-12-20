# Account-scoped production Tutor pilot

The canonical Web UI probes the isolated `ai-gateway-rag-pilot` Edge Function after sign-in. The handler verifies the current Supabase user, compares one private configured UUID, and only then exposes the entry. Use the existing production OAuth redirect. Preview, mobile, an unavailable or expired function, and other accounts have no entry. Regular Gemini stays on `ai-gateway`; do not replace it during deployment.

Deploy the separate adapter from `tool/rag-qa-isolated/functions/ai-gateway-rag-qa/qa_handler.ts`, calling `createIsolatedRagQaHandler({production: true, env: privateConfiguration})`. Use one private test account, a finite expiry, and the existing `API_TUTOR` secret, without adding account IDs or credentials to the repository. Verify anonymous and other-account denial, then the Google login, a grounded answer and expanded source on the approved account. Remove only the temporary pilot function when done or at expiry.
