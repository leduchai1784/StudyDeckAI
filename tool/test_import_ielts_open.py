import contextlib
import io
import json
import tempfile
import unittest
from pathlib import Path

import import_ielts_open as importer


class ImportTests(unittest.TestCase):
    def test_source_fields_and_manual_edits_survive_repeat_import(self):
        previous = importer.DEST
        with tempfile.TemporaryDirectory() as directory:
            importer.DEST = Path(directory) / 'topics.json'
            try:
                with contextlib.redirect_stdout(io.StringIO()):
                    importer.main()
                topics = json.loads(importer.DEST.read_text(encoding='utf8'))
                words = [word for topic in topics for word in topic['words']]
                self.assertEqual(len(topics), 19)
                self.assertEqual(len(words), 380)
                self.assertEqual(len({word['id'] for word in words}), 380)
                source = {entry['id']: entry for entry in json.loads(importer.SOURCE.read_text(encoding='utf8'))}
                for word in words:
                    entry = source[word['source_entry_id']]
                    self.assertEqual(word['description'], entry['senses'][0]['en'])
                    self.assertEqual(word['example'], entry['ex'][word['source_example_index']]['en'])
                    self.assertEqual(word['review_status'], 'pending')
                words[0]['description'] = 'Manually corrected meaning'
                importer.DEST.write_text(json.dumps(topics), encoding='utf8')
                with contextlib.redirect_stdout(io.StringIO()):
                    importer.main()
                updated = json.loads(importer.DEST.read_text(encoding='utf8'))
                self.assertEqual(topics, updated)
            finally:
                importer.DEST = previous


if __name__ == '__main__':
    unittest.main()
