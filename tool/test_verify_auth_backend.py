"""Safety regressions for the live harness; these are not live acceptance."""
import argparse
import base64
import json
import os
import unittest
from unittest.mock import patch

import verify_auth_backend as harness


class HarnessSafetyTests(unittest.TestCase):
    def test_service_role_and_secret_keys_are_rejected(self):
        def key(role):
            part = base64.urlsafe_b64encode(json.dumps({'role': role}).encode()).decode().rstrip('=')
            return 'header.' + part + '.signature'
        self.assertFalse(harness.public_key(key('service_role')))
        self.assertFalse(harness.public_key('sb_secret_test'))
        self.assertTrue(harness.public_key(key('anon')))
        self.assertTrue(harness.public_key('sb_publishable_test'))

    def test_production_writes_rejected_before_network(self):
        args = argparse.Namespace(approved_project_ref=harness.PRODUCTION_REF, allow_test_writes=True)
        with patch.dict(os.environ, {
            'STUDYDECK_TEST_URL': 'https://' + harness.PRODUCTION_REF + '.supabase.co',
            'STUDYDECK_TEST_PUBLIC_KEY': 'sb_publishable_test'}, clear=True):
            with patch.object(harness.Api, 'request') as request:
                with self.assertRaisesRegex(harness.AcceptanceFailure, 'production'):
                    harness.run(args)
                request.assert_not_called()

    def test_project_mismatch_rejected_before_network(self):
        args = argparse.Namespace(approved_project_ref='approved', allow_test_writes=False)
        with patch.dict(os.environ, {'STUDYDECK_TEST_URL': 'https://different.supabase.co'}, clear=True):
            with patch.object(harness.Api, 'request') as request:
                with self.assertRaises(harness.AcceptanceFailure):
                    harness.run(args)
                request.assert_not_called()

    def test_missing_table_is_not_successful_anonymous_denial(self):
        args = argparse.Namespace(approved_project_ref='approved', allow_test_writes=False)
        with patch.dict(os.environ, {
            'STUDYDECK_TEST_URL': 'https://approved.supabase.co',
            'STUDYDECK_TEST_PUBLIC_KEY': 'sb_publishable_test'}, clear=True):
            with patch.object(harness.Api, 'request', side_effect=[
                (200, {'external': {'google': True}}), (404, {'code': 'PGRST205'})]):
                with self.assertRaisesRegex(harness.AcceptanceFailure, 'anonymous_private_profile_denied'):
                    harness.run(args)


if __name__ == '__main__':
    unittest.main()
