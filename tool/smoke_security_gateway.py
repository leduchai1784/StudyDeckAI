"""Local HTTP-only smoke: no Cloud mutation, user JWT, real key or provider call."""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request


def main():
    env = dict(os.environ)
    env['SUPABASE_JWT_ISSUER'] = 'https://sxrbxlsuuqidjrpgzxwb.supabase.co/auth/v1'
    # Non-provider test marker; default application has no provider transport.
    env['GATEWAY_PROVIDER_KEY'] = 'local-diagnostic-only'
    with socket.socket() as listener:
        listener.bind(('127.0.0.1', 0))
        port = listener.getsockname()[1]
    command = [sys.executable, '-m', 'uvicorn', 'backend.gateway:app',
               '--host', '127.0.0.1', '--port', str(port), '--workers', '1',
               '--no-access-log', '--log-level', 'warning', '--limit-concurrency', '32']
    process = subprocess.Popen(command, cwd=Path(__file__).resolve().parents[1],
                               env=env, stdin=subprocess.DEVNULL,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                               creationflags=subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0)

    def request(path, body=None, token=None):
        headers = {'Content-Type': 'application/json', 'Idempotency-Key': 'smoke_123'}
        if token is not None:
            headers['Authorization'] = 'Bearer ' + token
        req = urllib.request.Request(f'http://127.0.0.1:{port}' + path,
                                     data=body, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=2) as response:
                return response.status, json.load(response)
        except urllib.error.HTTPError as error:
            return error.code, json.load(error)

    try:
        for _ in range(60):
            if process.poll() is not None:
                raise RuntimeError('gateway_startup_failed')
            try:
                if request('/health') == (200, {'status': 'alive'}):
                    break
            except (urllib.error.URLError, TimeoutError):
                time.sleep(0.1)
        else:
            raise RuntimeError('gateway_startup_timeout')
        checks = {'liveness': request('/health') == (200, {'status': 'alive'}),
                  'readiness_disabled': request('/ready')[0] == 503}
        endpoint = '/v1/diagnostic/00000000-0000-4000-8000-000000000000'
        body = json.dumps({'operation': 'security_probe'}).encode()
        checks['missing_token_denied'] = request(endpoint, body)[0] == 401
        checks['invalid_token_denied'] = request(endpoint, body, 'not-a-token')[0] == 401
        checks['oversized_body_denied'] = request(endpoint, b'x' * 4097)[0] == 413
        checks['docs_disabled'] = request('/openapi.json')[0] == 404
        print(json.dumps({'scope': 'real local loopback HTTP; no Supabase user identity/provider acceptance',
                          'checks': checks, 'passed': all(checks.values())}))
        return 0 if all(checks.values()) else 1
    finally:
        process.terminate()
        try:
            process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=5)


if __name__ == '__main__':
    try:
        sys.exit(main())
    except Exception:
        print('Local gateway smoke failed; no raw headers, credentials or exception printed')
        sys.exit(1)
