# Local Phase 2 security gateway

This is security infrastructure, not an AI service. Repository audit found Python tool scripts but no existing FastAPI/Flask/HTTP server to extend. FastAPI is the only new server framework. No database, cloud, Flutter or real provider integration is enabled.

Python 3.11. Direct runtime and test dependencies are pinned to versions already installed and locally tested; no download or global package mutation was needed. Transitive packages are not a complete deployment lock; deployment needs a separately reviewed lock/security audit.

From repository root:

```powershell
python -m pytest backend/tests -q -p no:cacheprovider
```

If a fresh environment is needed, create a venv under `scratch/phase2-gateway-venv` and install `backend/requirements-test.txt` there; obtain download approval if required. Never install into Flutter/tool environments implicitly.

For local execution, supply `SUPABASE_JWT_ISSUER=https://sxrbxlsuuqidjrpgzxwb.supabase.co/auth/v1` and `GATEWAY_PROVIDER_KEY` through process environment/secret manager. Do not put real keys in commands, Git, reports or client configuration. Missing/invalid config aborts lifespan startup with a constant message. Key presence is only a fail-closed configuration prerequisite, not evidence of rotation or provider validity. There is intentionally no provider adapter.

```powershell
python -m uvicorn backend.gateway:app --host 127.0.0.1 --port 8000 --workers 1 --no-access-log --limit-concurrency 32 --timeout-keep-alive 5
```

Do not expose this local server publicly. Uvicorn concurrency bounds are part of the local operating contract. Access logging is disabled to avoid path/user identifier logging. Application logs use only fixed event/error codes; never tokens, headers, request bodies, keys, exception text or stack traces. Operators must independently configure reverse-proxy/platform logs and TLS before any deployment.

`GET /health` only reports process liveness. `GET /ready` always returns 503 because there is no approved provider adapter. Neither performs network calls or exposes configuration. API documentation endpoints are disabled. No arbitrary URL/model/provider operation is accepted.

`POST /v1/diagnostic/{owner UUID}` accepts only `{"operation":"security_probe"}` with Bearer token and an `Idempotency-Key` of 8â€“64 ASCII alphanumeric/underscore/hyphen characters. UUID path is an authorization assertion, never identity authority: it must equal verified JWT subject. Body extra fields including `user_id` are rejected. Production diagnostic returns sanitized 503, never fake AI output. Only automated tests inject a probe callable; no environment switch exposes it.

JWT: fixed RS256/ES256 allowlist, signature, required exp/iat/sub/iss/aud, exact configured issuer and authenticated audience, authenticated role, nonanonymous UUID subject. JWKS is derived exclusively from issuer; token jku/jwk/x5u/crit rejected. HTTPS-only Supabase issuer shape, no HTTP redirects, 2-second HTTP timeout, 64 KiB JWKS cap, 32-key cap, 60-second refresh/negative-cache interval. Unknown key is denied; key rotation may be denied until refresh. No HS256 fallback. Legacy symmetric Supabase JWT acceptance is intentionally unsupported pending Phase 3 verification.

Limits: 4 KiB body including streamed bodies; aggregate headers 12 KiB; bearer 8 KiB; encoded bodies rejected; request 15-second application deadline; JWKS verification and injectable diagnostic each bounded, no retry. Local per-user fixed window 10 requests/60 seconds. Atomic in-process idempotency: same user/key replay returns cached terminal response, concurrent duplicate 409, failures cached too; five-minute retention. Rate and idempotency maps capped at 10,000 entries, capacity fails closed. These controls reset on restart and do not span workers, hosts or deployments. They are not durable project budget enforcement. Do not enable paid operations before shared atomic quota/idempotency/budget design is accepted. Stream transport/disconnect and process-level resource limits also require server/proxy acceptance.

Tests use newly generated local RSA private keys and real signed tokens, with mocked JWKS HTTP transport and injected provider probes. They do not claim actual Supabase-issued JWT/OAuth, cloud RLS, provider behavior, billing, device or deployment acceptance. No real provider call or network cost occurs in tests. Owner has explicitly confirmed all historically exposed LLM keys revoked/rotated; this is owner-confirmed, not independently provider-verified. Phase 2 still requires owner acceptance; unavailable real identity acceptance remains a Phase 3 dependency for owner decision.

Official APIs consulted: [PyJWT decode/JWK reference](https://pyjwt.readthedocs.io/en/stable/api.html), [FastAPI lifespan](https://fastapi.tiangolo.com/advanced/events/), [lifespan testing](https://fastapi.tiangolo.com/advanced/testing-events/). Installed API signatures were inspected; algorithms are validated explicitly and the raw public key is passed to decode rather than trusting a token/JWK-selected algorithm.

Review hardening: signed NumericDate exp/iat and optional nbf must be JSON integer/float (not bool/string/null), finite and valid against current time. JWKS failures are negative-cached as 503 auth_unavailable; a successful JWKS fetch with unknown kid returns 401. Zero retries. Tests include ES256 signature acceptance/rejection, ASGI multi-chunk oversized body without Content-Length, aggregate headers, malformed/oversized/redirect/unknown-kid JWKS and cached failure classification. No severe unhandled finding identified in this bounded local review; actual Supabase JWT acceptance remains unverified Phase 3 work. LOCAL single-process quota must never authorize paid-operation enablement before durable atomic budget and idempotency acceptance. No production-readiness claim.
