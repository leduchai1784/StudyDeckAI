"""Fail-closed diagnostic gateway. No provider transport is implemented."""

import asyncio
from collections import OrderedDict
from contextlib import asynccontextmanager
from dataclasses import dataclass, field
import hashlib
import json
import logging
import math
import os
import re
import time
from uuid import UUID

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
import httpx
import jwt
from pydantic import BaseModel, ConfigDict, Field

LOG = logging.getLogger("studydeck.security")
ALGORITHMS = ("RS256", "ES256")


@dataclass(frozen=True)
class Settings:
    issuer: str
    provider_key: str = field(repr=False)
    audience: str = "authenticated"
    rate: int = 10
    window: float = 60
    timeout: float = 3

    def __post_init__(self):
        if not re.fullmatch(r"https://[a-z0-9]{20}\.supabase\.co/auth/v1", self.issuer):
            raise ValueError("Invalid gateway configuration")
        if not self.provider_key.strip() or self.audience != "authenticated":
            raise ValueError("Invalid gateway configuration")
        if not 1 <= self.rate <= 100 or not 1 <= self.window <= 3600 or not 0 < self.timeout <= 10:
            raise ValueError("Invalid gateway configuration")

    @classmethod
    def environment(cls):
        return cls(os.environ.get("SUPABASE_JWT_ISSUER", ""),
                   os.environ.get("GATEWAY_PROVIDER_KEY", ""))


class Rejected(Exception):
    def __init__(self, status, code):
        self.status, self.code = status, code


class Verifier:
    """Bounded JWKS retrieval, no redirects, no token-supplied URL or algorithm."""

    def __init__(self, settings):
        self.settings = settings
        self.client = httpx.AsyncClient(timeout=2, follow_redirects=False)
        self.keys = {}
        self.next_refresh = 0.0
        self.auth_unavailable = False
        self.lock = asyncio.Lock()

    async def close(self):
        await self.client.aclose()

    async def key(self, kid, algorithm):
        async with self.lock:
            now = time.monotonic()
            if now >= self.next_refresh:
                # Negative caching also bounds unknown-kid floods per process.
                self.next_refresh = now + 60
                try:
                    async with self.client.stream("GET", self.settings.issuer + "/.well-known/jwks.json") as response:
                        if response.status_code != 200:
                            raise ValueError()
                        body = bytearray()
                        async for chunk in response.aiter_bytes():
                            body.extend(chunk)
                            if len(body) > 65536:
                                raise ValueError()
                    keys = json.loads(body)["keys"]
                    if not isinstance(keys, list) or len(keys) > 32:
                        raise ValueError()
                    parsed = {}
                    for item in keys:
                        if item.get("alg") in ALGORITHMS and item.get("use", "sig") == "sig":
                            parsed[(item["kid"], item["alg"])] = jwt.PyJWK.from_dict(item).key
                    self.keys = parsed
                    self.auth_unavailable = False
                except Exception:
                    self.keys = {}
                    self.auth_unavailable = True
                    raise Rejected(503, "auth_unavailable") from None
            if self.auth_unavailable:
                raise Rejected(503, "auth_unavailable")
            key = self.keys.get((kid, algorithm))
            if key is None:
                raise Rejected(401, "invalid_session")
            return key

    async def verify(self, token):
        try:
            header = jwt.get_unverified_header(token)
            algorithm = header.get("alg")
            kid = header.get("kid")
            if algorithm not in ALGORITHMS or not isinstance(kid, str) or not 1 <= len(kid) <= 128:
                raise ValueError()
            if any(name in header for name in ("jku", "jwk", "x5u", "crit")):
                raise ValueError()
            key = await self.key(kid, algorithm)
            claims = jwt.decode(token, key, algorithms=list(ALGORITHMS),
                                issuer=self.settings.issuer, audience=self.settings.audience,
                                options={"require": ["exp", "iat", "sub", "iss", "aud"],
                                         "verify_exp": False, "verify_iat": False, "verify_nbf": False})
            # Validate signed NumericDates explicitly: bool/string coercion and
            # NaN/infinity must never weaken expiration or future-date checks.
            for name in ("exp", "iat", "nbf"):
                if name in claims:
                    value = claims[name]
                    if type(value) not in (int, float) or not math.isfinite(value):
                        raise ValueError()
            now = time.time()
            if claims["exp"] <= now or claims["iat"] > now or claims.get("nbf", now) > now:
                raise ValueError()
            if claims.get("role") != "authenticated" or claims.get("is_anonymous") is True:
                raise Rejected(403, "forbidden")
            return str(UUID(claims["sub"]))
        except Rejected:
            raise
        except Exception:
            raise Rejected(401, "invalid_session") from None


class Diagnostic(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    operation: str = Field(pattern=r"^security_probe$", max_length=32)


def create_app(settings=None, *, verifier_factory=Verifier, test_probe=None):
    @asynccontextmanager
    async def lifespan(app):
        app.state.settings = settings or Settings.environment()
        app.state.verifier = verifier_factory(app.state.settings)
        app.state.lock = asyncio.Lock()
        app.state.rates = OrderedDict()
        app.state.requests = OrderedDict()
        try:
            yield
        finally:
            await app.state.verifier.close()

    app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)

    @app.exception_handler(Rejected)
    async def rejected(request, exc):
        LOG.info("gateway_rejected status=%d code=%s", exc.status, exc.code)
        return JSONResponse({"error": exc.code}, status_code=exc.status)

    @app.exception_handler(RequestValidationError)
    async def validation(request, exc):
        return JSONResponse({"error": "invalid_input"}, status_code=422)

    @app.middleware("http")
    async def limits(request, call_next):
        # Check bytes before parsing, including streams without Content-Length.
        try:
            async with asyncio.timeout(15):
                if sum(len(k) + len(v) for k, v in request.scope["headers"]) > 12288:
                    return JSONResponse({"error": "headers_too_large"}, status_code=431)
                if request.headers.get("content-encoding", "identity") != "identity":
                    return JSONResponse({"error": "invalid_input"}, status_code=415)
                size = 0
                chunks = []
                async for chunk in request.stream():
                    size += len(chunk)
                    if size > 4096:
                        return JSONResponse({"error": "input_too_large"}, status_code=413)
                    chunks.append(chunk)
                request._body = b"".join(chunks)
                return await call_next(request)
        except TimeoutError:
            return JSONResponse({"error": "request_timeout"}, status_code=504)
        except Exception:
            LOG.error("gateway_internal_error")
            return JSONResponse({"error": "unavailable"}, status_code=503)

    @app.get("/health")
    async def health():
        return {"status": "alive"}

    @app.get("/ready")
    async def ready():
        # Explicitly unavailable: there is no approved production provider adapter.
        return JSONResponse({"status": "unavailable"}, status_code=503)

    @app.post("/v1/diagnostic/{owner}")
    async def diagnostic(owner: UUID, payload: Diagnostic, request: Request):
        auth = request.headers.get("authorization", "")
        if not auth.startswith("Bearer ") or len(auth) > 8192:
            raise Rejected(401, "invalid_session")
        subject = await request.app.state.verifier.verify(auth[7:])
        if subject != str(owner):
            raise Rejected(403, "forbidden")
        key = request.headers.get("idempotency-key", "")
        if not re.fullmatch(r"[A-Za-z0-9_-]{8,64}", key):
            raise Rejected(422, "invalid_input")
        state = request.app.state
        now = time.monotonic()
        identity = (subject, key)
        digest = hashlib.sha256(payload.model_dump_json().encode()).digest()
        async with state.lock:
            for mapping in (state.rates, state.requests):
                for entry in list(mapping):
                    if mapping[entry][0] <= now:
                        del mapping[entry]
            prior = state.requests.get(identity)
            if prior:
                if prior[1] != digest or prior[2] is None:
                    raise Rejected(409, "duplicate_request")
                return JSONResponse(prior[2], status_code=prior[3])
            until, count = state.rates.get(subject, (now + state.settings.window, 0))
            if count >= state.settings.rate:
                raise Rejected(429, "rate_limited")
            if len(state.rates) >= 10000 or len(state.requests) >= 10000:
                raise Rejected(503, "capacity_exceeded")
            state.rates[subject] = (until, count + 1)
            state.requests[identity] = (now + 300, digest, None, 409)
        status, result = 503, {"error": "provider_unavailable"}
        try:
            if test_probe is not None:
                async with asyncio.timeout(state.settings.timeout):
                    await test_probe()
                status, result = 200, {"status": "security_probe_passed"}
        except TimeoutError:
            status, result = 504, {"error": "provider_timeout"}
        except Exception:
            LOG.warning("gateway_probe_unavailable")
        finally:
            async with state.lock:
                state.requests[identity] = (time.monotonic() + 300, digest, result, status)
        return JSONResponse(result, status_code=status)

    return app


app = create_app()
