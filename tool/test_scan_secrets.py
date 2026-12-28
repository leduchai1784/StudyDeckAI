import base64
import json
import unittest
from contextlib import redirect_stdout
import io
import tempfile
from pathlib import Path
from unittest.mock import patch

import scan_secrets


class SecretGuardTests(unittest.TestCase):
    def test_client_cannot_receive_provider_or_service_role_environment(self):
        for name in ['GEMINI_API_KEY', 'OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'SUPABASE_SERVICE_ROLE_KEY']:
            findings = scan_secrets.scan_text('lib/config.dart', "String.fromEnvironment('" + name + "')")
            self.assertEqual(findings[0]['rule'], 'client_provider_access')

    def test_flutter_assets_cannot_bundle_environment_or_private_credentials(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'assets').mkdir()
            (root / 'assets' / '.env.production').write_text('PRIVATE_SENTINEL', encoding='utf8')
            (root / 'pubspec.yaml').write_text('flutter:\n  assets:\n    - assets/\n', encoding='utf8')
            with patch.object(scan_secrets, 'ROOT', root):
                findings = scan_secrets.client_asset_findings()
            self.assertEqual(findings, [{'path': 'pubspec.yaml', 'line': 3, 'rule': 'private_configuration_in_client_assets'}])
            self.assertNotIn('PRIVATE_SENTINEL', json.dumps(findings))

    def test_tracked_environment_is_scanned_but_private_operator_environment_is_not(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            secret = 'sk-' + 'x' * 40
            (root / '.env.tracked').write_text(secret, encoding='utf8')
            (root / '.env.local').write_text(secret, encoding='utf8')
            with patch.object(scan_secrets, 'ROOT', root), patch.object(scan_secrets.subprocess, 'check_output', return_value='.env.tracked\n'):
                findings = scan_secrets.working_tree()
            self.assertEqual([item['path'] for item in findings], ['.env.tracked'])
            self.assertNotIn(secret, json.dumps(findings))

    def test_flags_encoded_key_without_returning_value(self):
        secret = 'not-a-real-provider-secret-value'
        encoded = base64.b64encode(secret.encode()).decode()
        findings = scan_secrets.scan_text('lib/config.dart', "base64.decode('" + encoded + "')")
        self.assertEqual(findings[0]['rule'], 'encoded_key_fallback')
        self.assertNotIn(encoded, json.dumps(findings))
        self.assertNotIn(secret, json.dumps(findings))

    def test_public_anon_is_allowed_service_role_is_rejected(self):
        def token(role):
            body = base64.urlsafe_b64encode(json.dumps({'role': role}).encode()).decode().rstrip('=')
            return 'eyJhbGciOiJub25lIn0.' + body + '.fakeSignature'
        self.assertEqual(scan_secrets.scan_text('lib/config.dart', token('anon')), [])
        self.assertEqual(scan_secrets.scan_text('lib/config.dart', token('service_role'))[0]['rule'], 'service_role_jwt')

    def test_client_provider_url_is_blocked_and_server_tool_is_not(self):
        url = 'https://' + 'generativelanguage.googleapis.com' + '/v1beta'
        self.assertEqual(scan_secrets.scan_text('lib/client.dart', url)[0]['rule'], 'client_provider_access')
        self.assertEqual(scan_secrets.scan_text('tool/admin.py', url), [])

    def test_findings_never_print_payload(self):
        raw = 'sk-' + 'x' * 40
        output = io.StringIO()
        with redirect_stdout(output):
            result = scan_secrets.scan_text('config.env', raw)
        self.assertTrue(result)
        self.assertEqual(output.getvalue(), '')
        self.assertNotIn(raw, json.dumps(result))

    def test_database_password_and_oauth_secret_assignments_are_redacted(self):
        secret = 'operator-private-value'
        for name in ('PGPASSWORD', 'DATABASE_PASSWORD', 'GOOGLE_CLIENT_SECRET', 'REFRESH_TOKEN'):
            content = name + '=' + json.dumps(secret)
            findings = scan_secrets.scan_text('config.env', content)
            self.assertEqual(findings[0]['rule'], 'private_credential_assignment')
            self.assertNotIn(secret, json.dumps(findings))
        uri = 'postgresql://' + 'postgres:' + secret + '@localhost/database'
        self.assertEqual(scan_secrets.scan_text('logs/server.log', uri)[0]['rule'], 'database_password_in_uri')

    def test_private_session_jwt_and_bearer_logs_are_detected(self):
        claims = base64.urlsafe_b64encode(json.dumps({'role': 'authenticated', 'sub': 'synthetic-user'}).encode()).decode().rstrip('=')
        token = 'eyJhbGciOiJub25lIn0.' + claims + '.syntheticSignature'
        findings = scan_secrets.scan_text('logs/app.log', token)
        self.assertEqual(findings[0]['rule'], 'private_session_jwt')
        logged = 'Authorization: ' + 'Bearer ' + token
        findings = scan_secrets.scan_text('logs/server.log', logged)
        self.assertIn('literal_bearer_token', [item['rule'] for item in findings])
        self.assertNotIn(token, json.dumps(findings))

    def test_public_publishable_key_and_explicit_placeholders_are_allowed(self):
        for name, value in [('SUPABASE_API_KEY', 'sb_publishable_publicconfiguration'),
                            ('PGPASSWORD', '<database-password>'),
                            ('GEMINI_API_KEY', 'PRIVATE_KEY_SENTINEL')]:
            self.assertEqual(scan_secrets.scan_text('config.env', name + '=' + json.dumps(value)), [])

    def test_source_scan_includes_logs_but_prunes_private_backups(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'scratch' / 'backups').mkdir(parents=True)
            secret = 'sk-' + 'x' * 40
            (root / 'scratch' / 'backups' / 'private.txt').write_text(secret)
            (root / 'server.log').write_text(secret)
            with patch.object(scan_secrets, 'ROOT', root), patch.object(scan_secrets.subprocess, 'check_output', return_value=''):
                findings = scan_secrets.working_tree()
            self.assertEqual([item['path'] for item in findings], ['server.log'])

    def test_node_module_sources_are_scanned_without_printing_secret(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            secret = 'sk-' + 'x' * 40
            (root / 'database.mjs').write_text(secret, encoding='utf8')
            (root / 'legacy.cjs').write_text(secret, encoding='utf8')
            with patch.object(scan_secrets, 'ROOT', root), patch.object(
                    scan_secrets.subprocess, 'check_output', return_value='database.mjs\nlegacy.cjs\n'):
                findings = scan_secrets.working_tree()
            self.assertEqual(
                {item['path'] for item in findings},
                {'database.mjs', 'legacy.cjs'})
            self.assertNotIn(secret, json.dumps(findings))

    def test_artifact_literal_scan_includes_binary_secrets_but_allows_public_key(self):
        secret = ('sk-' + 'x' * 40).encode()
        findings = scan_secrets.artifact_patterns('lib/arm64-v8a/libapp.so', b'\0' + secret + b'\0')
        self.assertEqual(findings[0]['rule'], 'provider_key_literal_in_artifact')
        self.assertNotIn(secret.decode(), json.dumps(findings))
        self.assertEqual(scan_secrets.artifact_patterns('assets/config.json', b'sb_publishable_publicconfiguration'), [])

    def test_log_scope_never_scans_backups_or_private_diagnostics(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'scratch' / 'backups').mkdir(parents=True)
            secret = 'sk-' + 'x' * 40
            (root / 'scratch' / 'backups' / 'archive.log').write_text(secret)
            (root / 'scratch' / 'error.private.txt').write_text(secret)
            (root / 'scratch' / 'run.log').write_text(secret)
            with patch.object(scan_secrets, 'ROOT', root):
                findings = scan_secrets.logs()
            self.assertEqual([item['path'] for item in findings], ['scratch/run.log'])

    def test_artifact_crypto_parser_delimiter_is_not_private_key_material(self):
        marker = ('-----BEGIN ' + 'PRIVATE KEY-----').encode()
        self.assertEqual(scan_secrets.artifact_patterns('kernel_blob.bin', marker), [])
        pem = marker + b'\n' + b'A' * 64 + ('\n-----END ' + 'PRIVATE KEY-----').encode()
        self.assertEqual(scan_secrets.artifact_patterns('kernel_blob.bin', pem)[0]['rule'], 'private_key_in_artifact')


if __name__ == '__main__':
    unittest.main()
