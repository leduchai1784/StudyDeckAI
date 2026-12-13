"""Opt-in real Supabase acceptance. No passwords, service role, raw responses or JWT logs.

Read-only by default. Writes require a separately approved non-production project
and two disposable accounts that have explicitly accepted the current policies.
Tokens are supplied in process environment, never command-line arguments/files.
This script does not perform Google OAuth or claim device acceptance.
"""
import argparse
import base64
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
import uuid

PRODUCTION_REF = 'sxrbxlsuuqidjrpgzxwb'


class AcceptanceFailure(Exception):
    pass


def require(condition, label):
    if not condition:
        raise AcceptanceFailure(label)
    print('PASS ' + label)


def public_key(key):
    if key.startswith('sb_publishable_'):
        return True
    try:
        payload = key.split('.')[1]
        return json.loads(base64.urlsafe_b64decode(payload + '=' * (-len(payload) % 4))).get('role') == 'anon'
    except (ValueError, IndexError, TypeError):
        return False


class Api:
    def __init__(self, url, key):
        self.url, self.key = url, key

    def request(self, path, token=None, method='GET', body=None):
        headers = {'apikey': self.key, 'Content-Type': 'application/json'}
        if token:
            headers['Authorization'] = 'Bearer ' + token
        request = urllib.request.Request(self.url + path, method=method, headers=headers,
                                         data=None if body is None else json.dumps(body).encode())
        try:
            with urllib.request.urlopen(request, timeout=20) as response:
                raw = response.read()
                return response.status, json.loads(raw) if raw else None
        except urllib.error.HTTPError as error:
            try:
                data = json.loads(error.read())
            except (ValueError, UnicodeError):
                data = {}
            # Keep only a bounded machine code, never message/details/hint.
            code = str(data.get('code', '')) if isinstance(data, dict) else ''
            return error.code, {'code': code if re.fullmatch(r'[A-Za-z0-9_]{1,40}', code) else 'unknown'}


def run(args):
    url = os.environ.get('STUDYDECK_TEST_URL', '').rstrip('/')
    key = os.environ.get('STUDYDECK_TEST_PUBLIC_KEY', '')
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme != 'https' or parsed.hostname != args.approved_project_ref + '.supabase.co' or parsed.path or parsed.query or parsed.fragment or parsed.username:
        raise AcceptanceFailure('Approved project ref must exactly match HTTPS test URL')
    if not public_key(key):
        raise AcceptanceFailure('Only public anon/publishable API keys accepted')
    if args.allow_test_writes and args.approved_project_ref == PRODUCTION_REF:
        raise AcceptanceFailure('Writes to the configured production project are prohibited by this harness')
    api = Api(url, key)
    status, settings = api.request('/auth/v1/settings')
    require(status == 200, 'public_auth_api')
    require(settings.get('external', {}).get('google') is True, 'google_provider_enabled_configuration_only')
    status, data = api.request('/rest/v1/learner_onboarding?select=user_id&limit=1')
    require(status in (401, 403) or (status == 200 and data == []), 'anonymous_private_profile_denied')
    # A missing table (404/PGRST205) must fail; it is not a successful denial.
    identities = []
    tokens = [os.environ.get('STUDYDECK_TEST_A_JWT'), os.environ.get('STUDYDECK_TEST_B_JWT')]
    if not all(tokens):
        print('BLOCKED two real test-user JWTs required; no live identity acceptance claimed')
        return 2
    for token in tokens:
        status, user = api.request('/auth/v1/user', token)
        require(status == 200 and bool(user.get('id')), 'server_validated_test_identity')
        identities.append(user['id'])
    require(identities[0] != identities[1], 'two_independent_identities')
    if args.allow_test_writes:
        require(os.environ.get('STUDYDECK_TEST_CONSENT_CONFIRMED') == 'yes', 'test_account_owners_confirmed_consent')
        # Establish both victim rows before testing cross-account writes.
        for own, token in zip(identities, tokens):
            status, _ = api.request('/rest/v1/rpc/accept_learner_consent', token, 'POST', {
                'p_expected_user_id': own, 'p_terms_version': 1, 'p_privacy_version': 1,
                'p_age_declaration': 'over16_or_guardian_consent'})
            require(status in (200, 204), 'prepare_both_disposable_profiles')
    for index, token in enumerate(tokens):
        own, other = identities[index], identities[1-index]
        status, rows = api.request('/rest/v1/learner_onboarding?select=*&user_id=eq.' + own, token)
        require(status == 200 and isinstance(rows, list) and all(r['user_id'] == own for r in rows), 'own_profile_api_available')
        status, rows = api.request('/rest/v1/learner_onboarding?select=user_id&user_id=eq.' + other, token)
        require(status == 200 and rows == [], 'cross_account_profile_read_denied')
        for table in ('users', 'learning_logs', 'decks'):
            field = 'id' if table == 'users' else 'user_id'
            status, rows = api.request(f'/rest/v1/{table}?select={field}&{field}=eq.{other}', token)
            require(status == 200 and rows == [], 'cross_account_' + table + '_read_denied')
        for role_token in (None, token):
            status, rows = api.request('/rest/v1/courses?select=id,review_status&limit=100', role_token)
            require(status == 200 and isinstance(rows, list) and all(r.get('review_status') == 'approved' for r in rows), 'approved_catalog_only')
        if not args.allow_test_writes:
            continue
        # This action is reserved for disposable staging identities. Explicit
        # account-owner consent is a prerequisite; no auto consent in read mode.
        require(os.environ.get('STUDYDECK_TEST_CONSENT_CONFIRMED') == 'yes', 'test_account_owners_confirmed_consent')
        status, _ = api.request('/rest/v1/rpc/accept_learner_consent', token, 'POST', {
            'p_expected_user_id': own, 'p_terms_version': 1, 'p_privacy_version': 1,
            'p_age_declaration': 'over16_or_guardian_consent'})
        require(status in (200, 204), 'consent_and_profile_creation_rpc')
        status, before = api.request('/rest/v1/learner_onboarding?select=*&user_id=eq.' + own, token)
        require(status == 200 and len(before) == 1, 'unique_created_profile')
        require(not before[0].get('onboarding_completed_at') and not before[0].get('legacy_learning'), 'fresh_disposable_onboarding_required')
        args_body = {'p_expected_user_id': own, 'p_draft_id': 'acceptance-' + str(uuid.uuid4()),
                     'p_responses': {'goal': 'Test goal', 'level': 'Self assessed', 'time': '15 phút/ngày', 'referral': 'Acceptance test'},
                     'p_study_minutes': 15, 'p_replace': False, 'p_expected_draft_id': None}
        for _ in range(2):
            status, _ = api.request('/rest/v1/rpc/complete_learner_onboarding', token, 'POST', args_body)
            require(status in (200, 204), 'onboarding_rpc_idempotency')
        status, saved = api.request('/rest/v1/learner_onboarding?select=*&user_id=eq.' + own, token)
        require(status == 200 and len(saved) == 1 and saved[0]['completed_draft_id'] == args_body['p_draft_id'] and saved[0]['responses'] == args_body['p_responses'] and saved[0]['onboarding_completed_at'], 'onboarding_completion_readback')
        status, _ = api.request('/rest/v1/rpc/sync_learner_profile', token, 'POST', {})
        require(status in (200, 204), 'session_owned_profile_sync_rpc')
        status, _ = api.request('/rest/v1/users?id=eq.' + own, token, 'PATCH', {'full_name': 'StudyDeck acceptance learner'})
        require(status in (200, 204), 'own_profile_update')
        status, own_rows = api.request('/rest/v1/users?select=id,full_name&id=eq.' + own, token)
        require(status == 200 and len(own_rows) == 1 and own_rows[0]['full_name'] == 'StudyDeck acceptance learner', 'own_profile_update_readback')
        # Every forged write must be denied or affect zero rows, checked by
        # reading the victim through its own real JWT before and after.
        victim_token = tokens[1-index]
        victim_status, victim_before = api.request('/rest/v1/users?select=*&id=eq.' + other, victim_token)
        require(victim_status == 200 and len(victim_before) == 1, 'victim_profile_exists_before_denial_test')
        status, _ = api.request('/rest/v1/users?id=eq.' + other, token, 'PATCH', {'full_name': 'Unauthorized test change'})
        require(status in (200, 204, 401, 403), 'cross_account_update_response')
        victim_status, victim_after = api.request('/rest/v1/users?select=*&id=eq.' + other, victim_token)
        require(victim_status == 200 and victim_before == victim_after, 'cross_account_update_unchanged')
        status, _ = api.request('/rest/v1/learner_onboarding', token, 'POST', {'user_id': other})
        require(status in (401, 403), 'cross_account_profile_insert_denied')
        status, _ = api.request('/rest/v1/learner_onboarding?user_id=eq.' + own, token, 'PATCH', {'user_id': other})
        require(status in (401, 403), 'ownership_reassignment_denied')
        status, _ = api.request('/rest/v1/rpc/accept_learner_consent', token, 'POST', {
            'p_expected_user_id': other, 'p_terms_version': 1, 'p_privacy_version': 1,
            'p_age_declaration': 'over16_or_guardian_consent'})
        require(status in (401, 403), 'rpc_forged_owner_denied')
    if not args.allow_test_writes:
        print('UNVERIFIED writes/RPC/idempotency; rerun only on separately approved staging with --allow-test-writes')
        return 2
    approved = os.environ.get('STUDYDECK_TEST_APPROVED_COURSE_ID')
    pending = os.environ.get('STUDYDECK_TEST_PENDING_COURSE_ID')
    if not approved or not pending or approved == pending:
        print('BLOCKED distinct known approved/pending staging course fixtures required for catalog acceptance')
        return 2
    for token in [None] + tokens:
        for course, visible in [(approved, True), (pending, False)]:
            course_filter = urllib.parse.quote(course, safe='')
            status, rows = api.request('/rest/v1/courses?select=id,review_status&id=eq.' + course_filter, token)
            require(status == 200 and isinstance(rows, list) and
                    (len(rows) == 1 and rows[0]['review_status'] == 'approved' if visible else rows == []),
                    'known_approved_visible' if visible else 'known_pending_hidden')
    print('PASS API acceptance only; OAuth, refresh, native restoration and device flows remain manual')
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--approved-project-ref', required=True)
    parser.add_argument('--allow-test-writes', action='store_true')
    args = parser.parse_args()
    try:
        return run(args)
    except AcceptanceFailure as error:
        print('FAIL ' + str(error))
        return 1
    except (urllib.error.URLError, TimeoutError, OSError):
        print('BLOCKED network/timeout; no raw error or credentials printed')
        return 2
    except Exception:
        print('FAIL unexpected response; no raw response or credentials printed')
        return 1


if __name__ == '__main__':
    sys.exit(main())
