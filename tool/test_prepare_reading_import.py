import copy
import json
import unittest

import prepare_reading_import as p


class ReadingPreparationTest(unittest.TestCase):
    def setUp(self):
        self.source = json.loads(p.SOURCE.read_bytes())

    def test_inventory_identity_and_original_source_preserved(self):
        before = copy.deepcopy(self.source)
        rows = p.prepare(self.source)
        self.assertEqual([len(rows[t]) for t in p.TABLES], [11, 33, 440])
        self.assertEqual(self.source, before)
        self.assertEqual(len({r['id'] for r in rows['reading_questions']}), 440)
        self.assertEqual(rows['reading_questions'][0]['id'], 'cam-10-1_q1')

    def test_no_private_scorer_fields_and_public_context_preserved(self):
        rows = p.prepare(self.source)
        questions = rows['reading_questions']
        self.assertEqual(p.public_value(questions), questions)
        for row in questions:
            self.assertNotIn('correct_answer', row)
            self.assertNotIn('explanation', row)
            self.assertIn('original_id', row['block_config']['studydeck_source'])
        source = self.source[0]['passages'][0]
        self.assertEqual(rows['reading_passages'][0]['content_html'], source['contentHtml'])

    def test_duplicate_test_and_question_identity_rejected(self):
        with self.assertRaises(ValueError):
            p.prepare(self.source + [self.source[0]])
        self.source[0]['passages'][0]['questions'][1]['number'] = 1
        with self.assertRaises(ValueError):
            p.prepare(self.source)

    def test_nested_private_aliases_removed_without_changing_input(self):
        raw = {'groups': [{'correct_answer': 'private', 'AnswerKey': 'private',
                           'explanation': 'private', 'prompt': 'public'}]}
        self.assertEqual(p.public_value(raw), {'groups': [{'prompt': 'public'}]})
        self.assertIn('correct_answer', raw['groups'][0])

    def test_empty_passage_and_missing_question_rejected(self):
        self.source[0]['passages'][0]['contentHtml'] = ''
        with self.assertRaises(ValueError):
            p.prepare(self.source)
        self.source = json.loads(p.SOURCE.read_bytes())
        self.source[0]['passages'][0]['questions'].pop()
        with self.assertRaises(ValueError):
            p.prepare(self.source)


if __name__ == '__main__':
    unittest.main()
