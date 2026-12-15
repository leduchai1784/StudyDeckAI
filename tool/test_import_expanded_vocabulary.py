"""Local snapshot comparison checks; no network or credentials."""
import copy
import unittest

import import_expanded_vocabulary as importer
import prepare_expanded_vocabulary as p
from test_expanded_vocabulary import fixture


class ComparisonTests(unittest.TestCase):
    def setUp(self):
        _, _, course, lessons = p.compile_import(fixture(), 'topic')
        lesson = lessons[0]
        self.wanted = {'courses': {course['id']: course},
                       'lessons': {lesson['id']: {k: v for k, v in lesson.items() if k != 'words'}},
                       'vocabulary': {w['id']: w for w in lesson['words']}}
        self.actual = {table: [copy.deepcopy(row) for row in rows.values()]
                       for table, rows in self.wanted.items()}
        self.prefix = {lesson['id']: {p.digest(lesson['content'][:50]), p.digest(lesson['content'])}}

    def test_missing_and_identical(self):
        result = importer.compare({table: [] for table in self.wanted}, self.wanted, self.prefix)
        self.assertTrue(all(state == 'missing' for rows in result.values() for state in rows.values()))
        self.actual['courses'][0]['created_at'] = 'preserved server field'
        result = importer.compare(self.actual, self.wanted, self.prefix)
        self.assertTrue(all(state == 'identical' for rows in result.values() for state in rows.values()))

    def test_content_conflict_rejected(self):
        for table, field in (('courses', 'description'), ('lessons', 'content'), ('vocabulary', 'term')):
            changed = copy.deepcopy(self.actual)
            changed[table][0][field] = 'MANUAL'
            with self.assertRaisesRegex(ValueError, 'content conflict'):
                importer.compare(changed, self.wanted, self.prefix)

    def test_only_pinned_prefix_can_resume(self):
        self.actual['lessons'][0]['content'] = self.actual['lessons'][0]['content'][:50]
        result = importer.compare(self.actual, self.wanted, self.prefix)
        self.assertEqual(list(result['lessons'].values()), ['partial'])
        with self.assertRaises(ValueError):
            importer.compare(self.actual, self.wanted, self.prefix, allow_partial=False)

    def test_namespace_extras_and_review_conflicts_rejected(self):
        for table in self.wanted:
            changed = copy.deepcopy(self.actual)
            extra = copy.deepcopy(changed[table][0])
            extra['id'] = 'eeeeeeee-eeee-4eee-aeee-eeeeeeeeeeee'
            changed[table].append(extra)
            with self.assertRaises(ValueError):
                importer.compare(changed, self.wanted, self.prefix)
            changed = copy.deepcopy(self.actual)
            changed[table][0]['review_status'] = 'approved'
            with self.assertRaisesRegex(ValueError, 'review state'):
                importer.compare(changed, self.wanted, self.prefix)


if __name__ == '__main__':
    unittest.main(verbosity=2)
