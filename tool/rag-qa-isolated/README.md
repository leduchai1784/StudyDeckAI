# Isolated Tutor Web verification

Verification branch only. This directory is outside the normal Supabase functions tree and is not deployable by the standard app automation. No production function, flags, redirect, or credential values are changed by this branch.

Run candidate Web code on the existing project Site URL if verified exactly `http://localhost:3000`:

```sh
flutter run -d web-server --web-hostname localhost --web-port 3000 --dart-define=ENABLE_TUTOR_RAG=true --dart-define=STUDYDECK_RAG_QA_ISOLATED=true
```

The existing sign-in stays native to the browser. Do not copy authenticated URLs, tokens, cookies, HAR fixtures, keys, or learner IDs. A real test requires an independently authorized administrator to stage only the function named `ai-gateway-rag-qa` on the existing project and configure `ENABLE_TUTOR_RAG_QA=true` with precisely one verified test-user ID under `TUTOR_RAG_QA_USER_ID`. The existing server credential named `API_TUTOR` remains server-side. Do not overwrite or redeploy `ai-gateway` from this branch. The isolated function rejects non-localhost origins and all operations other than RAG; ordinary chat retains the existing gateway. The browser origin restriction is defense in depth, not a substitute for verified account allowlisting. Authentic RAG QA uses the existing quota/consent RPC of the designated account.

The build remains unpublished. A successful opt-in Web build, fake provider response, or excerpt-only fallback is not proof of real Google login, DeepSeek generation, or opening a citation after sign-in.
