import asyncio
import json
import time
from uuid import uuid4

from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient
import httpx
import jwt
import pytest

from backend.gateway import Settings, Verifier, create_app

ISSUER = "https://sxrbxlsuuqidjrpgzxwb.supabase.co/auth/v1"
OWNER = str(uuid4())
KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)
OTHER = rsa.generate_private_key(public_exponent=65537, key_size=2048)
SETTINGS = Settings(ISSUER, "local-test-placeholder")


def token(**overrides):
    claims = dict(sub=OWNER, iss=ISSUER, aud="authenticated", exp=int(time.time()) + 300,
                  iat=int(time.time()), role="authenticated")
    claims.update(overrides)
    return jwt.encode(claims, KEY, algorithm="RS256", headers={"kid": "local"})


def verifier(settings):
    result = Verifier(settings)
    jwk = json.loads(jwt.algorithms.RSAAlgorithm.to_jwk(KEY.public_key()))
    jwk.update(kid="local", alg="RS256", use="sig")
    def respond(request):
        assert str(request.url) == ISSUER + "/.well-known/jwks.json"
        return httpx.Response(200, json={"keys": [jwk]})
    # Replace transport, retaining real signature/claims/JWK verification.
    result.client = httpx.AsyncClient(transport=httpx.MockTransport(respond))
    return result


def client(settings=SETTINGS, probe=None):
    return TestClient(create_app(settings, verifier_factory=verifier, test_probe=probe))


def send(c, access=None, owner=OWNER, key="request_123", **kwargs):
    headers = {"Idempotency-Key": key}
    if access is not None:
        headers["Authorization"] = "Bearer " + access
    if not kwargs:
        kwargs["json"] = {"operation": "security_probe"}
    return c.post("/v1/diagnostic/" + owner, headers=headers, **kwargs)


@pytest.mark.parametrize("claims", [{"exp": 1}, {"iss": "https://evil.invalid"},
                                    {"aud": "other"}, {"sub": "not-uuid"}])
def test_claim_rejection(claims):
    with client() as c:
        assert send(c, token(**claims)).status_code == 401


@pytest.mark.parametrize("access", [None, "broken", jwt.encode({}, OTHER, algorithm="RS256", headers={"kid": "local"})])
def test_invalid_signature_or_missing(access):
    with client() as c:
        assert send(c, access).status_code == 401


def test_alg_and_token_urls():
    with client() as c:
        forged = jwt.encode({"sub": OWNER}, "x" * 64, algorithm="HS256", headers={"kid": "local"})
        assert send(c, forged).status_code == 401
        url_token = jwt.encode({}, KEY, algorithm="RS256", headers={"kid": "local", "jku": "https://evil.invalid"})
        assert send(c, url_token).status_code == 401


def test_authorization():
    with client() as c:
        assert send(c, token(), owner=str(uuid4())).status_code == 403
        assert send(c, token(role="service_role")).status_code == 403
        assert send(c, token(is_anonymous=True)).status_code == 403


@pytest.mark.parametrize("body", [{"operation": "security_probe", "user_id": OWNER},
                                  {"operation": "chat"}, {"operation": 1}, {}])
def test_strict_body(body):
    with client() as c:
        assert send(c, token(), json=body).status_code == 422


def test_malformed_size_health():
    with client() as c:
        assert send(c, token(), content="{").status_code == 422
        assert send(c, token(), content="x" * 4097).status_code == 413
        assert c.get("/health").json() == {"status": "alive"}
        assert c.get("/ready").status_code == 503
        assert c.get("/openapi.json").status_code == 404


def test_duplicate_and_rate():
    calls = []
    async def probe():
        calls.append(1)
    with client(Settings(ISSUER, "local", rate=1), probe) as c:
        assert send(c, token()).status_code == 200
        assert send(c, token()).status_code == 200
        assert len(calls) == 1
        assert send(c, token(), key="different_key").status_code == 429


def test_unavailable_timeout_safe_logs(caplog):
    secret = "sensitive-provider-exception"
    async def failed():
        raise RuntimeError(secret)
    with client(probe=failed) as c:
        response = send(c, token())
        assert response.json() == {"error": "provider_unavailable"}
        assert secret not in response.text + caplog.text
    async def slow():
        await asyncio.sleep(0.05)
    with client(Settings(ISSUER, "local", timeout=0.001), slow) as c:
        assert send(c, token()).status_code == 504
    with client() as c:
        assert send(c, token()).status_code == 503


@pytest.mark.parametrize("issuer,key", [("", "x"), (ISSUER, ""), ("http://localhost", "x")])
def test_missing_config(issuer, key):
    with pytest.raises(ValueError, match="Invalid gateway configuration"):
        Settings(issuer, key)


def test_startup_missing_environment(monkeypatch):
    monkeypatch.delenv("SUPABASE_JWT_ISSUER", raising=False)
    monkeypatch.delenv("GATEWAY_PROVIDER_KEY", raising=False)
    with pytest.raises(ValueError):
        with TestClient(create_app()):
            pass


def test_jwks_failure():
    def unavailable(settings):
        result = Verifier(settings)
        result.client = httpx.AsyncClient(transport=httpx.MockTransport(lambda request: httpx.Response(503)))
        return result
    with TestClient(create_app(SETTINGS, verifier_factory=unavailable)) as c:
        assert send(c, token()).status_code == 503


def test_required_exp_and_signature():
    claims = jwt.decode(token(), options={"verify_signature": False})
    claims.pop("exp")
    missing = jwt.encode(claims, KEY, algorithm="RS256", headers={"kid": "local"})
    wrong = jwt.encode(jwt.decode(token(), options={"verify_signature": False}), OTHER,
                       algorithm="RS256", headers={"kid": "local"})
    with client() as c:
        assert send(c, missing).status_code == 401
        assert send(c, wrong).status_code == 401


def test_concurrent_duplicate():
    from concurrent.futures import ThreadPoolExecutor
    from threading import Event
    started, release = Event(), Event()
    async def probe():
        started.set()
        while not release.is_set():
            await asyncio.sleep(0.001)
    with client(probe=probe) as c, ThreadPoolExecutor(max_workers=2) as pool:
        first = pool.submit(send, c, token())
        try:
            assert started.wait(2)
            assert send(c, token()).status_code == 409
        finally:
            release.set()
        assert first.result(timeout=3).status_code == 200


def test_idempotency_is_user_scoped():
    async def probe():
        pass
    second = str(uuid4())
    with client(probe=probe) as c:
        assert send(c, token()).status_code == 200
        assert send(c, token(sub=second), owner=second).status_code == 200
        assert send(c, token(), key="bad").status_code == 422
    assert "local-test-placeholder" not in repr(SETTINGS)


@pytest.mark.parametrize("claim", ["exp", "iat", "nbf"])
@pytest.mark.parametrize("value", [True, False, "2000000000", None, float("nan"), float("inf"), -float("inf"), [], {}])
def test_numeric_dates_reject_coercions(claim, value):
    with client() as c:
        assert send(c, token(**{claim: value})).status_code == 401


def test_finite_fractional_dates():
    with client() as c:
        assert send(c, token(exp=time.time()+300.5, iat=time.time()-1.5, nbf=time.time()-1)).status_code == 503
        assert send(c, token(nbf=time.time()+300)).status_code == 401
        assert send(c, token(iat=time.time()+300)).status_code == 401


def test_es256_signed_tokens():
    from cryptography.hazmat.primitives.asymmetric import ec
    private = ec.generate_private_key(ec.SECP256R1())
    wrong = ec.generate_private_key(ec.SECP256R1())
    jwk = json.loads(jwt.algorithms.ECAlgorithm.to_jwk(private.public_key()))
    jwk.update(kid="ec", alg="ES256", use="sig")
    def factory(settings):
        result = Verifier(settings)
        result.client = httpx.AsyncClient(transport=httpx.MockTransport(
            lambda request: httpx.Response(200, json={"keys": [jwk]})))
        return result
    claims = jwt.decode(token(), options={"verify_signature": False})
    with TestClient(create_app(SETTINGS, verifier_factory=factory)) as c:
        valid = jwt.encode(claims, private, algorithm="ES256", headers={"kid":"ec"})
        assert send(c, valid).json() == {"error":"provider_unavailable"}
        invalid = jwt.encode(claims, wrong, algorithm="ES256", headers={"kid":"ec"})
        assert send(c, invalid).status_code == 401
        claims["exp"] = 1
        assert send(c, jwt.encode(claims, private, algorithm="ES256", headers={"kid":"ec"})).status_code == 401


def test_stream_and_header_limits():
    with client() as c:
        def chunks():
            yield b"x" * 2048
            yield b"x" * 2049
        assert send(c, token(), content=chunks()).status_code == 413
        assert c.get("/health", headers={"x-large": "x"*12289}).status_code == 431
        assert c.post("/v1/diagnostic/"+OWNER, content=b"x", headers={"content-encoding":"gzip"}).status_code == 415


@pytest.mark.parametrize("kind", ["malformed", "shape", "oversized", "redirect", "unavailable", "unknown"])
def test_jwks_failures_cached(kind):
    calls = []
    def factory(settings):
        result = Verifier(settings)
        def respond(request):
            calls.append(str(request.url))
            if kind == "malformed":
                return httpx.Response(200, content=b"not-json")
            if kind == "shape":
                return httpx.Response(200, json={"keys": {}})
            if kind == "oversized":
                return httpx.Response(200, content=b" "*65537)
            if kind == "redirect":
                return httpx.Response(302, headers={"Location":"https://evil.invalid/keys"})
            if kind == "unavailable":
                return httpx.Response(503)
            return httpx.Response(200, json={"keys": []})
        result.client = httpx.AsyncClient(transport=httpx.MockTransport(respond), follow_redirects=False)
        return result
    expected = 401 if kind == "unknown" else 503
    code = "invalid_session" if kind == "unknown" else "auth_unavailable"
    with TestClient(create_app(SETTINGS, verifier_factory=factory)) as c:
        for _ in range(2):
            response = send(c, token())
            assert response.status_code == expected
            assert response.json() == {"error": code}
        assert calls == [ISSUER+"/.well-known/jwks.json"]


def test_asgi_stream_oversize_without_content_length():
    async def exercise():
        app = create_app(SETTINGS)
        incoming = iter([{"type":"http.request", "body":b"a"*2048, "more_body":True},
                         {"type":"http.request", "body":b"b"*2049, "more_body":False}])
        messages = []
        async def receive():
            return next(incoming)
        async def capture(message):
            messages.append(message)
        scope = {"type":"http", "asgi":{"version":"3.0"}, "http_version":"1.1",
                 "method":"POST", "scheme":"http", "path":"/v1/diagnostic/"+OWNER,
                 "raw_path":b"/v1/diagnostic", "query_string":b"", "headers":[],
                 "client":("127.0.0.1", 1), "server":("127.0.0.1", 8000)}
        await app(scope, receive, capture)
        assert messages[0]["status"] == 413
    asyncio.run(exercise())
