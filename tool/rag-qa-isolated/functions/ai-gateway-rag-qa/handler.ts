import { missingTutorEvidence, retrieveTutorNote, tutorExtract } from './tutor_rag.ts';
import { deepSeekExtract } from './tutor_deepseek.ts';

type Options = {
  fetcher?: typeof fetch;
  env?: (name: string) => string | undefined;
  origin?: string;
};
type JsonMap = Record<string, unknown>;
const object = (v: unknown): v is JsonMap => !!v && typeof v === 'object' && !Array.isArray(v);
const headersFor = (origin: string) => ({
  'Content-Type': 'application/json', 'Cache-Control': 'no-store',
  'Access-Control-Allow-Origin': origin,
  'Vary': 'Origin',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
});
const userIdPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
function canUseRag(id: string, env: NonNullable<Options['env']>) {
  if (env('ENABLE_TUTOR_RAG') !== 'true' || !userIdPattern.test(id)) return false;
  const raw = env('TUTOR_RAG_TEST_USER_IDS') ?? '';
  if (!raw || raw.length > 739) return false;
  const ids = raw.split(',').map(value => value.trim());
  return ids.length <= 20 && ids.every(value => userIdPattern.test(value)) &&
    ids.some(value => value.toLowerCase() === id.toLowerCase());
}
class Failure extends Error {
  constructor(public status: number, public code: string) { super(code); }
}
async function json(body: ReadableStream<Uint8Array> | null, limit: number, signal: AbortSignal): Promise<unknown> {
  if (!body) throw new Failure(422, 'invalid_input');
  const reader = body.getReader();
  const cancel = () => { void reader.cancel().catch(() => {}); };
  signal.addEventListener('abort', cancel, { once: true });
  const chunks: Uint8Array[] = [];
  let size = 0;
  try {
    while (true) {
      if (signal.aborted) throw new Failure(504, 'timeout');
      const part = await reader.read();
      if (signal.aborted) throw new Failure(504, 'timeout');
      if (part.done) break;
      size += part.value.length;
      if (size > limit) { cancel(); throw new Failure(413, 'input_too_large'); }
      chunks.push(part.value);
    }
    const data = new Uint8Array(size);
    let offset = 0;
    for (const part of chunks) { data.set(part, offset); offset += part.length; }
    try { return JSON.parse(new TextDecoder().decode(data)); }
    catch { throw new Failure(422, 'invalid_input'); }
  } finally {
    signal.removeEventListener('abort', cancel);
    reader.releaseLock();
  }
}
export function createHandler({ fetcher = fetch, env = name => Deno.env.get(name),
  origin = 'http://localhost:3000' }: Options = {}) {
  const headers = headersFor(origin);
  const reply = (status: number, body: object) => new Response(JSON.stringify(body), { status, headers });
  return async (request: Request): Promise<Response> => {
    if (request.headers.get('Origin') !== origin) {
      return reply(403, { error: 'forbidden' });
    }
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers });
    if (request.method !== 'POST') return reply(405, { error: 'method_not_allowed' });
    const auth = request.headers.get('Authorization') ?? '';
    if (!/^Bearer [A-Za-z0-9_.-]+$/.test(auth) || auth.length > 8192) return reply(401, { error: 'invalid_session' });
    const signal = AbortSignal.timeout(25000);
    try {
      const url = env('SUPABASE_URL');
      const publicKey = env('SUPABASE_ANON_KEY');
      if (!url || !publicKey) throw new Failure(503, 'configuration_unavailable');
      const userHeaders = { apikey: publicKey, Authorization: auth };
      const session = await fetcher(`${url}/auth/v1/user`, { headers: userHeaders, signal, redirect: 'error' });
      if (!session.ok) { await session.body?.cancel(); throw new Failure(session.status >= 500 ? 503 : 401, 'invalid_session'); }
      const user = await json(session.body, 65536, signal);
      if (!object(user) || typeof user.id !== 'string' || user.role !== 'authenticated' || user.is_anonymous === true) throw new Failure(403, 'forbidden');
      const input = await json(request.body, 32768, signal);
      if (!object(input)) throw new Failure(422, 'invalid_input');
      if (input.operation === 'rag_availability' && Object.keys(input).length === 1) {
        return reply(200, { output: { available: canUseRag(user.id, env) } });
      }
      if (input.operation !== 'rag_chat') throw new Failure(422, 'unsupported_operation');
      if (!canUseRag(user.id, env) ||
          Object.keys(input).some(k => !['operation', 'input', 'request_id'].includes(k))) {
        throw new Failure(422, 'unsupported_operation');
      }
      if (typeof input.request_id !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(input.request_id)) throw new Failure(422, 'invalid_request_id');
      const payload = input.input;
      if (!object(payload) || Object.keys(payload).some(k => !['text', 'mode', 'history'].includes(k)) ||
        typeof payload.text !== 'string' || !payload.text.trim() || payload.text.length > 2000 ||
        typeof payload.mode !== 'string' || !/^[a-z_]{1,32}$/.test(payload.mode) ||
        !Array.isArray(payload.history) || payload.history.length > 8) throw new Failure(422, 'invalid_input');
      let chars = payload.text.length;
      for (const message of payload.history) {
        if (!object(message) || !['user', 'assistant'].includes(String(message.role)) ||
          typeof message.text !== 'string' || !message.text.trim() || message.text.length > 2000 ||
          Object.keys(message).some(k => !['role', 'text'].includes(k))) throw new Failure(422, 'invalid_history');
        chars += message.text.length;
      }
      if (chars > 8000) throw new Failure(422, 'input_too_large');
      // Auth.uid(), consent, shared quotas and duplicate protection are atomic.
      // Missing migration denies generation; no in-memory quota fallback.
      const quota = await fetcher(`${url}/rest/v1/rpc/reserve_ai_chat_request`, {
        method: 'POST', headers: { ...userHeaders, 'Content-Type': 'application/json' },
        body: JSON.stringify({ p_request_id: input.request_id }), signal, redirect: 'error',
      });
      if (!quota.ok) { await quota.body?.cancel(); throw new Failure(503, 'quota_unavailable'); }
      const status = await json(quota.body, 1024, signal);
      if (status !== 200) {
        const code = status === 403 ? 'consent_required' : status === 409 ? 'duplicate_request' : status === 429 ? 'rate_limited' : 'quota_unavailable';
        throw new Failure([403, 409, 429].includes(Number(status)) ? Number(status) : 503, code);
      }
      // A grant can expire while the authenticated quota RPC is in flight.
      // Do not start retrieval/provider work under a stale temporary grant.
      if (!canUseRag(user.id, env)) throw new Failure(422, 'unsupported_operation');
      const note = retrieveTutorNote(payload.text);
      if (!note) return reply(200, { output: missingTutorEvidence() });
      const output = await deepSeekExtract({
        key: env('API_TUTOR')?.trim(), note, question: payload.text, fetcher, signal, json,
      });
      // The provider may complete after the temporary pilot expires. Do not
      // release a quote or related source to an account that is no longer allowed.
      if (!canUseRag(user.id, env)) throw new Failure(422, 'unsupported_operation');
      return reply(200, { output: output ?? tutorExtract(note) });
    } catch (error) {
      if (signal.aborted) return reply(504, { error: 'timeout' });
      if (error instanceof Failure) return reply(error.status, { error: error.code });
      return reply(503, { error: 'unavailable' });
    }
  };
}
