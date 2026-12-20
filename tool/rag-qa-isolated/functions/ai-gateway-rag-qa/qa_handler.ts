import { createHandler } from './handler.ts';

type Environment = (name: string) => string | undefined;
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Only the isolated function consults these private configuration names.
export function createIsolatedRagQaHandler({
  env = name => Deno.env.get(name),
  fetcher = fetch,
  production = false,
}: { env?: Environment; fetcher?: typeof fetch; production?: boolean } = {}) {
  return createHandler({
    fetcher,
    origin: production ? 'https://studydeck-ai-omega.vercel.app' : undefined,
    env(name) {
      switch (name) {
        case 'ENABLE_TUTOR_RAG':
          return env('ENABLE_TUTOR_RAG_QA') === 'true' ? 'true' : undefined;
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
