"""Small regression fixtures; no network or database credentials."""
from copy import deepcopy
import unittest

import clean_topic_vocabulary as c
from test_vocabulary_cleaning import donor, entry


def fixture():
    record = donor()
    record['namespace'] = c.NAMESPACE
    record['payload']['provenance'] = {'source_snapshot_sha256': c.base.ATLAS_SHA}
    record['payload']['senses'] = entry()['senses']
    record['payload']['example'] = entry()['ex'][1]['en']
    return record


class TopicCleaningTests(unittest.TestCase):
    def test_idempotent_reversible_and_preserves_identity_review(self):
        before = [fixture()]
        after, patches = c.normalize(before, {'opportunity': entry()})
        self.assertEqual(c.base.replay(before, patches), after)
        self.assertEqual(c.base.replay(after, patches, True), before)
        self.assertEqual(c.normalize(after, {'opportunity': entry()})[1], [])
        for key in ('id', 'original_id', 'lesson_id', 'review_status', 'release_state'):
            self.assertEqual(before[0].get(key), after[0].get(key))
        self.assertEqual(after[0]['payload']['data_quality']['linguistic_review'], 'pending')

    def test_unknown_sense_rejected(self):
        value = fixture()
        value['payload']['source_sense_index'] = 1000
        with self.assertRaises(ValueError):
            c.normalize([value], {'opportunity': entry()})

    def test_unknown_example_rejected(self):
        value = fixture()
        value['payload']['example'] = 'Not in source'
        with self.assertRaises(ValueError):
            c.normalize([value], {'opportunity': entry()})

    def test_no_translation_invented(self):
        value = fixture()
        value['payload']['viword'] = ''
        value['projection']['meaning'] = None
        after, _ = c.normalize([value], {'opportunity': entry()})
        self.assertEqual(after[0]['payload']['viword'], '')
        self.assertIsNone(after[0]['projection']['meaning'])
        self.assertIn('viword', after[0]['payload']['data_quality']['missing_fields'])

    def test_nfc_and_outer_whitespace_only(self):
        value = fixture()
        value['payload']['viword'] = '  cơ hội  '
        value['projection']['meaning'] = value['payload']['viword']
        after, _ = c.normalize([value], {'opportunity': entry()})
        self.assertEqual(after[0]['payload']['viword'], 'cơ hội')
        self.assertEqual(after[0]['projection']['meaning'], 'cơ hội')

    def test_projection_conflict_rejected(self):
        value = fixture()
        value['projection']['meaning'] = 'Unrelated meaning'
        with self.assertRaises(ValueError):
            c.normalize([value], {'opportunity': entry()})

    def test_unrelated_projected_example_rejected(self):
        value = fixture()
        value['projection']['example'] = 'Unrelated example'
        with self.assertRaises(ValueError):
            c.normalize([value], {'opportunity': entry()})

    def test_sql_delimiter_collision(self):
        change = {'table': 'vocabulary', 'id': 'id',
                  'before': {'id': 'id', 'example': '$topic_cleanup$'},
                  'after': {'id': 'id', 'example': 'new'}, 'changed_columns': ['example']}
        sql = c.patch_sql([change], 'hash')
        self.assertIn('DO $topic_cleanup_x$', sql)
        self.assertIn('END; $topic_cleanup_x$;', sql)

    def test_volunteer_noun_correction_is_bounded(self):
        atlas = {'volunteer': {'id': 'volunteer', 'w': 'volunteer',
                 'senses': [{'pos': 'n.', 'en': 'A person who offers help.'}],
                 'ex': [{'en': 'A volunteer helped us carry the boxes upstairs.'},
                        {'en': 'We encourage students to volunteer.'}]}}
        value = fixture()
        value['payload'].update(title='volunteer', source_entry_id='volunteer',
             description=atlas['volunteer']['senses'][0]['en'],
             example=atlas['volunteer']['ex'][1]['en'], example_vi='old translation',
             source_example_index=1)
        value['projection'].update(term='volunteer', example=value['payload']['example'])
        after, patches = c.normalize([value], atlas)
        self.assertEqual(after[0]['projection']['example'], atlas['volunteer']['ex'][0]['en'])
        self.assertEqual(after[0]['payload']['example_vi'], '')
        self.assertEqual(c.base.replay(after, patches, True), [value])

    def test_sql_rejects_unrelated_column_or_table(self):
        change = {'table': 'vocabulary', 'id': 'id', 'before': {'id': 'id', 'source': 'a'},
                  'after': {'id': 'id', 'source': 'b'}, 'changed_columns': ['source']}
        with self.assertRaises(ValueError):
            c.patch_sql([change], 'hash')
        change['table'] = 'users'
        with self.assertRaises(ValueError):
            c.patch_sql([change], 'hash')

    def test_verifier_requires_exact_catalog_and_protected_state(self):
        before = {'courses': [], 'lessons': [], 'vocabulary': [],
                  'learner_aggregates': {'count': 1}, 'security_hash': 'a', 'catalog_triggers': 0}
        for key in before:
            after = deepcopy(before)
            after[key] = 'changed'
            with self.assertRaises(ValueError):
                c.verify(before, after, before)


if __name__ == '__main__':
    unittest.main()
