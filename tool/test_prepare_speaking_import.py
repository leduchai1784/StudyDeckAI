import copy
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import prepare_speaking_import as p


class SpeakingPreparationTest(unittest.TestCase):
    def fixture(self, mutate):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / 'assets/data').mkdir(parents=True)
            for filename, _, _ in p.SOURCES:
                data = json.loads((p.ROOT / 'assets/data' / filename).read_bytes())
                mutate(filename, data)
                (root / 'assets/data' / filename).write_text(p.encode(data), encoding='utf-8')
            with patch.object(p, 'ROOT', root):
                return p.prepare()

    def test_repeated_topic_number_in_same_source_rejected(self):
        def duplicate(name, rows):
            if 'compulsory' in name:
                rows[1]['topicNumber'] = rows[0]['topicNumber']
        with self.assertRaises(ValueError):
            self.fixture(duplicate)

    def test_missing_cue_or_question_rejected(self):
        def no_cue(name, rows):
            if 'part2_3' in name:
                rows[0]['cueCardPrompts'] = []
        with self.assertRaises(ValueError):
            self.fixture(no_cue)
        def no_question(name, rows):
            if 'compulsory' in name:
                rows[0]['questions'][0] = ''
        with self.assertRaises(ValueError):
            self.fixture(no_question)

    def test_delimiter_source_cannot_escape_transaction(self):
        plan, _ = p.prepare()
        altered = copy.deepcopy(plan)
        altered['courses'][0]['title'] = '$speaking_import$'
        with self.assertRaises(ValueError):
            p.sql_for(altered)


if __name__ == '__main__':
    unittest.main()
