import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import translate_ielts_vi as translator


class TranslationTests(unittest.TestCase):
    def test_invalid_model_cannot_inject_url_or_leak_configuration(self):
        sentinel = 'PRIVATE_DIAGNOSTIC_SENTINEL'
        with patch.dict(translator.os.environ, {'GEMINI_API_KEY': 'test-only-key', 'GEMINI_MODEL': '../' + sentinel}), patch.object(translator.urllib.request, 'urlopen') as network:
            with self.assertRaisesRegex(RuntimeError, '^Invalid GEMINI_MODEL identifier$'):
                translator.main()
            network.assert_not_called()

    def test_provider_failure_logs_no_key_or_response_and_preserves_content(self):
        word = {'id': 1, 'title': 'test', 'part_of_speech': 'n.', 'description': 'an assessment', 'example': 'A test.', 'collocations': []}
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'data.json'
            original = json.dumps([{'id': 'topic', 'words': [word]}])
            path.write_text(original, encoding='utf8')
            output = io.StringIO()
            with patch.dict(translator.os.environ, {'GEMINI_API_KEY': 'PRIVATE_KEY_SENTINEL', 'GEMINI_MODEL': 'test-model'}), patch.object(translator, 'PATH', path), patch.object(translator.urllib.request, 'urlopen', side_effect=RuntimeError('PRIVATE_RESPONSE_SENTINEL')), patch('sys.stdout', output):
                with self.assertRaisesRegex(RuntimeError, '^Translation unavailable; original content retained$'):
                    translator.main()
            self.assertNotIn('PRIVATE_', output.getvalue())
            self.assertNotIn('test-model', output.getvalue())
            self.assertEqual(path.read_text(encoding='utf8'), original)

    def test_missing_environment_does_not_recover_keys_from_flutter(self):
        with patch.dict(translator.os.environ, {}, clear=True), patch.object(translator.urllib.request, 'urlopen') as network:
            with self.assertRaisesRegex(RuntimeError, 'Configure GEMINI_API_KEY'):
                translator.main()
            network.assert_not_called()

    def test_fills_missing_fields_without_overwriting_manual_translation(self):
        word = {'id': 1, 'title': 'test', 'part_of_speech': 'n.', 'description': 'an assessment', 'example': 'A test.', 'collocations': ['a test'], 'viword': 'Bản sửa tay', 'review_status': 'pending'}
        row = {'id': 1, 'viword': 'bài kiểm tra', 'videscription': 'một hoạt động đánh giá', 'example_vi': 'Một bài kiểm tra.', 'collocations_vi': ['một bài kiểm tra']}
        response = {'candidates': [{'content': {'parts': [{'text': json.dumps([row])}]}}]}
        with tempfile.TemporaryDirectory(dir=translator.ROOT / 'tool') as directory:
            path = Path(directory) / 'data.json'
            path.write_text(json.dumps([{'id': 'topic', 'words': [word]}]), encoding='utf8')
            with patch.dict(translator.os.environ, {'GEMINI_API_KEY': 'test-only-key', 'GEMINI_MODEL': 'test-only-model'}), patch.object(translator, 'PATH', path), patch.object(translator.urllib.request, 'urlopen', return_value=io.BytesIO(json.dumps(response).encode())), patch('builtins.print'):
                translator.main()
            result = json.loads(path.read_text(encoding='utf8'))[0]['words'][0]
            self.assertEqual(result['viword'], 'Bản sửa tay')
            self.assertEqual(result['example_vi'], row['example_vi'])
            self.assertEqual(result['review_status'], 'pending')
            with patch.dict(translator.os.environ, {'GEMINI_API_KEY': 'test-only-key', 'GEMINI_MODEL': 'test-only-model'}), patch.object(translator, 'PATH', path), patch.object(translator.urllib.request, 'urlopen') as network:
                translator.main()
                network.assert_not_called()


if __name__ == '__main__':
    unittest.main()
