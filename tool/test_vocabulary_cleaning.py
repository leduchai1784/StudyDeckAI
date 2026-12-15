"""Regression fixtures for Phase B. No Cloud, credentials or provider calls."""
from copy import deepcopy
import unittest

import vocabulary_cleaning as c
from test_vocabulary_quality import record


def entry(key='opportunity'):
    return {'id':key, 'w':key, 'uk':'/fixture/', 'us':'/fixture-us/',
            'senses':[{'pos':'n.', 'en':'A situation that makes it possible to do something.'}],
            'ex':[{'en':'An opportunity came.'}, {'en':'They offer an opportunity to study.'}]}


def donor(identity='donor'):
    r = record(identity, 'opportunity')
    r['namespace'] = 'studydeck.catalog.v1.ielts_open'
    r['payload'].update(source_id='word_atlas_cc_by_4', source_entry_id='opportunity',
                        source_sense_index=0, description=entry()['senses'][0]['en'],
                        part_of_speech='n.', viword='cơ hội', transcription='/fixture/',
                        example=entry()['ex'][1]['en'])
    r['projection'].update(meaning='cơ hội', pronunciation='/fixture/', example=entry()['ex'][1]['en'])
    return r


def legacy():
    r = record('legacy', 'opportunity')
    r['namespace'] = 'studydeck.catalog.v1.ielts_legacy'
    r['projection'].update(meaning='cơ hội', part_of_speech=None, example=None, pronunciation=None)
    r['payload'] = {'id':1, 'title':'opportunity', 'viword':'cơ hội', 'level':'IELTS', 'custom_deck_id':'original'}
    return r


class CleaningTests(unittest.TestCase):
    def test_legacy_evidence_alignment_mirrors_and_restores_absent_keys(self):
        original = [legacy(),donor()]
        after, patches, decisions, conflicts = c.enrich(original, {'opportunity':entry()})
        self.assertEqual(after[0]['payload']['description'], entry()['senses'][0]['en'])
        self.assertEqual(after[0]['projection']['part_of_speech'], 'n.')
        self.assertEqual(c.replay(original, patches), after)
        self.assertEqual(c.replay(after, patches, True), original)
        self.assertEqual(c.enrich(after, {'opportunity':entry()})[1], [])
        self.assertTrue(decisions)
        self.assertFalse(conflicts)
        self.assertEqual(original[0]['payload'].get('review_status'), after[0]['payload'].get('review_status'))
        self.assertEqual(after[0]['payload']['custom_deck_id'], 'original')
        self.assertEqual(c.atlas_identity(after[0], {'opportunity':entry()}), ('opportunity',0,'noun'))

    def test_word_only_no_pos_and_unapproved_alignment_are_not_enriched(self):
        a, d = legacy(), donor()
        a['projection']['meaning'] = a['payload']['viword'] = 'khác nghĩa'
        self.assertEqual(c.enrich([a,d], {'opportunity':entry()})[1], [])
        a = legacy()
        a['projection']['term'] = a['payload']['title'] = 'unlisted'
        self.assertEqual(c.enrich([a], {'opportunity':entry()})[1], [])

    def test_existing_pos_conflict_blocks_legacy_alignment(self):
        a = legacy()
        a['projection']['part_of_speech'] = 'v.'
        self.assertEqual(c.enrich([a,donor()], {'opportunity':entry()})[1], [])

    def test_missing_projection_does_not_overwrite_conflicting_payload(self):
        a = legacy()
        a['payload']['transcription'] = 'conflicting existing IPA'
        after, changes, _, conflicts = c.enrich([a,donor()], {'opportunity':entry()})
        self.assertEqual(after[0]['payload']['transcription'], a['payload']['transcription'])
        self.assertTrue(conflicts)
        self.assertFalse(any(x['field']=='transcription' for x in changes))

    def test_stale_value_absent_null_and_identity_rejected(self):
        original=[legacy(),donor()]
        _, patches, _, _=c.enrich(original, {'opportunity':entry()})
        for mutation in ('value','presence','identity'):
            changed=deepcopy(original)
            if mutation=='value': changed[0]['projection']['pronunciation']='concurrent'
            if mutation=='presence': changed[0]['payload']['description']=None
            if mutation=='identity': changed[0]['original_id']=99
            with self.assertRaises(ValueError): c.replay(changed,patches)

    def test_duplicate_classes_preserve_sense_pos_and_memberships(self):
        a,b,d=donor('a'),donor('b'),donor('d')
        b['lesson_id']='another'
        d['projection']['part_of_speech']='v.'
        atlas={'opportunity':entry()}
        result=c.canonical_mapping([a,b,d],atlas)
        rows={r['id']:r for r in result['records']}
        self.assertEqual(rows['a']['canonical_id'],rows['b']['canonical_id'])
        self.assertNotEqual(rows['a']['canonical_id'],rows['d']['canonical_id'])
        self.assertEqual(rows['b']['lesson_id'],'another')
        self.assertEqual(result['mapped_repeat_records'],1)
        self.assertFalse(result['recommendation_suppression_enabled'])
        self.assertIn('same_word_different_pos',result['term_groups'][0]['classifications'])

    def test_missing_pos_duplicate_stays_singleton(self):
        a,b=legacy(),legacy()
        b['id']='another'
        result=c.canonical_mapping([a,b],{'opportunity':entry()})
        self.assertEqual(result['mapped_repeat_records'],0)

    def test_volunteer_correction_is_exact_old_example_only_and_invalidates_translation(self):
        e=entry('volunteer')
        e['senses'][0]['en']='someone who freely offers to help, usually without payment'
        e['ex']=[{'en':'A volunteer helped us carry the boxes upstairs.'}, {'en':'Students can volunteer in their communities.'}]
        d=donor()
        d['projection'].update(term='volunteer',example=e['ex'][1]['en'])
        d['payload'].update(title='volunteer',source_entry_id='volunteer',description=e['senses'][0]['en'],
                            example=e['ex'][1]['en'],source_example_index=1,example_vi='old translation')
        after,changes,_,_=c.enrich([d],{'volunteer':e})
        self.assertEqual(after[0]['projection']['example'],e['ex'][0]['en'])
        self.assertEqual(after[0]['payload']['example_vi'],'')
        self.assertEqual(after[0]['payload']['source_example_index'],0)
        self.assertEqual(c.replay(after,changes,True),[d])
        d['projection']['example']=d['payload']['example']='Unrelated concurrent example.'
        self.assertEqual(c.enrich([d],{'volunteer':e})[1],[])

    def test_atlas_wrong_sense_pos_or_definition_rejected(self):
        for field,value in [('part_of_speech','v.'),('description','different'),('source_sense_index',7)]:
            d=donor();d['payload'][field]=value
            if field=='part_of_speech':d['projection'][field]=value
            self.assertIsNone(c.atlas_identity(d,{'opportunity':entry()}))

    def test_general_enrichment_conflicting_vi_donors_not_overwritten(self):
        a,b,d=donor('a'),donor('b'),donor('d')
        a['projection']['meaning']=a['payload']['viword']=''
        b['projection']['meaning']=b['payload']['viword']='different meaning'
        after,changes,_,conflicts=c.enrich([a,b,d],{'opportunity':entry()})
        self.assertEqual(after[0]['projection']['meaning'],'')
        self.assertTrue(conflicts)
        self.assertEqual(changes,[])

    def test_technical_candidate_does_not_approve_or_enable_production(self):
        d=donor()
        _,issues,_=c.inspect([d])
        candidate=c.eligibility([d],{'opportunity':entry()},issues)[0]
        self.assertTrue(candidate['technical_candidate_for_owner_review'])
        self.assertFalse(candidate['production_eligible'])
        self.assertEqual(candidate['expert_approval'],'not_recorded')

    def test_priority_counts_use_exact_join_status(self):
        r=donor();r['namespace']='studydeck.catalog.v1.expanded_cefr'
        for value,expected in [('enriched_word_atlas','P1'),('word_only_pos_diff','P2'),('cefrj_only','P2')]:
            r['payload']['join_status']=value
            self.assertEqual(c.priority(r),expected)

    def test_sql_escapes_strings_and_requires_approval_before_updates(self):
        change={'table':'vocabulary','id':'x','before':{'id':'x','example':None},
                'after':{'id':'x','example':"It's C:\\a; $phase_b$"}, 'changed_columns':['example']}
        script=c.sql([change],'hash')
        self.assertIn("It''s C:\\\\a",script)
        self.assertIn('DO $phase_b_x$',script)
        self.assertIn('Stale before-image',script)
        self.assertLess(script.index('Owner-approved patch hash required'),script.index('UPDATE'))
        with self.assertRaises(ValueError): c.sql([dict(change,changed_columns=['id'])],'hash')


if __name__=='__main__': unittest.main()
