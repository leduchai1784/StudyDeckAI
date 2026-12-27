# Fixed paired RAG evaluation — operator-only runbook

**No live provider call or deployment has been executed here.** The fixture is pinned to the #102 hashes and the complete frozen three-note V1 StudyDeck corpus. Runtime corpus V2 adds four retrieval-only original notes; their separate manifest and technical tests are in [RAG_CORPUS_V2.md](RAG_CORPUS_V2.md). The paired operator explicitly selects V1 and neither the fixture nor pinned V1 hash is changed; V2 is not an expanded provider-evaluation budget. The executable is a local one-run command, not an Edge Function/HTTP service or new production route.

## Dry-run, always safe

```sh
npm exec --yes --package=deno@2.5.6 -- deno run tool/rag-paired-eval/operator_runner.ts
```

No environment or network permissions. Reports fixture/corpus SHA256, 13 fixed cases, 9 answerable and 4 abstention cases, one repetition, maximum 9 HTTP attempts per provider (18 total), 100-second total timeout, zero calls made. A changed fixture/corpus hash fails before credential access. No learner prompts, synthetic answers as real evidence, or key output.

## One local provider evaluation: authorization required

Use only a **trusted operator process already provisioned with the existing secrets** API_TUTOR and GEMINI_API_KEY (optional pre-existing GEMINI_MODEL or gateway default). Do not copy, retrieve, display, paste, export, or regenerate the Supabase secrets to run this. Confirm authorization for exactly 18 attempted model calls and bounded input/output budget, no retries, before executing. Deno permission scope is limited to the two known HTTPS provider hosts and these existing names:

```sh
deno run \
  --allow-env=API_TUTOR,GEMINI_API_KEY,GEMINI_MODEL \
  --allow-net=api.deepseek.com:443,generativelanguage.googleapis.com:443 \
  tool/rag-paired-eval/operator_runner.ts --run-fixed-once
```

Verify the already installed Deno binary is version 2.5.6 before injecting secrets. Do not run npm install/npm exec or fetch tooling in the credential-bearing operator process. The program does not load dotenv/files, prompt for credentials, enumerate environment, or accept arbitrary arguments/questions/IDs/URLs/repetitions. It rejects invalid/missing key/model configuration without revealing it. A process is one invocation, including failures; a new invocation requires new authorization. The guard is local, not a distributed one-run lock. No retries on HTTP/transport/invalid results. Endpoint and request count limits hold even during failure, no cross-provider credential forwarding, redirect forbidden. Existing paired extractor imposes 4.5-second per-provider request limit; transport also combines the 100-second overall deadline. If overall aborts, later bridge attempts do not send HTTP.

Output is a single sanitized aggregate JSON object (schemaVersion rag-paired-operator-aggregate.v1) or generic error code. The aggregate contains hashes, requested model aliases, unverified provider build flag, measurement mode, repetition and fixed corpus sizes, actual HTTP fetch invocation counts, latency scope, aggregate metrics and completion/abort status. It excludes raw responses, individual trials, prompt text, account IDs and credentials. metrics.providerCalls counts harness bridge invocations; httpFetchAttempts counts actual fetch invocations, which can be fewer on abort. Do not claim a completed evaluation if status=aborted; a completed run may include provider failures and fallback. Report requested model aliases, not a specific upstream build unless independently verified.

## If keys are stored only in Supabase Edge Secrets (current project)

The local command is **not executable with Supabase-only secrets without a secure server-side operator environment**. The dashboard does not provide a safe local credential injection channel in this workflow, and this runbook does not authorize exporting values. No public test endpoint, no new secret/config, no temporary Edge deployment is created by this patch.

A separately approved future temporary Edge evaluation, if needed, must use these explicit controls:

1. Existing project sxrbxlsuuqidjrpgzxwb, distinct temporary slug (e.g. ai-rag-paired-operator-qa), never ai-gateway or ai-gateway-rag-pilot. Record current function inventory and cleanup/rollback scope. Use only server-resident API_TUTOR/GEMINI_API_KEY/GEMINI_MODEL, no changes to their values. The evaluation code must remain separate from the learner-facing gateway.
2. Keep JWT verification and additionally verify bearer token against Supabase Auth as the isolated pilot does. Require a known approved operator UUID, a distinct authorization for the fixed 18-call budget, strict UTC finite expiry and current consent; never accept client/model-supplied owner, prompt, source, repetitions, key or run ID. No anonymous/service-role shortcut. Accept one fixed operation only; no arbitrary HTTP model proxy.
3. **Durable atomic one-run admission is mandatory before any paid call.** One isolated Edge process's memory does not cap requests across instances. Existing reserve_ai_chat_request is a per-learner chat reservation (3 recent/minute, 10/user/day, 20/global/day in repository migration); it is not a benchmark batch permit. Do not reserve only once and bypass that quota for 18 calls, nor attempt to expand learner limits. A separate approved one-run budget/reservation with replay protection, expiry, and ownership is required. No such evaluation admission service or configuration is supplied here. If there is no authenticated private operator invocation/durable budget control, do not deploy a public endpoint.
4. After a separately reviewed secure invocation path exists, run the exact pinned fixture once with a capped budget; export sanitized aggregate only, no secret/log/response content, no retries. Verify rejected anonymous/other-account/replay/expiry requests cannot call providers, no negative fixture calls, and the ordinary Gemini gateway remains unchanged. If execution aborts, record the incomplete results, do not retry absent new authorization.
5. Disable and remove only the temporary evaluation function/grant immediately after the approved run or expiry; verify original function inventory and no unexpected access. Do not delete or alter existing AI secrets, existing OAuth/RLS or learner records. This cleanup and live deployment would require their separate authorization, not supplied by the present preparation.

The reason for a private operator command instead of a live Edge test now: existing Supabase authentication/quotas are for learner chat, not a metered benchmark batch. Avoiding unauthorized secret extraction and quota bypass is more important than making a test endpoint available. The paired model score remains unmeasured until the approved secure run is possible.
