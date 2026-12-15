"""Offline regression/adversarial tests for lossless CEFR candidate transport."""
from collections import Counter
from copy import deepcopy
import json
import unittest

import normalize_cefr_vocabulary as normalizer


class CefrNormalizationTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.output = normalizer.build()
        cls.rows = normalizer.load(normalizer.ROOT / 'scratch/vocab_cefr/all_cefr_a1_b2.json')
        cls.atlas = {r['id']: r for r in normalizer.load(
            normalizer.ROOT / 'tool/content_sources/word_atlas.json')}
        cls.words = [w for lesson in cls.output['lessons'] for w in lesson['payload']['words']]

    def test_all_records_and_original_fields_survive_exactly(self):
        summary = normalizer.validate(self.output, self.rows)
        self.assertEqual(summary['words'], 7801)
        self.assertEqual([w['id'] for w in self.words], [r['id'] for r in self.rows])
        for word, row in zip(self.words, self.rows):
            self.assertEqual({key: word[key] for key in row}, row)

    def test_enriched_is_subset_not_appended(self):
        self.assertEqual(Counter(w['enrichment_status'] for w in self.words),
                         {'enriched': 5536, 'metadata_only': 2265})
        self.assertEqual(len({w['id'] for w in self.words}), 7801)

    def test_root_rights_evidence_and_public_access_limit_are_explicit(self):
        evidence = self.output['rights_verification']
        self.assertEqual(evidence['url'], 'https://cefr-j.org/download_eng.html')
        self.assertEqual(evidence['retrieved_date'], '2026-12-15')
        self.assertIn('Yukio Tono', evidence['citation'])
        self.assertFalse(evidence['expert_content_approval'])
        self.assertFalse(self.output['access_notice']['pending_review_is_private'])
        self.assertEqual(self.output['admission'], normalizer.ADMISSION)
        for lesson in self.output['lessons']:
            self.assertEqual(lesson['payload']['rights_verification'], evidence)
            self.assertFalse(lesson['payload']['access_notice']['pending_review_is_private'])

    def test_about_same_spelling_two_pos_never_merged(self):
        words = [w for w in self.words if w['title'] == 'about']
        self.assertEqual(len(words), 2)
        adv = next(w for w in words if w['cefrj_pos'] == 'adverb')
        prep = next(w for w in words if w['cefrj_pos'] == 'preposition')
        self.assertEqual(adv['id'], 961605969894)
        self.assertEqual(prep['id'], 832150758452)
        self.assertIn('known_about_adverb_examples_use_preposition',
                      [f['code'] for f in adv['quality_flags']])
        self.assertNotIn('known_about_adverb_examples_use_preposition',
                         [f['code'] for f in prep['quality_flags']])
        self.assertEqual(adv['example'], prep['example'])  # Retained evidence, not repaired.

    def test_wrong_pos_candidates_have_no_borrowed_content(self):
        rows = [w for w in self.words if w['join_status'] == 'word_only_pos_diff']
        self.assertEqual(len(rows), 101)
        for row in rows:
            self.assertIn('wrong_pos_candidate_not_attached', [f['code'] for f in row['quality_flags']])
            self.assertTrue(all(not row[field] for field in
                                normalizer.CONTENT_FIELDS + normalizer.LIST_FIELDS))

    def test_no_fabricated_translation_audio_or_approval(self):
        self.assertEqual(sum(bool(w['viword']) for w in self.words), 334)
        for word, row in zip(self.words, self.rows):
            self.assertEqual(word['viword'], row['viword'])
            self.assertEqual(word['example_vi'], row['example_vi'])
            self.assertEqual(word['ipa_us'], row['ipa_us'])
            self.assertEqual(word['ipa_uk'], row['ipa_uk'])
            self.assertNotIn('audio_url', word)
            self.assertEqual(word['review_status'], 'pending')
            self.assertEqual(word['admission'], normalizer.ADMISSION)

    def test_lesson_envelope_survives_importer_json_content_roundtrip(self):
        for index, lesson in enumerate(self.output['lessons']):
            # Independently reproduce public Flutter loader's envelope checks;
            # this is a transport probe, not an actual importer or DB test.
            row = {'order_index': index, 'content': json.dumps(lesson, ensure_ascii=False)}
            envelope = json.loads(row['content'])
            payload = envelope['payload']
            self.assertEqual(envelope['format'], 'studydeck.catalog.lesson.v1')
            self.assertEqual(envelope['kind'], 'vocabulary_topic')
            self.assertEqual(envelope['external_id'], payload['id'])
            self.assertEqual(payload['level'], normalizer.LEVELS[index])
            self.assertEqual(len(payload['words']), normalizer.COUNTS[payload['level']])
            self.assertEqual(row['order_index'], index)
            self.assertEqual(payload, lesson['payload'])

    def test_numeric_ids_need_bigint_without_js_precision_loss(self):
        self.assertTrue(all(2**31 <= w['id'] <= 2**53 - 1 for w in self.words))
        self.assertTrue(all(int(float(w['id'])) == w['id'] for w in self.words))

    def test_tampered_order_rejected(self):
        output = deepcopy(self.output)
        words = output['lessons'][0]['payload']['words']
        words[0], words[1] = words[1], words[0]
        with self.assertRaisesRegex(ValueError, 'Order/IDs'):
            normalizer.validate(output, self.rows)

    def test_silent_drop_rejected(self):
        output = deepcopy(self.output)
        output['lessons'][0]['payload']['words'].pop()
        with self.assertRaisesRegex(ValueError, 'count mismatch'):
            normalizer.validate(output, self.rows)

    def test_silent_semantic_edit_rejected(self):
        output = deepcopy(self.output)
        output['lessons'][0]['payload']['words'][0]['description'] = 'invented'
        with self.assertRaisesRegex(ValueError, 'Original field changed'):
            normalizer.validate(output, self.rows)

    def test_auto_approval_rejected(self):
        output = deepcopy(self.output)
        output['lessons'][0]['payload']['words'][0]['review_status'] = 'approved'
        with self.assertRaises(ValueError):
            normalizer.validate(output, self.rows)

    def test_wrong_sense_pointer_rejected(self):
        row = deepcopy(next(r for r in self.rows if r['join_status'] == 'enriched_word_atlas'))
        row['word_atlas_sense_index'] = 9999
        with self.assertRaisesRegex(ValueError, 'Invalid sense'):
            normalizer.normalize_word(row, self.atlas)

    def test_definition_drift_rejected(self):
        row = deepcopy(next(r for r in self.rows if r['join_status'] == 'enriched_word_atlas'))
        row['description'] = 'invented meaning'
        with self.assertRaisesRegex(ValueError, 'Definition source drift'):
            normalizer.normalize_word(row, self.atlas)

    def test_wrong_pos_candidate_cannot_attach_content(self):
        row = deepcopy(next(r for r in self.rows if r['join_status'] == 'word_only_pos_diff'))
        row['description'] = 'borrowed wrong-POS definition'
        with self.assertRaisesRegex(ValueError, 'Metadata-only row'):
            normalizer.normalize_word(row, self.atlas)

    def test_duplicate_json_keys_rejected(self):
        with self.assertRaisesRegex(ValueError, 'Duplicate JSON property'):
            json.loads('{"id":1,"id":2}', object_pairs_hook=normalizer.unique_object)

    def test_original_id_reassignment_rejected(self):
        row = deepcopy(self.rows[0])
        row['id'] += 1
        with self.assertRaisesRegex(ValueError, 'Original deterministic ID'):
            normalizer.normalize_word(row, self.atlas)


class IndependentImporterContractTest(unittest.TestCase):
    """Exercise p12's in-memory API only; never write its artifacts or SQL files."""

    @classmethod
    def setUpClass(cls):
        import prepare_expanded_vocabulary as importer
        cls.importer = importer
        cls.source = normalizer.build()
        cls.source_hash = normalizer.canonical_hash(cls.source)
        cls.doc, cls.course, cls.lessons = importer.prepare_import(cls.source, 'cefr')

    def test_importer_does_not_mutate_normalizer_input(self):
        self.assertEqual(normalizer.canonical_hash(self.source), self.source_hash)

    def test_all_ids_and_metadata_preserved_in_json_content(self):
        self.assertEqual(len(self.source['lessons']), 4)
        partition = self.doc.get('import_partition')
        if partition:
            self.assertEqual(partition['source_lesson_count'], 4)
            self.assertEqual(partition['max_words_per_lesson'], 200)
            self.assertEqual(len(self.lessons), 41)
        else:
            self.assertEqual(len(self.lessons), 4)
        all_words = []
        for order, projection in enumerate(self.lessons):
            self.assertEqual(projection['order_index'], order)
            all_words.extend(json.loads(projection['content'])['payload']['words'])
        raw_words = [w for lesson in self.source['lessons'] for w in lesson['payload']['words']]
        self.assertEqual(len(all_words), len(raw_words))
        for source_word, imported_word in zip(raw_words, all_words):
            self.assertEqual({k: imported_word[k] for k in source_word}, source_word)
        for original in self.source['lessons']:
            children = [json.loads(p['content']) for p in self.lessons
                        if json.loads(p['content']).get('source_group_id',
                             json.loads(p['content'])['payload']['id']) == original['payload']['id']]
            reconstructed = []
            for index, envelope in enumerate(children):
                self.assertEqual(envelope['external_id'], envelope['payload']['id'])
                self.assertEqual(envelope['payload']['sources'], original['payload']['sources'])
                if partition:
                    self.assertEqual(envelope['source_partition']['index'], index)
                    self.assertEqual(envelope['source_partition']['offset'], len(reconstructed))
                    self.assertEqual(envelope['source_group_word_count'], len(original['payload']['words']))
                    self.assertEqual(envelope['source_group_metadata']['payload_metadata'],
                                     {k: v for k, v in original['payload'].items() if k != 'words'})
                    self.assertEqual({k: v for k, v in envelope['source_group_metadata'].items()
                                      if k != 'payload_metadata'},
                                     {k: v for k, v in original.items() if k != 'payload'})
                reconstructed.extend(envelope['payload']['words'])
            for source_word, imported_word in zip(original['payload']['words'], reconstructed):
                self.assertEqual({k: imported_word[k] for k in source_word}, source_word)
            self.assertEqual(len(reconstructed), len(original['payload']['words']))

    def test_bindings_are_bijective_and_projection_preserves_blanks(self):
        seen = set()
        count = 0
        for projection in self.lessons:
            envelope = json.loads(projection['content'])
            bindings = envelope['vocabulary_bindings']
            self.assertEqual(len(bindings), len(projection['words']))
            for word, binding, projected in zip(envelope['payload']['words'], bindings, projection['words']):
                self.assertEqual(binding['original_id'], word['id'])
                self.assertEqual(binding['vocabulary_id'], projected['id'])
                self.assertEqual(projected['lesson_id'], projection['id'])
                self.assertEqual(projected['meaning'], word['viword'])
                self.assertEqual(projected['example'], word['example'])
                self.assertIsNone(projected['audio_url'])
                self.assertNotIn(projected['id'], seen)
                seen.add(projected['id'])
                count += 1
        self.assertEqual(count, 7801)

    def test_pending_release_separate_namespace_and_no_false_rights(self):
        release = json.loads(self.course['description'])
        self.assertEqual(release['state'], 'pending_review')
        self.assertEqual(release['review_status'], 'pending')
        self.assertEqual(release['admission'], normalizer.ADMISSION)
        self.assertEqual(self.course['topic'], 'studydeck.catalog.v1.expanded_cefr')
        for lesson in self.lessons:
            payload = json.loads(lesson['content'])['payload']
            self.assertEqual(payload['admission'], normalizer.ADMISSION)

    def test_flags_compatible_with_importer_report_aggregation(self):
        flags = Counter(f['code'] for lesson in self.doc['lessons']
                        for w in lesson['payload']['words'] for f in w['quality_flags'])
        self.assertEqual(flags['wrong_pos_candidate_not_attached'], 101)
        self.assertEqual(flags['known_about_adverb_examples_use_preposition'], 1)

    def test_uuid_namespace_is_stable_and_distinct_from_topic(self):
        ident = self.source['lessons'][0]['payload']['words'][0]['id']
        uid = self.importer.stable_uuid('cefr', 'word', ident)
        self.assertEqual(uid, self.importer.stable_uuid('cefr', 'word', ident))
        self.assertNotEqual(uid, self.importer.stable_uuid('topic', 'word', ident))
        self.assertNotEqual(uid, self.importer.stable_uuid('cefr', 'word', str(ident)))

    def test_compile_offline_batches_cover_each_record_once(self):
        _, batches, course, lessons = self.importer.compile_import(self.source, 'cefr', 100)
        self.assertEqual(sum(b['word_count'] for b in batches), 7801)
        expected_lessons = 41 if self.doc.get('import_partition') else 4
        self.assertEqual(sum(b['kind'] == 'metadata' for b in batches), expected_lessons)
        self.assertEqual(len(batches), 80 + expected_lessons)
        self.assertEqual(len({b['file'] for b in batches}), 80 + expected_lessons)
        self.assertEqual(len(lessons), expected_lessons)
        if self.doc.get('import_partition'):
            self.assertTrue(all(len(b['sql'].encode('utf-8')) <= self.importer.MAX_SQL_BYTES for b in batches))
        self.assertEqual(course, self.course)
        self.assertEqual(normalizer.canonical_hash(self.source), self.source_hash)


if __name__ == '__main__':
    unittest.main()
