"""Only metadata may leave this test. No real keys are logged."""
import json
import unittest

from prepare_reading_full_exam import SOURCE, prepare_private, word_variants


class ReadingFullPreparationTest(unittest.TestCase):
    def test_only_authorized_exact_exam_is_mapped(self):
        hashes, answers, meta = prepare_private(SOURCE.read_bytes())
        self.assertEqual(meta['exam_id'], 'cam-15-4')
        self.assertEqual(meta['verified_mapping_rows'], 40)
        self.assertEqual(len(hashes['sections']), 3)
        self.assertEqual(len(hashes['questions']), 40)
        self.assertEqual(set(answers), {f'cam-15-4_q{n}' for n in range(1, 41)})
        self.assertEqual(meta['alternate_form_questions'], 2)
        self.assertNotIn('correctAnswer', json.dumps(meta))

    def test_optional_prefix_requires_explicit_review(self):
        self.assertEqual(word_variants('(oak/stone) bridge'),
                         ['oak bridge', 'stone bridge'])
        self.assertEqual(word_variants('(oak/stone) bridge', optional_prefix=True),
                         ['oak bridge', 'stone bridge', 'bridge'])
        with self.assertRaises(ValueError):
            word_variants('oak/stone bridge')

    def test_paired_source_is_never_silently_graded(self):
        for spelling in ('multiple-choice-2', 'multi-choice-2'):
            document = json.loads(SOURCE.read_bytes())
            candidate = next(exam for exam in document if exam['testId'] == 'cam-15-4')
            candidate['passages'][0]['questions'][0]['displayType'] = spelling
            with self.assertRaisesRegex(ValueError, 'Paired multiple answers'):
                prepare_private(json.dumps(document).encode())

    def test_missing_key_is_never_filled(self):
        document = json.loads(SOURCE.read_bytes())
        candidate = next(exam for exam in document if exam['testId'] == 'cam-15-4')
        candidate['passages'][0]['questions'][0]['correctAnswer'] = ''
        with self.assertRaises(ValueError):
            prepare_private(json.dumps(document).encode())


if __name__ == '__main__':
    unittest.main()
