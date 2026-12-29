# Narrow shared-catalog DeepSeek pilot runtime

This runbook separates historical v1 from the proposed Flash callable v2. It does not grant source/provider rights or enable synthesis; no live results are inferred from the offline fixtures. Existing Supabase project and server-side API_TUTOR only. Ordinary Gemini, learner data/history, and retrieval-only paths are independent.

## Historical v1 (not an activation path)

The original provider SQL and transport used the dated identifier `DeepSeek-V4.1-Flash-1017`. That implementation is retained as historical code/fixture evidence; the dated label is not the current callable API name. Do not use historical configuration or v1 consent to activate v2. Preserve prior records, if any. The v2 migration below deliberately aborts when any v1 provider grant, consent, or ticket exists; a nonempty state needs a separately reviewed retaining migration, never deletion merely to make the migration pass.

## 1. Source-free model metadata preflight

Before any provider-disclosure grant or paid completion, independently verify the current account sees the exact callable `deepseek-flash`. The separate metadata route uses `SHARED_RAG_PREFLIGHT_MODEL=deepseek-flash` and `ENABLE_SHARED_RAG_MODEL_PREFLIGHT=true` within the exact approved QA audience/window and authenticated current session. Existing source-display rights and current general learner consent are distinct from allowing provider synthesis. Metadata preflight requires no provider grant, provider consent, or ticket and sends a fixed GET /models with no learner identity, raw question, source, or paid completion. Do not enable synthesis to perform this step.

The provider's documented served version is `DeepSeek-V4.1-Flash-1214` ([official model pricing](https://api-docs.deepseek.com/quick_start/pricing/)); that is documentary information, not execution proof. The redacted DTO separately reports `model`, `documentedServedVersion`, and listing `status`. A listed callable proves only account availability; if the exact callable is unavailable or absent, stop. Never substitute another model or dated ID.

## 2. Review exact release and source permissions

Only once the live metadata result is `listed`, review the exact candidate SHA, Deno and Flutter gates, disposable migration regression, and independent PostgreSQL session races. Review the exact Word Atlas English example, source revision, release digest, excerpt digest, license/attribution, and the separately authorized provider-disclosure scope. The display grant alone never authorizes provider disclosure. Do not infer actual QA success from offline fixtures. Confirm the release and QA window before proceeding.

## 3. Guarded v2 SQL, no provider grant seeded

With operator authorization, inspect the current provider schema and verify all three provider tables are empty. Then apply the independently reviewed `docs/sql/SHARED_RAG_PROVIDER_FLASH_V2_PROPOSAL.sql` on the already installed historical v1 provider schema. If starting from a fresh project, apply the reviewed empty base proposals in dependency order before the source-free metadata step; never seed any provider grant/consent/ticket until after the verified metadata and v2 migration.

The migration aborts if any historical provider row exists. It changes only empty provider contract constraints and the same RPCs; it does not delete or rewrite records, widen catalog ACL, change learner history, or seed grants. Verify exact constraints, JWT/session validation, forced RLS, and grants after applying. Gateway JWT verification remains on; do not weaken it if deployment rejects a JWT.

## 4. Exact disclosure grant and fresh consent

Only after the guarded v2 SQL succeeds and the operator separately authorizes the exact excerpt's disclosure, configure a single provider grant for `deepseek-flash` and `shared_catalog_deepseek_extract_v2`, binding the exact source revision, payload/field digest and rights revision. Keep QA audience exact and bounded. Set `SHARED_RAG_SYNTHESIS_MODEL=deepseek-flash` and opt in `ENABLE_SHARED_RAG_SYNTHESIS=true` only for this approved pilot; canonical main Web build flags are independent and default off, never Preview.

The learner must accept fresh session-bound `shared-deepseek-v2` consent for the one excerpt before ticket preparation. Existing display rights, general learner consent, or v1 provider consent are insufficient. No source or question may go to DeepSeek before current grant+consent and atomic admission. Synthesis uses the existing private RPC/auth flow, short server-issued tickets, per-account row lock and reserve/consume CAS, 20 issued tickets / 10 consumed reservations per rolling 24h, no refunds for uncertain or failed selection. Ticket proofs include exact model, new scope, grant revision and opaque current session/consent epochs; v1 tickets cannot authorize v2.

## 5. Bounded actual QA and cleanup

The same fixed GET /models checks the exact callable immediately before dispatch. /chat/completions uses `deepseek-flash` with thinking disabled, no tools, bounded 96 tokens, and no fallback. Response `model` must equal the callable, as documented in the [official non-streamed example](https://api-docs.deepseek.com/api/create-chat-completion/). Dated version strings, unexpected identities, invalid selection, stale consent/grant/session, and unsupported questions fail closed. The model receives only the separately permitted English quote, structural field/index and fixed selection instruction, never a raw learner question, identity or source metadata. The DTO distinguishes requested/returned callable and the documented served version; it does not claim the exact dated model was independently observed.

In canonical Web, verify the one supported example question yields the exact attributed text and citation, opens the same source, consumes one receipt, and cannot replay; unsupported question abstains, nonpilot/anonymous/stale-session calls deny, revoke-first prevents subsequent prepare/synthesis, expiry denies both retrieval and synthesis. Separate live evidence from fixtures. Own consent status and revoke remain available after disabling/expiry. Disable the temporary gates and remove only temporary pilot settings/grants at expiry; preserve existing data, secrets, OAuth, Gemini, and audit receipts. Any later ticket cleanup follows the independently documented retention policy and rolling quota window, never migration convenience.

Runtime names: `ENABLE_SHARED_RAG_RETRIEVAL`, `SHARED_RAG_QA_USER_ID`, `SHARED_RAG_QA_ISSUED_AT`, `SHARED_RAG_QA_EXPIRES_AT`, `ENABLE_SHARED_RAG_MODEL_PREFLIGHT`, `SHARED_RAG_PREFLIGHT_MODEL`, `ENABLE_SHARED_RAG_SYNTHESIS`, `SHARED_RAG_SYNTHESIS_MODEL`, plus the existing platform-provided `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and existing `API_TUTOR`. Never expose settings values or credentials in logs or screenshots. Cleanup includes the separate metadata selector/flag, if present.
