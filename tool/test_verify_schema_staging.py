import unittest
from verify_schema_staging import authorized_url


class StagingBoundaryTests(unittest.TestCase):
    def test_production_rejected(self):
        with self.assertRaises(ValueError):
            authorized_url('https://sxrbxlsuuqidjrpgzxwb.supabase.co', 'sxrbxlsuuqidjrpgzxwb', 'YES')

    def test_explicit_opt_in_required(self):
        with self.assertRaises(ValueError):
            authorized_url('http://localhost:54321', 'local', '')

    def test_local_only_known_port(self):
        self.assertEqual(authorized_url('http://localhost:54321', 'local', 'YES'), 'http://localhost:54321')
        with self.assertRaises(ValueError):
            authorized_url('http://localhost:80', 'local', 'YES')

    def test_target_and_reference_must_match(self):
        with self.assertRaises(ValueError):
            authorized_url('https://sxrbxlsuuqidjrpgzxwb.supabase.co', 'staging', 'YES')
