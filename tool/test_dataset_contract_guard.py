import copy
import unittest
from dataset_contract_guard import rag_errors


class RagGuardTests(unittest.TestCase):
    def setUp(self):
        common = dict(source_id='studydeck_original', source_url='https://example.invalid',
                      license_id='license.fixture', language='en', review_status='DRAFT',
                      content_version='1.0.0', topic='tag.demo', knowledge_tags=['tag.demo'], status='DRAFT')
        metadata = dict(external_id='document.demo', review_status='DRAFT', content_version='1.0.0',
                        language='en', license_id='license.fixture', source_ids=['studydeck_original'],
                        is_active=False, content_origin='SYNTHETIC_TEST')
        doc = dict(common, metadata=metadata, document_id='document.demo', rights_state='UNVERIFIED')
        chunk = dict(common, metadata=dict(metadata, external_id='chunk.demo'), document_id='document.demo')
        self.records = [{'schema': 'rag/knowledge_document', 'record': doc},
                        {'schema': 'rag/knowledge_chunk', 'record': chunk}]

    def errors(self, mode='fixture'):
        return rag_errors(self.records, tag_ids={'tag.demo'},
                          source_status={'studydeck_original': 'APPROVED_SOURCE'}, mode=mode)

    def test_consistent_offline_draft(self):
        self.assertEqual([], self.errors())

    def test_three_original_probes_rejected(self):
        for field, value, code in [('review_status', 'APPROVED', 'RAG_METADATA_REVIEW_STATUS'),
                                   ('content_version', '9.0.0', 'RAG_METADATA_CONTENT_VERSION'),
                                   ('topic', 'tag.unknown', 'RAG_TOPIC')]:
            original = copy.deepcopy(self.records)
            with self.subTest(field=field):
                self.records[0]['record'][field] = value
                self.assertTrue(any(e.startswith(code + ':') for e in self.errors()))
            self.records = original

    def test_parent_version(self):
        self.records[1]['record']['content_version'] = '2.0.0'
        self.assertTrue(any(e.startswith('RAG_PARENT_CONTENT_VERSION:') for e in self.errors()))

    def test_missing_parent(self):
        self.records.pop(0)
        self.assertTrue(any(e.startswith('RAG_PARENT_MISSING:') for e in self.errors()))

    def test_unknown_tag(self):
        self.records[0]['record']['knowledge_tags'].append('tag.unknown')
        self.assertTrue(any(e.startswith('RAG_KNOWLEDGE_TAG:') for e in self.errors()))

    def test_scoring_keys_never_admitted(self):
        self.records[0]['record']['nested'] = {'answer_key': 'synthetic'}
        self.assertTrue(any(e.startswith('RAG_PRIVATE_SCORING:') for e in self.errors()))

    def test_draft_withdrawn_restricted_not_production(self):
        for status in ('DRAFT', 'WITHDRAWN'):
            with self.subTest(status=status):
                self.records[0]['record']['status'] = status
                self.records[0]['record']['rights_state'] = 'RESTRICTED'
                self.assertTrue(any(e.startswith('RAG_RELEASE_GATE:') for e in self.errors('production')))

    def test_blocked_source(self):
        self.records[0]['record']['source_id'] = 'tid'
        self.assertTrue(any(e.startswith('RAG_BLOCKED_SOURCE:') for e in self.errors()))


if __name__ == '__main__':
    unittest.main()
