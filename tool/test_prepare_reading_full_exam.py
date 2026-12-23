"""Only metadata may leave this test. No real keys are logged."""
import io
import json
from pathlib import Path
import stat
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from unittest.mock import patch

from prepare_reading_full_exam import (
    SOURCE, EXPLICIT_PREFIX_POLICY, OPTIONAL_PREFIX_POLICY,
    main, prepare_private, private_sql, word_variants,
)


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

    def test_exact_source_explicit_prefix_policy_excludes_bare_stems(self):
        source = SOURCE.read_bytes()
        _, conservative, meta = prepare_private(source)
        _, optional, optional_meta = prepare_private(source, optional_prefix=True)
        self.assertEqual(meta['prefix_policy'], EXPLICIT_PREFIX_POLICY)
        self.assertFalse(meta['prefix_policy_confirmed'])
        self.assertEqual(meta['alternate_form_variants'], 6)
        self.assertEqual(optional_meta['prefix_policy'], OPTIONAL_PREFIX_POLICY)
        self.assertEqual(optional_meta['alternate_form_variants'], 8)
        # Compare booleans/counts only: never print an actual source answer
        # from a failing assertion in CI.
        changed = 0
        for key, answer in conservative.items():
            forms = [answer['answer'], *answer['alternatives']]
            optional_forms = [optional[key]['answer'], *optional[key]['alternatives']]
            if len(forms) == 1:
                self.assertTrue(forms == optional_forms)
                continue
            changed += 1
            self.assertEqual(len(forms), 3)
            self.assertEqual(len(optional_forms), 4)
            self.assertTrue(all(len(form.split()) == 2 for form in forms))
            stem = forms[0].split()[-1]
            self.assertTrue(all(form.split()[-1] == stem for form in forms))
            self.assertTrue(stem not in forms)
            self.assertTrue(optional_forms == [*forms, stem])
        self.assertEqual(changed, 2)

    def test_changed_explicit_variant_count_fails_closed(self):
        document = json.loads(SOURCE.read_bytes())
        exam = next(item for item in document if item['testId'] == 'cam-15-4')
        for passage in exam['passages']:
            for question in passage['questions']:
                answer = question.get('correctAnswer')
                if isinstance(answer, str) and answer.startswith('(') and '/' in answer:
                    question['correctAnswer'] = '(oak/stone) bridge'
                    with self.assertRaisesRegex(ValueError, 'expected alternate forms changed'):
                        prepare_private(json.dumps(document).encode())
                    return
        self.fail('Source did not contain an expected notation shape')

    def test_cli_explicit_confirmation_required_and_recorded(self):
        # Exercise CLI/file protection with synthetic material, not real keys.
        hashes = {'sections': [], 'questions': []}
        answers = {'fixture_q1': {'answer': 'oak bridge',
                                  'alternatives': ['stone bridge']}}
        with tempfile.TemporaryDirectory() as tmp:
            no_policy = Path(tmp) / 'unreviewed.sql'
            with patch('prepare_reading_full_exam.prepare_private',
                       return_value=(hashes, answers, {
                           'source_sha256': 'a' * 64,
                           'prefix_policy': EXPLICIT_PREFIX_POLICY,
                       })), patch.object(sys, 'argv', [
                           'prepare_reading_full_exam.py',
                           '--write-private-sql', str(no_policy),
                       ]), redirect_stdout(io.StringIO()):
                with self.assertRaisesRegex(SystemExit, 'Confirm one reviewed prefix policy'):
                    main()
            self.assertFalse(no_policy.exists())
            for flag, expected_policy, optional in (
                ('--confirm-explicit-prefix-alternatives', EXPLICIT_PREFIX_POLICY, False),
                ('--confirm-optional-prefixes', OPTIONAL_PREFIX_POLICY, True),
            ):
                destination = Path(tmp) / f'{expected_policy}.sql'
                stdout = io.StringIO()
                with patch('prepare_reading_full_exam.prepare_private',
                           return_value=(hashes, answers, {
                               'source_sha256': 'a' * 64,
                               'prefix_policy': expected_policy,
                           })) as prepare, patch.object(sys, 'argv', [
                               'prepare_reading_full_exam.py', flag,
                               '--write-private-sql', str(destination),
                           ]), redirect_stdout(stdout):
                    main()
                # Assert only the mode, not the actual source bytes.
                self.assertEqual(prepare.call_args.kwargs, {'optional_prefix': optional})
                self.assertEqual(stat.S_IMODE(destination.stat().st_mode), 0o600)
                self.assertTrue(destination.read_text().startswith(
                    f'-- Reviewed prefix policy: {expected_policy}\n'))
                metadata = json.loads(stdout.getvalue())
                self.assertEqual(metadata['prefix_policy'], expected_policy)
                self.assertTrue(metadata['prefix_policy_confirmed'])

    def test_conflicting_confirmations_rejected_and_unknown_policy_denied(self):
        with patch.object(sys, 'argv', [
            'prepare_reading_full_exam.py',
            '--confirm-explicit-prefix-alternatives',
            '--confirm-optional-prefixes',
        ]), redirect_stderr(io.StringIO()):
            with self.assertRaises(SystemExit):
                main()
        with self.assertRaisesRegex(ValueError, 'Unrecognized prefix policy'):
            private_sql({}, {}, 'a' * 64, prefix_policy='unknown')


if __name__ == '__main__':
    unittest.main()
