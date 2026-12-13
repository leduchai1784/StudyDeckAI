"""Codex regression probes plus additional rehashed, structurally valid negatives."""
import copy
import pathlib
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "validators"))
from validate_dataset import Engine, read, record_checksum

PROBES = ("RAG_REVIEW_STATUS", "RAG_CONTENT_VERSION", "RAG_TOPIC_UNKNOWN")


def negatives(engine, base):
    def set_value(target, field, value):
        return lambda doc, chunk: (doc if target == 'doc' else chunk).__setitem__(field, value)

    def metadata(target, field, value):
        return lambda doc, chunk: (doc if target == 'doc' else chunk)['metadata'].__setitem__(field, value)

    def parent_version(doc, chunk):
        chunk['content_version'] = chunk['metadata']['content_version'] = '1.0.2'

    def parent_license(doc, chunk):
        new = 'license.studydeck-alt-synthetic'
        chunk['license_id'] = chunk['metadata']['license_id'] = new
        chunk['attribution']['license_id'] = new
        chunk['source_references'][0]['license_id'] = new

    def active_chunk(doc, chunk):
        chunk['status'] = 'ACTIVE'
        chunk['review_status'] = chunk['metadata']['review_status'] = 'APPROVED'
        chunk['metadata']['is_active'] = True
        chunk['metadata'].update(content_origin='AI_ASSISTED', reviewed_at=chunk['metadata']['updated_at'],
                                 reviewer_id='synthetic-negative-test', review_evidence_id='review.synthetic-negative-test')

    def tag_only(doc, chunk):
        other = next(k for k in engine.cat['knowledge_tags'] if k != doc['topic'])
        chunk['knowledge_tags'].append(other)

    def scorer_source(doc, chunk):
        chunk['source_references'][0]['source_item_id'] = 'placement.private.synthetic-not-a-key'

    cases = (
        ('unknown-parent', 'UNKNOWN_DOCUMENT', set_value('chunk','document_id','document.synthetic-missing')),
        ('parent-version', 'RAG_PARENT_VERSION', parent_version),
        ('parent-source', 'RAG_PARENT_SOURCE', set_value('chunk','source_url','https://example.invalid/synthetic-source')),
        ('parent-license', 'RAG_PARENT_LICENSE', parent_license),
        ('withdrawn-parent', 'RAG_PARENT_LIFECYCLE', set_value('doc','status','WITHDRAWN')),
        ('withdrawn-chunk', 'RAG_WITHDRAWN', set_value('chunk','status','WITHDRAWN')),
        ('restricted-parent', 'RAG_PARENT_RIGHTS', set_value('doc','rights_state','RESTRICTED')),
        ('active-unapproved-rights', 'RAG_PARENT_RIGHTS', active_chunk),
        ('active-draft-parent', 'RAG_PARENT_LIFECYCLE', active_chunk),
        ('scorer-only', 'RAG_SCORER_ONLY', scorer_source),
        ('metadata-language', 'RAG_METADATA_LANGUAGE', metadata('doc','language','vi')),
        ('metadata-license', 'RAG_METADATA_LICENSE', metadata('chunk','license_id','license.studydeck-other')),
        ('topic-outside-knowledge-tags','RAG_TOPIC_MEMBERSHIP', set_value('chunk','knowledge_tags',[next(k for k in engine.cat['knowledge_tags'] if k!=base[0]['record']['topic'])])),
        ('unknown-knowledge-tag', 'BAD_REFERENCE', set_value('chunk','knowledge_tags',[base[0]['record']['topic'],'tag.pilot.nonexistent'])),
        ('chunk-tag-not-in-parent','RAG_PARENT_TOPIC',tag_only),
    )
    for name, code, mutate in cases:
        rows = copy.deepcopy(base)
        doc, chunk = (r['record'] for r in rows)
        mutate(doc, chunk)
        for rec in (doc, chunk):
            rec['metadata']['checksum'] = record_checksum(rec)
        yield name, code, rows


class RagSemanticTests(unittest.TestCase):
    def test_all_exact_semantic_negatives(self):
        engine = Engine(ROOT)
        proposals = read(ROOT / 'tests/fixtures/rag-codex-probes.json')
        self.assertEqual(len(proposals), 3)
        self.assertEqual(
            [x['case_id'] for x in proposals],
            [f'reviewer-rag-{k}' for k in ('review_status','content_version','topic')])
        draft = next(x['records'] for x in read(ROOT/'examples/valid/contract_cases.json')
                     if x['case_id']=='rag-lineage-and-abstention')
        pair = [r for r in draft if r['schema'] in ('rag/knowledge_document','rag/knowledge_chunk')]
        self.assertEqual(engine.bundle(pair), [])
        cases = [(p['case_id'], c, p['records']) for p,c in zip(proposals, PROBES)]
        cases += list(negatives(engine, pair))
        self.assertEqual(len(cases), 18)
        for name, expected, rows in cases:
            with self.subTest(case=name):
                for row in rows:
                    self.assertEqual(engine.structural(row['schema'],row['record']), [])
                    if 'metadata' not in row['record']: continue
                    self.assertEqual(record_checksum(row['record']), row['record']['metadata']['checksum'])
                errors = engine.bundle(rows)
                self.assertTrue(any(s.startswith(expected+':') for s in errors), errors)
                self.assertFalse(any(s.startswith(('SCHEMA:','RECORD_CHECKSUM:','CONTENT_HASH:')) for s in errors), errors)
