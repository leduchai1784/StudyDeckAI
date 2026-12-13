"""Explicit opt-in HTTP security checks against provisioned synthetic staging.

Never prints tokens, user IDs, answer bodies or raw HTTP errors. Production is
rejected before any request. Private fixtures must be created by an authorized
operator in an isolated runtime; this script does not create/delete users/data.
"""
import json
import os
from urllib.parse import urlparse, quote
from urllib.request import Request, build_opener, HTTPRedirectHandler
from urllib.error import HTTPError

PRODUCTION = 'sxrbxlsuuqidjrpgzxwb'


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def authorized_url(url, reference, approved):
    parsed = urlparse(url)
    if approved != 'YES' or not reference or reference == PRODUCTION:
        raise ValueError('Staging authorization required')
    if parsed.username or parsed.password or parsed.query or parsed.fragment or parsed.path not in ('', '/'):
        raise ValueError('Invalid staging URL')
    local = parsed.scheme == 'http' and parsed.hostname in ('localhost', '127.0.0.1') and parsed.port == 54321 and reference == 'local'
    cloud = parsed.scheme == 'https' and parsed.hostname == reference + '.supabase.co' and parsed.port in (None, 443)
    if not (local or cloud):
        raise ValueError('Staging target mismatch')
    return url.rstrip('/')


def run():
    base = authorized_url(os.environ.get('STUDYDECK_STAGING_URL', ''),
                          os.environ.get('STUDYDECK_STAGING_REF', ''),
                          os.environ.get('STUDYDECK_STAGING_AUTHORIZED', ''))
    public = os.environ['STUDYDECK_STAGING_PUBLIC_KEY']
    service = os.environ['STUDYDECK_STAGING_SCORER_KEY']
    tokens = {k: os.environ['STUDYDECK_STAGING_' + k + '_TOKEN'] for k in ('A', 'B')}
    results = []
    opener = build_opener(NoRedirect())

    def request(path, actor, body=None):
        headers = {'apikey': service if actor == 'scorer' else public, 'Content-Type': 'application/json'}
        if actor in tokens:
            headers['Authorization'] = 'Bearer ' + tokens[actor]
        elif actor == 'scorer':
            # Legacy JWT service key requires Authorization; newer secret keys do not.
            if service.startswith('eyJ'):
                headers['Authorization'] = 'Bearer ' + service
        req = Request(base + path, data=None if body is None else json.dumps(body).encode(), headers=headers)
        try:
            with opener.open(req, timeout=10) as response:
                return response.status, json.loads(response.read(1024*1024))
        except HTTPError as exc:
            # Do not retain/print response bodies containing private details.
            return exc.code, None

    identities = {}
    for actor in ('A', 'B'):
        status, user = request('/auth/v1/user', actor)
        if status != 200 or not isinstance(user, dict) or not user.get('id'):
            raise ValueError('Staging identity unavailable')
        identities[actor] = user['id']
    if identities['A'] == identities['B']:
        raise ValueError('Distinct staging users required')
    for actor in ('anon', 'A'):
        status, _ = request('/rest/v1/questions?select=correct_answer&limit=1', actor)
        results.append({'test': actor + '_key_denied', 'pass': status in (401, 403), 'http': status})
    status, rows = request('/rest/v1/public_questions?select=*&limit=1', 'A')
    fields = {'question_id', 'question_type', 'question_text', 'question_options', 'display_metadata'}
    results.append({'test': 'nonempty_public_dto', 'pass': status == 200 and bool(rows) and set(rows[0]) == fields})
    status, keys = request('/rest/v1/questions?select=correct_answer&limit=1', 'scorer')
    results.append({'test': 'scorer_can_read_fixture_key', 'pass': status == 200 and bool(keys)})
    path = '/rest/v1/reading_results?select=id&user_id=eq.' + quote(identities['B'])
    status, fixture = request(path, 'scorer')
    if status != 200 or not fixture:
        raise ValueError('B fixture result required; empty table is not proof of isolation')
    status, rows = request(path, 'A')
    results.append({'test': 'A_cannot_read_B_result', 'pass': status == 200 and rows == []})
    status, _ = request('/rest/v1/reading_results', 'A', {
        'user_id': identities['A'], 'test_id': 'synthetic-review', 'score': 1})
    results.append({'test': 'client_score_insert_denied', 'pass': status in (401, 403), 'http': status})
    print(json.dumps({'environment': 'explicitly authorized staging', 'checks': results}))
    return 0 if all(row['pass'] for row in results) else 1


if __name__ == '__main__':
    import sys
    if sys.argv[1:] != ['--execute']:
        print('BLOCKED: explicit --execute and staging authorization environment required')
        raise SystemExit(2)
    try:
        raise SystemExit(run())
    except (ValueError, KeyError, OSError):
        print('BLOCKED: staging preflight or transport failed; no raw credentials/errors logged')
        raise SystemExit(2)
