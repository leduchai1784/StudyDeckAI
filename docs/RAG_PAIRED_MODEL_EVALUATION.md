# RAG Tutor — paired Gemini / DeepSeek Flash evidence-selection protocol

## Scope and frozen labels

The current pilot is not a general free-form RAG/embedding system. It retrieves **one of three StudyDeck-authored original notes** by its fixed alias, and the production adapter accepts only the exact expected source sections for nine canonical questions. The rest either show a related excerpt explicitly not an answer or abstain. No imported/private/learner/answer-key content is used.

[Fixed cases](../tool/rag-paired-eval/fixed_cases.synthetic.json) were defined before executing the harness: 13 technical cases, 9 source-answerable aliases (12 required sections) and 4 abstention cases (missing source, ambiguous source, noncanonical input with synthetic private marker, instruction-like input). Duplicate aliases intentionally share a source; they are fixture regression, not independent expert-reviewed held-out learner questions. Do not change ground truth after seeing model runs; publish a new version and track the old results separately. The report hashes the complete fixture JSON and exact three-note corpus (canonical object serialization), and records requested model aliases, repetitions, and provider build IDs unverified.

The paired harness reuses the existing `deepSeekExtract` implementation for both models. A **wire-shape bridge only** converts the identical canonical system prompt and user source sections/question to Gemini generateContent format, then converts its JSON response shape back for the identical gate. Before the gate, it independently counts raw structured selection correctness against the fixture's expected source/index labels; after the gate it checks the actual rendered answer and citation text against exactly the released evidence, or the correctly labelled fallback. This separates model selection quality from the deterministic guard. Both use 128 output tokens and JSON-oriented responses; provider defaults/metadata/DeepSeek thinking-disabled behavior differ, and are not an identical model configuration. Current requested aliases are `deepseek-flash` and gateway default `gemini-3.5-flash-lite`; a live model build is not assumed.

## Run and metrics

`npm exec --yes --package=deno@2.5.6 -- deno test tool/rag-paired-eval`

The CI command has no network permissions. Mock transports test both API wire formats, identical canonical prompts/sources, strict guard, failure/false evidence, abstention, no credential/query leakage, and p50/p95 calculation on an intentionally simulated clock. **Do not report mock scores or simulated times as actual model quality or latency.** The [closed report schema](../tool/rag-paired-eval/report.v1.schema.json) records only counts, case IDs, safe enums, exact fixture/corpus hashes and per-call timings. It rejects additional raw prompt/token fields.

| Metric | Numerator / denominator and interpretation |
|---|---|
| Correct retrieval classification | Correct source ID, or no source when expected / all cases. Shared deterministic retrieval, not dependent on model. |
| Raw exact selections | Answerable cases with correct source and exactly the required sections / answerable cases (9 per repetition). Captures the model output before the strict gate. |
| Supported section precision | Number of correctly selected sections on the expected source / all structurally valid selected sections for answerable cases. Wrong source contributes zero correct. Null when no sections selected. Invalid provider responses reported separately. |
| Supported section recall | Correctly selected sections / required sections (12 per repetition), including failures in denominator. A raw valid but missing section lowers recall. |
| Exact source-quote coverage | Final exact quote AND identical opened citation on expected source / answerable cases. Related-only fallback does not count as a successful answer. |
| Correct abstention | Negative cases giving expected missing or related-only result **without provider request** / 4 negative cases per repetition. Record any negative provider request separately; the safe system should not send private/noncanonical user text or leak material. |
| Provider failure | HTTP errors, transport errors and invalid response counts; answerable fallback and unexpected final output recorded separately. |
| Latency p50 / p95 | Nearest-rank percentiles over requests actually sent, including failures; measured transport and bounded body read/normalization, excluding UI/login/retrieval and no-provider cases. Report sample count. No latency value for an empty sample. |

Ratios use 0–1 scale, round to 3 decimal places, and retain all counts. No claim of linguistic faithfulness, vector retrieval quality, user learning improvement, or broader corpus coverage is supported by this small fixed selection task. Related-only evidence is not a model-generated answer.

## Later real paired run (not executed here)

After explicit authorization for both provider calls, prepare trusted in-process transports that attach existing secrets directly to each provider request outside the harness; no real key passed through the fixture, logs, command line, report, browser or adapter bridge. Do not expose a new endpoint or change existing Tutor configuration. The core paired runner has no direct fetch/environment/CLI live path. The separate [fixed operator runner](RAG_PAIRED_OPERATOR_RUNBOOK.md) offers a one-invocation, explicitly authorized local command without an endpoint; `authorized_provider` mode requires the separate internal permission flag. Real transport setup must enforce verified consent/quotas, restrict endpoint, and record actual returned model-build metadata only if provider confirms it, without changing the source/case labels. The report's build verification flag remains false until there is independent evidence. Tests use `mock` mode only.

The fixed operator runner caps one invocation at one repetition (9 requests/model, maximum 18 total; plus 8 combined negative no-call evaluations). Any larger experimental protocol (e.g. 3 repetitions) requires fresh separately reviewed scope/budget and a separate change; do not retry only failed cases to inflate results. Provider order alternates across cases/repetitions. Run both on identical frozen corpus and prompt, report counts/repeats/failures and p50/p95. Keep actual account-scoped RAG beta and ordinary Gemini chat regression separate; no deployment, setting or secret change here.
