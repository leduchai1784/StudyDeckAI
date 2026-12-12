import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import translate_ielts_vi as translator


class TranslationTests(unittest.TestCase):
    def test_fills_missing_fields_without_overwriting_manual_translation(self):
        word = {'id': 1, 'title': 'test', 'part_of_speech': 'n.', 'description': 'an assessment', 'example': 'A test.', 'collocations': ['a test'], 'viword': 'Bản sửa tay', 'review_status': 'pending'}
        row = {'id': 1, 'viword': 'bài kiểm tra', 'videscription': 'một hoạt động đánh giá', 'example_vi': 'Một bài kiểm tra.', 'collocations_vi': ['một bài kiểm tra']}
        response = {'candidates': [{'content': {'parts': [{'text': json.dumps([row])}]}}]}
        with tempfile.TemporaryDirectory(dir=translator.ROOT / 'tool') as directory:
            path = Path(directory) / 'data.json'
            path.write_text(json.dumps([{'id': 'topic', 'words': [word]}]), encoding='utf8')
            with patch.object(translator, 'PATH', path), patch.object(translator.urllib.request, 'urlopen', return_value=io.BytesIO(json.dumps(response).encode())), patch('builtins.print'):
                translator.main()
            result = json.loads(path.read_text(encoding='utf8'))[0]['words'][0]
            self.assertEqual(result['viword'], 'Bản sửa tay')
            self.assertEqual(result['example_vi'], row['example_vi'])
            self.assertEqual(result['review_status'], 'pending')
            with patch.object(translator, 'PATH', path), patch.object(translator.urllib.request, 'urlopen') as network:
                translator.main()
                network.assert_not_called()


if __name__ == '__main__':
    unittest.main()
