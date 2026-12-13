import unittest
from content_identity_adapter import binding


class IdentityAdapterTests(unittest.TestCase):
    def test_uuid_identity_preserved(self):
        uid = '11111111-1111-4111-8111-111111111111'
        query, values = binding('studydeck', 'lesson', 'lesson.a', uid, '1.0.0', 'a'*64)
        self.assertNotIn(uid, query)
        self.assertEqual(values[6], uid)
        self.assertEqual(values[2], 'lesson.a')

    def test_legacy_int_preserved(self):
        self.assertEqual(binding('legacy', 'eduword', 'sense.a', 42, '1.0.0', 'a'*64)[1][-1], 42)

    def test_rejects_bad_key_or_type(self):
        for entity, key in [('lesson', 42), ('eduword', True), ('other', 42)]:
            with self.subTest(entity=entity, key=key), self.assertRaises(ValueError):
                binding('studydeck', entity, 'lesson.a', key, '1.0.0', 'a'*64)

    def test_never_coerces_external_id(self):
        with self.assertRaises(ValueError):
            binding('studydeck', 'eduword', 'Lesson A', 42, '1.0.0', 'a'*64)
