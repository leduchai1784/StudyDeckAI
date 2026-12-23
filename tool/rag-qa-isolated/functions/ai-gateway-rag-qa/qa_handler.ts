import { createHandler } from './handler.ts';

type Environment = (name: string) => string | undefined;
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Only the isolated function consults these private configuration names.
export function createIsolatedRagQaHandler({
  env = name => Deno.env.get(name),
  fetcher = fetch,
  production = false,
  now = Date.now,
}: { env?: Environment; fetcher?: typeof fetch; production?: boolean; now?: () => number } = {}) {
  // Production grants expire even if an operator forgets to remove the function.
  // Only a finite canonical UTC timestamp is accepted; local QA stays unchanged.
  const active = () => {
    if (env('ENABLE_TUTOR_RAG_QA') !== 'true') return false;
    if (!production) return true;
    const raw = env('TUTOR_RAG_QA_EXPIRES_AT') ?? '';
    if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/.test(raw)) return false;
    const expiry = Date.parse(raw);
    return Number.isFinite(expiry) && new Date(expiry).toISOString() === raw.replace('Z', '.000Z') && expiry > now();
  };
  return createHandler({
    fetcher,
    origin: production ? 'https://studydeck-ai-omega.vercel.app' : undefined,
    env(name) {
      switch (name) {
        case 'ENABLE_TUTOR_RAG':
          return active() ? 'true' : undefined;
        case 'TUTOR_RAG_TEST_USER_IDS': {
          const id = env('TUTOR_RAG_QA_USER_ID')?.trim();
          return id && uuid.test(id) ? id : undefined;
        }
        case 'SUPABASE_URL':
        case 'SUPABASE_ANON_KEY':
        case 'API_TUTOR':
          return env(name);
        default:
          return undefined;
      }
    },
  });
}
