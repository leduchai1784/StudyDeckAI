"""Review the exact real catalog plan offline; no Cloud transport."""
from copy import deepcopy
import json
from pathlib import Path
import sys
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parent))
import prune_incomplete_vocabulary as p
from audit_cefr_completeness import missing


class PrunePlanTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not (p.OUT/'before.json').exists():
            raise unittest.SkipTest('Requires the private owner-authorized catalog backup')
        cls.before=json.loads((p.OUT/'before.json').read_text(encoding='utf-8'))
        cls.expected,cls.removed,cls.counts,cls.instructions=p.plan(cls.before)

    def test_exact_source_scope_and_six_required_fields(self):
        self.assertEqual(len(self.removed),14385)
        self.assertEqual(len(self.expected['vocabulary']),714)
        self.assertEqual([self.counts[n]['kept'] for n in p.NAMESPACES],[334,380])
        self.assertEqual(self.before,json.loads((p.OUT/'before.json').read_text(encoding='utf-8')))
        for lesson in self.expected['lessons']:
            doc=json.loads(lesson['content'])
            self.assertEqual(len(doc['payload']['words']),len(doc['vocabulary_bindings']))
            self.assertTrue(all(not missing(w) for w in doc['payload']['words']))

    def test_retained_words_keep_exact_every_field_order_and_identity(self):
        before={l['id']:l for l in self.before['lessons']}
        rows={w['id']:w for w in self.before['vocabulary']}
        for row in self.expected['vocabulary']: self.assertEqual(row,rows[row['id']])
        for lesson in self.expected['lessons']:
            source=json.loads(before[lesson['id']]['content']);after=json.loads(lesson['content'])
            self.assertEqual(after['payload']['words'],[w for w in source['payload']['words'] if not missing(w)])
            keep={w['id'] for w in after['payload']['words']}
            self.assertEqual(after['vocabulary_bindings'],[b for b in source['vocabulary_bindings'] if b['original_id'] in keep])
        # No source artifacts or pending reference datasets outside this pair enter the plan.
        self.assertEqual({c['topic'] for c in self.expected['courses']},set(p.NAMESPACES))

    def test_mismatched_projection_or_duplicate_binding_stops(self):
        changed=deepcopy(self.before);changed['vocabulary'][0]['meaning']='UNEXPECTED'
        with self.assertRaisesRegex(ValueError,'mismatch'): p.plan(changed)
        changed=deepcopy(self.before);doc=json.loads(changed['lessons'][0]['content'])
        doc['vocabulary_bindings'].append(doc['vocabulary_bindings'][0])
        changed['lessons'][0]['content']=json.dumps(doc)
        with self.assertRaisesRegex(ValueError,'identity'): p.plan(changed)

    def test_cannot_delete_an_approved_or_rejected_word(self):
        changed=deepcopy(self.before);target=self.removed[0]['id']
        next(w for w in changed['vocabulary'] if w['id']==target)['review_status']='approved'
        with self.assertRaisesRegex(ValueError,'Refuse'): p.plan(changed)


if __name__=='__main__': unittest.main()
