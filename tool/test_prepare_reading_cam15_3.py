import copy
import hashlib
import json
import subprocess
import sys
import unittest

from prepare_reading_cam15_3 import (
    SOURCE, TEST_ID, SOURCE_SHA, Q6_ORIGINAL_EXPLANATION_SHA,
    Q6_AMENDED_EXPLANATION_SHA, Q6_SOURCE_PARAPHRASE, group_bank,
    Q34_ORIGINAL_EXPLANATION_SHA, Q34_AMENDED_EXPLANATION_SHA, Q34_SOURCE_PARAPHRASE,
    prepare_private, private_explanation,
)


class ReadingCam15ThreePreparation(unittest.TestCase):
    def setUp(self):
        self.raw = SOURCE.read_bytes()
        exam = next(row for row in json.loads(self.raw) if row['testId'] == TEST_ID)
        self.questions = [q for part in exam['passages'] for q in part['questions']]

    def test_exact_inventory_and_no_invented_variants(self):
        hashes, mapping, rows, meta = prepare_private(self.raw)
        self.assertEqual(meta['source_sha256'], SOURCE_SHA)
        self.assertEqual(meta['mapped_questions'], 40)
        self.assertEqual(len(hashes['sections']), 3)
        self.assertEqual(len(rows['reading_questions']), 40)
        self.assertEqual(sorted(mapping), sorted(f'{TEST_ID}_q{i}' for i in range(1, 41)))
        self.assertTrue(all(not row['alternatives'] for row in mapping.values()))
        self.assertEqual(meta['grading_rights'], 'not reviewed')

    def test_only_q6_and_q34_private_explanations_are_amended(self):
        _, mapping, _, _ = prepare_private(self.raw)
        for i, question in enumerate(self.questions, 1):
            qid = f'{TEST_ID}_q{i}'
            original = question['explanation']
            amended = mapping[qid]['explanation']
            if i == 6:
                self.assertTrue(
                    hashlib.sha256(original.encode('utf-8')).hexdigest()
                    == Q6_ORIGINAL_EXPLANATION_SHA, 'Unexpected original q6 fingerprint')
                self.assertTrue(
                    hashlib.sha256(amended.encode('utf-8')).hexdigest()
                    == Q6_AMENDED_EXPLANATION_SHA, 'Unexpected amended q6 fingerprint')
                self.assertTrue(
                    amended.count(Q6_SOURCE_PARAPHRASE) == 1,
                    'Missing source-faithful private paraphrase')
                self.assertTrue(
                    mapping[qid]['answer'] == question['correctAnswer'].strip().upper(),
                    'Q6 source key changed')
                self.assertIsNone(mapping[qid]['options'])
                self.assertFalse(mapping[qid]['alternatives'])
            elif i == 34:
                self.assertEqual(hashlib.sha256(original.encode('utf-8')).hexdigest(),
                                 Q34_ORIGINAL_EXPLANATION_SHA)
                self.assertEqual(hashlib.sha256(amended.encode('utf-8')).hexdigest(),
                                 Q34_AMENDED_EXPLANATION_SHA)
                self.assertEqual(amended.count(Q34_SOURCE_PARAPHRASE), 1)
                self.assertEqual(mapping[qid]['answer'], 'B')
                self.assertEqual(next(o['label'] for o in mapping[qid]['options']
                                      if o['value'] == 'B').strip().lower(),
                                 question['correctAnswer'].strip().lower())
                self.assertFalse(mapping[qid]['alternatives'])
            else:
                self.assertTrue(amended == original, f'Unexpected explanation change at {qid}')
        with self.assertRaisesRegex(ValueError, 'q6 explanation source changed'):
            private_explanation(f'{TEST_ID}_q6', 'Changed synthetic explanation')
        with self.assertRaisesRegex(ValueError, 'q34 explanation source changed'):
            private_explanation(f'{TEST_ID}_q34', 'Changed synthetic explanation')

    def test_any_source_mutation_rejected(self):
        with self.assertRaisesRegex(ValueError, 'Pinned Reading source changed'):
            prepare_private(self.raw + b' ')

    def test_roman_group_preserves_exact_explicit_codes(self):
        bank = group_bank(self.questions, 14, 20, 'matching-heading', 'headings', roman=True)
        self.assertEqual([o['value'] for o in bank], ['i','ii','iii','iv','v','vi','vii','viii','ix','x'])

    def test_group_range_and_identity_mismatch(self):
        rows = copy.deepcopy(self.questions)
        rows[13]['_blockConfig']['qEnd'] = 21
        with self.assertRaisesRegex(ValueError, 'Group range mismatch'):
            group_bank(rows, 14, 20, 'matching-heading', 'headings', roman=True)
        rows = copy.deepcopy(self.questions)
        rows[14]['groupId'] = 'wrong'
        with self.assertRaisesRegex(ValueError, 'Group identity mismatch'):
            group_bank(rows, 14, 20, 'matching-heading', 'headings', roman=True)

    def test_shared_bank_mismatch_rejected(self):
        rows = copy.deepcopy(self.questions)
        rows[26]['_blockConfig']['sentenceEndings'][0] = 'different fixture label'
        with self.assertRaisesRegex(ValueError, 'Option bank disagrees'):
            group_bank(rows, 27, 31, 'sentence-ending', 'sentenceEndings')

    def test_cli_metadata_only(self):
        result = json.loads(subprocess.check_output(
            [sys.executable, 'tool/prepare_reading_cam15_3.py'], cwd=SOURCE.parents[2], text=True))
        self.assertEqual(set(result), {'exam_id','source_sha256','passages','mapped_questions',
            'heading_questions','ending_questions','summary_questions','alternate_forms',
            'grading_rights','activation','live_database'})
        self.assertEqual(result['activation'], 'not performed')


if __name__ == '__main__':
    unittest.main()
