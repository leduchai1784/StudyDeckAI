// Operator-only executable for the frozen paired RAG fixture. Not an HTTP
// handler or Supabase deploy entrypoint. No secrets are read on dry-run.
import fixture from './fixed_cases.synthetic.json' with { type: 'json' };
import { evaluatePairedRag, pairedFixtureIdentity, type EvaluationTransport } from './paired_runner.ts';

type Environment = (name: string) => string | undefined;
type Dependencies = { env: Environment; fetcher: typeof fetch; signal?: AbortSignal };
type Failure = { status: 'error'; code: 'invalid_mode' | 'invalid_configuration' |
  'already_used' | 'aborted_before_run' | 'evaluation_failed' };
const fail = (code: Failure['code']): Failure => ({ status: 'error', code });
const pinnedFixture = 'e49ff27073482095e6cd43f0c8a6fa9d7019b3cbfce15f3125eb5aac221938e3';
const pinnedCorpus = 'c7b3b50bd9910f7cf6cfe649d991822b67097dba00cd0726d6d29effe8858951';
const pairLimit = 9;
const totalLimit = 18;
const timeLimitMs = 100000;
const deepEndpoint = 'https://api.deepseek.com/chat/completions';
const answerable = fixture.cases.filter(c => c.kind === 'answerable').length;

function dryRun() {
  return {
    status: 'dry_run', fixtureSha256: pinnedFixture, corpusSha256: pinnedCorpus, fixtureCaseCount: fixture.cases.length,
    answerableCases: answerable, abstentionCases: fixture.cases.length - answerable,
    repetitions: 1, maxRequestsPerProvider: pairLimit, maxTotalRequests: totalLimit,
    totalTimeoutMs: timeLimitMs, providerCallsMade: 0,
    modelsRequested: { deepseek: 'deepseek-flash', gemini: 'existing configured Gemini model or gateway default' },
  } as const;
}
function safeKey(value: string | undefined): string | undefined {
  const key = value?.trim();
  return key && key.length <= 4096 && !/[\x00-\x20\x7f]/.test(key) ? key : undefined;
}

export function createFixedOperator({ env, fetcher, signal: callerSignal }: Dependencies) {
  // Local invocation guard only; never claim this is distributed locking.
  let used = false;
  return async (args: readonly string[]) => {
    const dry = args.length === 0 || (args.length === 1 && args[0] === '--dry-run');
    if (!dry && (args.length !== 1 || args[0] !== '--run-fixed-once')) return fail('invalid_mode');
    try {
      const identity = await pairedFixtureIdentity();
      if (identity.fixtureSha256 !== pinnedFixture || identity.corpusSha256 !== pinnedCorpus ||
          answerable !== pairLimit || identity.fixtureCaseCount !== 13 || identity.corpusNoteCount !== 3)
        return fail('evaluation_failed');
    } catch { return fail('evaluation_failed'); }
    if (dry) return dryRun();
    if (used) return fail('already_used');
    used = true; // A failure cannot be silently retried in this invocation.
    if (callerSignal?.aborted) return fail('aborted_before_run');
    let deepKey: string | undefined;
    let geminiKey: string | undefined;
    let geminiModel: string;
    try {
      deepKey = safeKey(env('API_TUTOR'));
      geminiKey = safeKey(env('GEMINI_API_KEY'));
      geminiModel = env('GEMINI_MODEL') ?? 'gemini-3.5-flash-lite';
    } catch { return fail('invalid_configuration'); }
    if (!deepKey || !geminiKey || !/^gemini-[a-z0-9.-]{1,64}$/.test(geminiModel))
      return fail('invalid_configuration');

    const geminiEndpoint = `https://generativelanguage.googleapis.com/v1beta/models/${geminiModel}:generateContent`;
    const totalTimeout = AbortSignal.timeout(timeLimitMs);
    const overall = callerSignal ? AbortSignal.any([callerSignal, totalTimeout]) : totalTimeout;
    const attempted = { deepseek: 0, gemini: 0 };
    const transport: EvaluationTransport = async (request) => {
      // This transport exists only in this one local invocation. No caller URL,
      // prompt, body, key, repetition count or run ID is accepted from CLI args.
      if (overall.aborted || attempted.deepseek + attempted.gemini >= totalLimit ||
        attempted[request.provider] >= pairLimit) throw new Error('request_cap');
      if ((request.provider === 'deepseek' &&
        (request.url !== deepEndpoint || request.body.model !== 'deepseek-flash')) ||
        (request.provider === 'gemini' && request.url !== geminiEndpoint)) throw new Error('endpoint_denied');
      const signal = AbortSignal.any([overall, request.signal]);
      if (signal.aborted) throw new Error('request_aborted');
      // Count every fetch attempt, including failures, without retries.
      attempted[request.provider]++;
      return fetcher(request.url, {
        method: 'POST', redirect: 'error', signal,
        headers: request.provider === 'deepseek'
          ? { 'Content-Type': 'application/json', Authorization: `Bearer ${deepKey}` }
          : { 'Content-Type': 'application/json', 'x-goog-api-key': geminiKey! },
        body: JSON.stringify(request.body),
      });
    };
    try {
      const report = await evaluatePairedRag({
        mode: 'authorized_provider', permitProviderCalls: true, geminiModel,
        repetitions: 1, transports: { deepseek: transport, gemini: transport },
      });
      // Do not emit per-case trials, prompts, selections, provider error body,
      // tokens, run identity or keys. Retain only aggregate report metadata.
      return {
        status: overall.aborted ? 'aborted' : 'completed',
        schemaVersion: 'rag-paired-operator-aggregate.v1',
        measurementMode: report.measurementMode,
        fixtureSha256: report.fixtureSha256, corpusSha256: report.corpusSha256,
        fixtureCaseCount: report.fixtureCaseCount, corpusNoteCount: report.corpusNoteCount,
        repetitions: report.repetitions, modelsRequested: report.modelsRequested,
        providerBuildIdsVerified: report.providerBuildIdsVerified,
        latencyScope: report.latencyScope,
        httpFetchAttempts: { ...attempted, total: attempted.deepseek + attempted.gemini },
        metrics: report.metrics,
      } as const;
    } catch {
      // Do not propagate transport error strings or partially assembled report.
      return fail('evaluation_failed');
    }
  };
}

if (import.meta.main) {
  // The operator must supply the approved mode and scoped Deno permissions.
  // No environment enumeration, .env read, or credential prompt.
  try {
    const run = createFixedOperator({ env: name => Deno.env.get(name), fetcher: fetch });
    const result = await run(Deno.args);
    console.log(JSON.stringify(result));
    if (result.status !== 'completed' && result.status !== 'dry_run') Deno.exitCode = 1;
  } catch {
    console.log(JSON.stringify(fail('evaluation_failed')));
    Deno.exitCode = 1;
  }
}
