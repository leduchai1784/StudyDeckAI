"""Import preflight regression checks: IDs, rights boundaries, input preservation."""
import copy
import json
from pathlib import Path
import tempfile
import unittest

from prepare_content_import import load, prepare


class ContentImportPreflightTest(unittest.TestCase):
    def run_fixture(self, files):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            assets = root / 'assets/data'
            assets.mkdir(parents=True)
            for name, data in files.items():
                (assets / name).write_text(json.dumps(data), encoding='utf-8')
            before = {p.name: p.read_bytes() for p in assets.iterdir()}
            result = prepare(root)
            self.assertEqual(before, {p.name: p.read_bytes() for p in assets.iterdir()})
            return result

    def test_bigint_and_pending_are_preserved_without_release(self):
        word = {'id': 1081683338143, 'title': 'summary',
                'source_id': 'word_atlas_cc_by_4', 'review_status': 'pending'}
        original = copy.deepcopy(word)
        report, candidates = self.run_fixture({'ielts_open_topics.json': [{'words': [word]}]})
        self.assertEqual(candidates[0]['payload'], original)
        self.assertEqual(candidates[0]['original_id'], 1081683338143)
        self.assertEqual(candidates[0]['admission'], 'PRIVATE_REVIEW_ONLY')
        self.assertEqual(report['files']['ielts_open_topics.json']['outside_postgres_integer'], 1)
        self.assertEqual(report['production_admitted'], 0)

    def test_unverified_source_is_quarantined_even_with_approved_flag(self):
        _, candidates = self.run_fixture({'eduwords.json': {'data': [
            {'id': 123, 'title': 'word', 'review_status': 'approved'}]}})
        self.assertEqual(candidates[0]['admission'], 'LOCAL_QUARANTINE')
        self.assertEqual(candidates[0]['rights'], 'UNVERIFIED')

    def test_cross_file_numeric_id_collision_is_rejected(self):
        with self.assertRaisesRegex(ValueError, 'Cross-file'):
            self.run_fixture({'eduwords.json': {'data': [{'id': 7}]},
                              'ielts_topics.json': [{'words': [{'id': 7}]}]})

    def test_duplicate_ids_in_one_file_are_rejected(self):
        with self.assertRaisesRegex(ValueError, 'Duplicate record'):
            self.run_fixture({'grammar_lessons.json': [{'id': 'a'}, {'id': 'a'}]})

    def test_unsafe_javascript_integer_is_rejected(self):
        with self.assertRaisesRegex(ValueError, 'Unsafe vocabulary ID'):
            self.run_fixture({'eduwords.json': {'data': [{'id': 2**53}]}})

    def test_duplicate_json_property_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'input.json'
            path.write_text('{"id":1,"id":2}', encoding='utf-8')
            with self.assertRaisesRegex(ValueError, 'Duplicate JSON property'):
                load(path)

    def test_distinct_senses_with_same_headword_keep_their_ids(self):
        report, candidates = self.run_fixture({'eduwords.json': {'data': [
            {'id': 1, 'title': 'bank'}, {'id': 2, 'title': 'bank'}]}})
        self.assertEqual([c['original_id'] for c in candidates], [1, 2])
        self.assertEqual(report['files']['eduwords.json']['repeated_headwords'], 1)


if __name__ == '__main__':
    unittest.main()
