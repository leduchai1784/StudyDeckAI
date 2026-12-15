"""Phase B: evidence-bound LOCAL enrichment, canonical sidecars and guarded SQL.

No network/apply mode. Does not approve, delete, replace IDs or change CEFR labels.
Reads the existing QA candidate and a separately refreshed read-only Cloud receipt.
"""
import argparse
from collections import Counter, defaultdict
from copy import deepcopy
import csv
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re

from vocabulary_quality import blank, canonical, digest, duplicates, extract, fields, inspect, normalized, write

VERSION = 'vocabulary-cleaning.phase-b.v1'
ATLAS_SHA = 'c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5'
POS = {'n.': 'noun', 'noun': 'noun', 'v.': 'verb', 'verb': 'verb',
       'adj.': 'adjective', 'adjective': 'adjective', 'adv.': 'adverb', 'adverb': 'adverb',
       'prep.': 'preposition', 'pron.': 'pronoun', 'det.': 'determiner',
       'num.': 'number', 'conj.': 'conjunction', 'int.': 'interjection',
       'modal v.': 'modal', 'part.': 'particle', 'phr.': 'phrase'}
# Explicit local sense decisions, not general inference from a shared headword.
# Vietnamese is an unchanged exact anchor from existing catalog records. All new
# EN/IPA/POS/examples are copied verbatim from the hash-pinned licensed snapshot.
# Each example below was read against the selected definition/POS in this task.
# These are source-backed candidate alignments, NOT human/expert approvals.
ALIGNMENTS = {
    'opportunity': ('cơ hội', 'n.', 0, 1, 'possibility to do something; noun, not a different sense'),
    'soil': ('đất trồng', 'n.', 0, 1, 'earth for growing plants; excludes verb make dirty'),
    'policy': ('chính sách', 'n.', 0, 1, 'plan guiding decisions; excludes insurance contract'),
    'mental': ('tinh thần', 'adj.', 0, 1, 'relating to mind/wellbeing; adjective'),
    'prevent': ('ngăn ngừa', 'v.', 0, 1, 'stop something happening; verb'),
    'fitness': ('thể lực', 'n.', 0, 1, 'physical health; excludes suitability for a task'),
    'demand': ('nhu cầu', 'n.', 0, 1, 'need for goods/housing; excludes strong request/verb'),
    'stress': ('căng thẳng', 'n.', 0, 1, 'mental strain; excludes syllable emphasis and verb stress'),
    'recycle': ('tái chế', 'v.', 0, 1, 'process used material for reuse; verb'),
    'laboratory': ('phòng thí nghiệm', 'n.', 0, 1, 'room equipped for scientific work; noun'),
    'climate': ('khí hậu', 'n.', 0, 1, 'long-term weather; excludes social climate'),
    'crop': ('cây trồng', 'n.', 0, 1, 'plant grown for use; excludes harvest quantity/image cropping'),
    'responsibility': ('trách nhiệm', 'n.', 0, 1, 'duty to manage/answer for results; noun'),
    'volunteer': ('tình nguyện viên', 'n.', 0, 0, 'person offering help; ex[0] noun, ex[1] is a verb and is rejected'),
}
MIRRORS = {'meaning_vi': ('meaning', 'viword'), 'definition_en': (None, 'description'),
           'ipa': ('pronunciation', 'transcription'), 'part_of_speech': ('part_of_speech', 'part_of_speech'),
           'example_en': ('example', 'example')}


def load(path):
    data = Path(path).read_bytes()
    return json.loads(data.decode('utf-16') if data[:2] in (b'\xff\xfe', b'\xfe\xff') else data.decode('utf-8-sig'))


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def pos(record):
    return POS.get(normalized(fields(record)['part_of_speech']))


def atlas_identity(record, atlas):
    """Accept a source sense only when term, exact definition AND POS agree."""
    w = record['payload']
    if w.get('source_id') == 'word_atlas_cc_by_4':
        key, index = w.get('source_entry_id'), w.get('source_sense_index')
    elif w.get('definition_source_id') == 'word_atlas_cc_by_4':
        key, index = w.get('word_atlas_entry_id'), w.get('word_atlas_sense_index')
    else:
        provenance = w.get('cleaning_provenance', {}).get(VERSION, {}).get('definition_en', {})
        if provenance.get('source_sha256') != ATLAS_SHA or provenance.get('method') != 'explicit_local_sense_alignment_not_expert_approval':
            return None
        key, index = provenance.get('source_entry_id'), provenance.get('sense_index')
    entry = atlas.get(key)
    if entry is None or type(index) is not int or not 0 <= index < len(entry['senses']):
        return None
    sense = entry['senses'][index]
    f = fields(record)
    if (normalized(f['term']) == normalized(entry['w']) and
            normalized(f['definition_en']) == normalized(sense['en']) and
            pos(record) is not None and pos(record) == POS.get(normalized(sense['pos']))):
        return key, index, pos(record)
    return None


def edit(record, target, field, value, reason, evidence, changes):
    obj = record[target]
    if field in obj and obj[field] == value:
        return
    changes.append({'id': record['id'], 'lesson_id': record['lesson_id'],
                    'original_id': record['original_id'], 'target': target, 'field': field,
                    'before_exists': field in obj, 'before': deepcopy(obj.get(field)),
                    'after_exists': True, 'after': deepcopy(value), 'reason': reason,
                    'evidence': deepcopy(evidence)})
    obj[field] = deepcopy(value)


def replay(records, changes, reverse=False):
    result = deepcopy(records)
    lookup = {r['id']: r for r in result}
    for c in reversed(changes) if reverse else changes:
        r = lookup[c['id']]
        if (r['lesson_id'], r['original_id']) != (c['lesson_id'], c['original_id']):
            raise ValueError('Identity conflict')
        old, new = ('after', 'before') if reverse else ('before', 'after')
        obj = r[c['target']]
        if (c['field'] in obj) != c[old + '_exists'] or obj.get(c['field']) != c[old]:
            raise ValueError('Before-image conflict')
        if c[new + '_exists']:
            obj[c['field']] = deepcopy(c[new])
        else:
            del obj[c['field']]
    return result


def enrich(records, atlas):
    result, changes, decisions, conflicts = deepcopy(records), [], [], []
    by_term = defaultdict(list)
    for r in records:
        by_term[normalized(fields(r)['term'])].append(r)
    for r in result:
        if not r['payload_available']:
            continue
        f = fields(r)
        term = normalized(f['term'])
        evidence_by_field = {}
        # Legacy has no POS or sense. Only this bounded explicit alignment may
        # establish both; all other Legacy words stay in the review queue.
        alignment = ALIGNMENTS.get(term)
        if r['namespace'].endswith('.ielts_legacy') and alignment:
            vi, expected_pos, sense_index, example_index, rationale = alignment
            entry = atlas[term]
            sense = entry['senses'][sense_index]
            donors = [d for d in by_term[term]
                      if atlas_identity(d, atlas) == (term, sense_index, POS[expected_pos])
                      and normalized(fields(d)['meaning_vi']) == normalized(vi)]
            if (normalized(f['meaning_vi']) == normalized(vi) and donors and
                    sense['pos'] == expected_pos and (pos(r) in (None, POS[expected_pos]))):
                evidence = {'method': 'explicit_local_sense_alignment_not_expert_approval',
                            'source_file': 'tool/content_sources/word_atlas.json', 'source_sha256': ATLAS_SHA,
                            'source_id': 'word_atlas_cc_by_4', 'source_entry_id': term,
                            'sense_index': sense_index, 'example_index': example_index,
                            'anchor_meaning_vi': f['meaning_vi'], 'rationale': rationale,
                            'donor_ids': sorted(d['id'] for d in donors),
                            'license': 'CC BY 4.0', 'attribution': 'Word Atlas contributors — CC BY 4.0',
                            'source_ai_generated_not_individually_proofread': True,
                            'expert_approved': False}
                values = {'definition_en': sense['en'], 'part_of_speech': sense['pos'],
                          'ipa': entry['uk'], 'example_en': entry['ex'][example_index]['en']}
                for name, value in values.items():
                    # Do not propagate multi-POS IPA bundles or overwrite content.
                    if name == 'ipa' and ';' in value:
                        continue
                    if blank(f[name]):
                        db, payload = MIRRORS[name]
                        if (db and not blank(r['projection'].get(db))) or not blank(r['payload'].get(payload)):
                            conflicts.append({'id': r['id'], 'field': name, 'reason': 'projection_payload_conflict'})
                            continue
                        if db:
                            edit(r, 'projection', db, value, 'source_backed_missing_field', evidence, changes)
                        edit(r, 'payload', payload, value, 'source_backed_missing_field', evidence, changes)
                        evidence_by_field[name] = evidence
                if evidence_by_field:
                    decisions.append({'id': r['id'], 'evidence': evidence})
        # General enrichment requires existing POS and a complete exact EN sense
        # anchor or verified shared dictionary sense, never word-only matching.
        key = atlas_identity(r, atlas)
        if key and pos(r):
            donors = [d for d in by_term[term] if d['id'] != r['id'] and atlas_identity(d, atlas) == key]
            for name, (db, payload) in MIRRORS.items():
                current = fields(r)[name]
                if not blank(current):
                    continue
                candidates = [(d, fields(d)[name]) for d in donors if not blank(fields(d)[name])]
                values = {normalized(v) for _, v in candidates}
                if len(values) > 1:
                    conflicts.append({'id': r['id'], 'field': name, 'reason': 'conflicting_donor_values',
                                      'donor_ids': sorted(d['id'] for d, _ in candidates)})
                    continue
                if not candidates or not blank(r['payload'].get(payload)):
                    continue
                donor, value = sorted(candidates, key=lambda pair: pair[0]['id'])[0]
                # Examples/IPA may carry POS/sense ambiguity even in matched entries.
                if name in ('ipa', 'example_en'):
                    continue
                evidence = {'method': 'same_hash_pinned_dictionary_sense_and_pos',
                            'source_sha256': ATLAS_SHA, 'donor_id': donor['id'],
                            'donor_payload_sha256': digest(donor['payload']), 'sense': list(key),
                            'translation_origin': donor['payload'].get('translation_origin'),
                            'expert_approved': False}
                if db:
                    edit(r, 'projection', db, value, 'source_backed_missing_field', evidence, changes)
                edit(r, 'payload', payload, value, 'source_backed_missing_field', evidence, changes)
                evidence_by_field[name] = evidence
        # A bounded confirmed mismatch: selected noun volunteer uses verb example.
        # Replace only the exact known old source example, not arbitrary sentences.
        key = atlas_identity(r, atlas)
        if key == ('volunteer', 0, 'noun'):
            entry = atlas['volunteer']
            old, new = entry['ex'][1]['en'], entry['ex'][0]['en']
            if r['projection'].get('example') == old and r['payload'].get('example') == old:
                evidence = {'method': 'explicit_local_example_pos_check_not_expert_approval',
                            'source_sha256': ATLAS_SHA, 'source_entry_id': 'volunteer',
                            'sense_index': 0, 'example_index': 0,
                            'rationale': 'A volunteer is a noun phrase; students to volunteer uses a verb',
                            'license': 'CC BY 4.0', 'attribution': 'Word Atlas contributors — CC BY 4.0'}
                for target in ('projection', 'payload'):
                    edit(r, target, 'example', new, 'source_backed_example_pos_correction', evidence, changes)
                if 'source_example_index' in r['payload']:
                    edit(r, 'payload', 'source_example_index', 0, 'align_example_source_mapping', evidence, changes)
                # A translated old example must not accompany a new English sentence.
                # Preserve it in provenance; clear the stale translation for review.
                if not blank(r['payload'].get('example_vi')):
                    evidence['previous_example_vi'] = r['payload']['example_vi']
                    evidence['translation_origin'] = r['payload'].get('translation_origin')
                    edit(r, 'payload', 'example_vi', '', 'invalidate_translation_of_replaced_example', evidence, changes)
                evidence_by_field['example_en'] = evidence
        if evidence_by_field:
            prior = deepcopy(r['payload'].get('cleaning_provenance', {}))
            prior[VERSION] = evidence_by_field
            edit(r, 'payload', 'cleaning_provenance', prior, 'retain_field_provenance',
                 {'source_sha256': ATLAS_SHA, 'expert_approved': False}, changes)
    return result, changes, decisions, conflicts


def canonical_mapping(records, atlas):
    """Sense-aware sidecar only. Canonical ID is an existing UUID, never a merge."""
    terms, equivalences = defaultdict(list), defaultdict(list)
    for r in records:
        f = fields(r)
        terms[normalized(f['term'])].append(r)
        if pos(r) and not blank(f['definition_en']):
            key = atlas_identity(r, atlas)
            key = ('atlas', *key) if key else ('exact_definition_pos', normalized(f['term']), pos(r), normalized(f['definition_en']))
        else:
            key = ('unresolved_singleton', r['id'])
        equivalences[key].append(r)
    mappings, groups = [], []
    for key, members in sorted(equivalences.items(), key=lambda item: canonical(item[0])):
        canonical_id = min(r['id'] for r in members)
        group_id = 'vocab-sense-' + digest(key)[:24]
        for r in members:
            mappings.append({'id': r['id'], 'canonical_id': canonical_id, 'group_id': group_id,
                             'lesson_id': r['lesson_id'], 'original_id': r['original_id'],
                             'namespace': r['namespace'], 'topic_membership': r['payload'].get('custom_deck_id'),
                             'evidence_type': key[0], 'curator_confirmed_for_recommendation': False})
    for term, members in sorted(terms.items()):
        if len(members) < 2:
            continue
        tags = []
        fingerprints = Counter(tuple(normalized(v) for v in fields(r).values()) for r in members)
        if any(n > 1 for n in fingerprints.values()): tags.append('exact_six_field_duplicate')
        known_pos = {pos(r) for r in members if pos(r)}
        if len(known_pos) > 1: tags.append('same_word_different_pos')
        if len({r['lesson_id'] for r in members}) > 1: tags.append('different_topic_or_level_membership')
        if any(pos(r) is None for r in members): tags.append('unknown_pos_requires_review')
        by_pos = defaultdict(set)
        for r in members:
            if not blank(fields(r)['definition_en']): by_pos[pos(r)].add(normalized(fields(r)['definition_en']))
        if any(len(defs) > 1 for defs in by_pos.values()): tags.append('different_sense_or_conflicting_definitions_review')
        by_sense_vi = defaultdict(set)
        for r in members:
            if pos(r) and not blank(fields(r)['definition_en']) and not blank(fields(r)['meaning_vi']):
                by_sense_vi[(pos(r),normalized(fields(r)['definition_en']))].add(normalized(fields(r)['meaning_vi']))
        if any(len(values)>1 for values in by_sense_vi.values()): tags.append('conflicting_vi_for_same_definition_review')
        sense_ids = {atlas_identity(r, atlas) for r in members if atlas_identity(r, atlas)}
        if len({(key[0], key[1]) for key in sense_ids}) > 1: tags.append('source_distinct_senses')
        authoritative = {r['payload'].get('level') for r in members if r['payload'].get('level') in ('A1','A2','B1','B2','C1','C2')}
        if len(authoritative) > 1: tags.append('conflicting_cefr_labels_review_no_relabel')
        if any(r['payload'].get('word_atlas_cefr_estimate') and r['payload'].get('word_atlas_cefr_estimate') != r['payload'].get('level') for r in members):
            tags.append('source_cefr_estimate_differs_no_relabel')
        groups.append({'normalized_term': term, 'ids': sorted(r['id'] for r in members), 'classifications': tags})
    # Spelling variants are linked only if an explicit upstream entry ID says so.
    # Do not infer equivalence by replacing -our/-or or -ise/-ize.
    variants = []
    for entry in atlas.values():
        if entry.get('uk') != entry.get('us'):
            variants.append({'source_entry_id': entry['id'], 'ipa_uk': entry.get('uk'),
                             'ipa_us': entry.get('us'), 'type': 'source_declared_pronunciation_variant',
                             'spelling_equivalence_approved': False})
    spelling_variants = []
    for key, uk, us in (('colour','colour','color'),('centre','centre','center'),
                        ('theatre','theatre','theater'),('travelling','travelling','traveling'),
                        ('organise','organise','organize'),('cheque-check','cheque','check')):
        entry = atlas.get(key)
        if entry:
            spelling_variants.append({'source_entry_id':key,'british_spelling':uk,'american_spelling':us,
                                      'source_tip_verbatim':entry.get('tip'),'source_sha256':ATLAS_SHA,
                                      'related_ids':sorted(r['id'] for r in records if normalized(fields(r)['term']) in (uk,us,normalized(entry['w']))),
                                      'status':'source_declared_variant_link_only_no_canonical_merge'})
    return {'format': VERSION, 'records': sorted(mappings, key=lambda x: x['id']),
            'term_groups': groups, 'british_american_variants': variants,
            'source_declared_spelling_variant_links':spelling_variants,
            'canonical_groups': len(equivalences),
            'multi_record_canonical_groups': sum(len(v) > 1 for v in equivalences.values()),
            'mapped_repeat_records': sum(len(v)-1 for v in equivalences.values()),
            'deletions': 0, 'progress_remap': False, 'recommendation_suppression_enabled': False}


def priority(r):
    if r['namespace'].endswith(('.cefr', '.ielts_open', '.ielts_legacy')): return 'P0'
    if r['namespace'].endswith('.expanded_cefr') and r['payload'].get('join_status') == 'enriched_word_atlas': return 'P1'
    return 'P2'


def eligibility(records, atlas, issue_rows):
    issues = {r['id']: r['codes'] for r in issue_rows}
    result = []
    for r in records:
        f, w = fields(r), r['payload']
        blockers = ['missing_' + k for k, v in f.items() if blank(v)]
        if not pos(r): blockers.append('unknown_or_compound_pos')
        if not r['payload_available']: blockers.append('no_payload_binding')
        if any(code.startswith('projection_mismatch:') for code in issues.get(r['id'], [])):
            blockers.append('projection_mismatch')
        if f['ipa'] and ';' in f['ipa']: blockers.append('multi_pronunciation_requires_pos_review')
        # Literal containment is only a triage signal. Retain unresolved source flags
        # and explicit CEFR/sense/POS warnings even after technical completeness.
        flags = [c for c in issues.get(r['id'], []) if c.startswith(('source_flag:', 'heuristic_', 'source_reports_'))]
        resolved_volunteer = atlas_identity(r, atlas) == ('volunteer', 0, 'noun') and w.get('example') == atlas['volunteer']['ex'][0]['en']
        severe = [c for c in flags if any(k in c for k in ('pos_mismatch','nonprimary_sense','known_about','broad_pos','atlas_estimate_differs'))]
        if resolved_volunteer:
            severe = [c for c in severe if 'pos_mismatch' not in c]
        if severe: blockers.append('unresolved_source_pos_sense_or_cefr_flags')
        if any('heuristic_example_literal_term_absent' == c for c in flags):
            blockers.append('example_headword_triage_requires_review')
        result.append({'id': r['id'], 'lesson_id': r['lesson_id'], 'original_id': r['original_id'],
                       'priority': priority(r), 'namespace': r['namespace'], 'term': f['term'],
                       'all_six_fields_present': all(not blank(v) for v in f.values()),
                       'technical_candidate_for_owner_review': not blockers,
                       'technical_blockers': sorted(set(blockers)), 'source_flags_retained': flags,
                       'linguistic_validation': 'source_backed_candidate_only_not_expert_validated',
                       'expert_approval': 'not_recorded', 'production_eligible': False,
                       'production_blockers': ['item_level_expert_approval', 'rights_and_access_release_decision',
                                               'approved_learning_unit_duration_prerequisites', 'online_identity_progress_acceptance']})
    return result


def source_checks(records, atlas):
    """Source agreement is evidence, not a new expert validation decision."""
    result=[]
    for r in records:
        f,w=fields(r),r['payload']
        key=atlas_identity(r,atlas)
        entry=atlas[key[0]] if key else None
        examples=[e['en'] for e in entry['ex']] if entry else []
        result.append({'id':r['id'],'priority':priority(r),'namespace':r['namespace'],
                       'term':f['term'],'dictionary_identity_and_definition_pos_match':list(key) if key else None,
                       'dictionary_source_sha256':ATLAS_SHA if key else None,
                       'example_is_existing_dictionary_sentence':f['example_en'] in examples if entry else None,
                       'example_source_index':examples.index(f['example_en']) if f['example_en'] in examples else None,
                       'ipa_matches_source_uk_or_us':f['ipa'] in (entry.get('uk'),entry.get('us')) if entry else None,
                       'cefr_original':w.get('level'),
                       'cefr_estimate_separate':w.get('word_atlas_cefr_estimate',w.get('source_cefr_estimate')),
                       'cefr_changed':False,
                       'example_pos_local_resolution':'noun_example_replaced_from_same_source' if key==('volunteer',0,'noun') and w.get('example')==atlas['volunteer']['ex'][0]['en'] else None,
                       'expert_linguistic_validation':False,
                       'review_note':'Source examples are entry-level; sentence membership alone does not validate sense or POS.'})
    return result


def legacy_review_suggestions(records, atlas, eligible, changed_ids):
    by_term=defaultdict(list)
    for r in records:
        if atlas_identity(r,atlas): by_term[normalized(fields(r)['term'])].append(r)
    e={r['id']:r for r in eligible}
    result=[]
    for r in records:
        if not r['namespace'].endswith('.ielts_legacy'): continue
        candidates={}
        for donor in by_term[normalized(fields(r)['term'])]:
            key=atlas_identity(donor,atlas)
            if key not in candidates:
                entry=atlas[key[0]]
                candidates[key]={'source_entry_id':key[0],'sense_index':key[1],'pos':key[2],
                                 'definition_en':entry['senses'][key[1]]['en'],
                                 'existing_meaning_vi':fields(donor)['meaning_vi'],
                                 'ipa_uk':entry['uk'],'source_examples':[x['en'] for x in entry['ex']],
                                 'source_sha256':ATLAS_SHA,'donor_ids':[]}
            candidates[key]['donor_ids'].append(donor['id'])
        result.append(dict(e[r['id']], improved=r['id'] in changed_ids,
                           current_fields=fields(r),same_term_source_senses=list(candidates.values()),
                           automatic_copy_allowed=False,
                           next_action='Review explicit alignment and source fields' if r['id'] in changed_ids else 'Confirm sense AND POS before copying; term alone insufficient'))
    return result


def build_snapshot(snapshot, before, after):
    """Mirror changed words by explicit binding; preserve all other lesson bytes."""
    result = deepcopy(snapshot)
    old = {r['id']: r for r in before}
    changed = {r['id']: r for r in after if r != old[r['id']]}
    for row in result['vocabulary']:
        if row['id'] in changed:
            identity = row['id']
            row.clear()
            row.update(deepcopy(changed[identity]['projection']))
    affected = {r['lesson_id'] for r in changed.values()}
    for lesson in result['lessons']:
        if lesson['id'] not in affected:
            continue
        envelope = json.loads(lesson['content'])
        mapping = {canonical(b['original_id']): b['vocabulary_id'] for b in envelope.get('vocabulary_bindings', [])}
        for word in envelope['payload']['words']:
            identity = mapping.get(canonical(word['id']), word.get('vocabulary_id'))
            if identity in changed:
                if changed[identity]['original_id'] != word['id']:
                    raise ValueError('Payload binding conflict')
                word.clear()
                word.update(deepcopy(changed[identity]['payload']))
        lesson['content'] = json.dumps(envelope, ensure_ascii=False, separators=(',', ':'))
    if extract(result) != after:
        raise ValueError('Relational/payload synchronization failed')
    return result


def table_changes(before, after):
    result = []
    for table in ('courses', 'lessons', 'vocabulary'):
        a, b = {r['id']: r for r in before[table]}, {r['id']: r for r in after[table]}
        if a.keys() != b.keys(): raise ValueError('Cannot add/delete identities')
        for key in sorted(a):
            if a[key] != b[key]:
                result.append({'table': table, 'id': key, 'before': a[key], 'after': b[key],
                               'changed_columns': [k for k in sorted(a[key].keys() | b[key].keys()) if a[key].get(k) != b[key].get(k)]})
    return result


def literal(value):
    if value is None: return 'NULL'
    if isinstance(value, str): return "E'" + value.replace('\\', '\\\\').replace("'", "''") + "'"
    raise ValueError('SQL only allows reviewed text/NULL column changes')


def sql(changes, patch_hash, reverse=False):
    # Lock BOTH tables before preflight so another catalog writer cannot race a
    # whole-lesson comparison. Locks are transaction-local; no schema/RLS changes.
    delimiter = '$phase_b$'
    while delimiter in canonical(changes):
        delimiter = delimiter[:-1] + '_x$'
    lines = ['-- PREPARED ONLY. OWNER APPROVAL REQUIRED. No Cloud execution performed.',
             '-- First set studydeck.vocabulary_phase_b_approval to the approved patch SHA256.',
             'BEGIN;', "SET LOCAL lock_timeout = '5s';", "SET LOCAL statement_timeout = '120s';",
             'LOCK TABLE public.lessons, public.vocabulary IN SHARE ROW EXCLUSIVE MODE;',
             'DO ' + delimiter, 'DECLARE affected integer;', 'BEGIN',
             "IF current_setting('studydeck.vocabulary_phase_b_approval', true) IS DISTINCT FROM " + literal(patch_hash) +
             " THEN RAISE EXCEPTION 'Owner-approved patch hash required'; END IF;"]
    rows = list(reversed(changes)) if reverse else changes
    for c in rows:
        before, after = (c['after'], c['before']) if reverse else (c['before'], c['after'])
        table = c['table']
        if table not in ('vocabulary', 'lessons'): raise ValueError('Out of scope table')
        for k in c['changed_columns']:
            allowed = ('meaning','pronunciation','part_of_speech','example') if table == 'vocabulary' else ('content',)
            if k not in allowed: raise ValueError('Out of scope column')
        lines.append(f"IF NOT EXISTS (SELECT 1 FROM public.{table} t WHERE t.id::text = {literal(c['id'])} AND to_jsonb(t) = {literal(canonical(before))}::jsonb) THEN RAISE EXCEPTION 'Stale before-image: {table} {c['id']}'; END IF;")
    for c in rows:
        before, after = (c['after'], c['before']) if reverse else (c['before'], c['after'])
        table = c['table']
        assignments = ', '.join('"' + k + '" = ' + literal(after[k]) for k in c['changed_columns'])
        lines.append(f"UPDATE public.{table} SET {assignments} WHERE id::text = {literal(c['id'])};")
        lines.append("GET DIAGNOSTICS affected = ROW_COUNT; IF affected <> 1 THEN RAISE EXCEPTION 'Row-count conflict'; END IF;")
        lines.append(f"IF NOT EXISTS (SELECT 1 FROM public.{table} t WHERE t.id::text = {literal(c['id'])} AND to_jsonb(t) = {literal(canonical(after))}::jsonb) THEN RAISE EXCEPTION 'After-image mismatch: {table} {c['id']}'; END IF;")
    lines += ['END;', delimiter + ';', 'COMMIT;', '']
    return '\n'.join(lines)


def run(candidate_path, historical_summary_path, manual_path, cloud_path, atlas_path, output):
    output = Path(output)
    if output.exists(): raise ValueError('Output exists; preserve previous evidence')
    before = load(candidate_path)
    audit = load(historical_summary_path)
    manual = load(manual_path)
    if digest(before) != audit['after_dataset_sha256']: raise ValueError('Audit candidate hash mismatch')
    if len(manual) != audit['manual_change_candidates']: raise ValueError('Manual queue count mismatch')
    if sha(manual_path) != audit['artifacts']['manual_change_candidates.json']: raise ValueError('Manual queue hash mismatch')
    if sha(atlas_path) != ATLAS_SHA: raise ValueError('Dictionary snapshot hash mismatch')
    atlas_rows = load(atlas_path)
    atlas = {e['id']: e for e in atlas_rows}
    if len(atlas) != len(atlas_rows): raise ValueError('Duplicate dictionary IDs')
    cloud = load(cloud_path)['rows'][0]['snapshot']
    current = extract(cloud)
    a, b = {r['id']: r for r in before}, {r['id']: r for r in current}
    comparison = {'cloud_read_performed': True, 'cloud_snapshot_sha256': sha(cloud_path),
                  'historical_candidate_sha256': sha(candidate_path), 'cloud_counts': {k:len(v) for k,v in cloud.items()},
                  'added_vocabulary_ids': sorted(b.keys()-a.keys()), 'removed_vocabulary_ids': sorted(a.keys()-b.keys()),
                  'changed_records': [{'id': key, 'historical_sha256': digest(a[key]), 'cloud_sha256': digest(b[key])}
                                      for key in sorted(a.keys() & b.keys()) if a[key] != b[key]],
                  'note': 'Other skill courses/lessons may have been added; only bound vocabulary is compared.'}
    # Fail closed on Cloud drift instead of applying historical content over it.
    if comparison['added_vocabulary_ids'] or comparison['removed_vocabulary_ids'] or comparison['changed_records']:
        output.mkdir(parents=True)
        write(output/'cloud_comparison.json', comparison)
        raise ValueError('Cloud differs from audit candidate; reconcile before cleaning')
    counts = Counter(priority(r) for r in current)
    if dict(counts) != {'P0':860, 'P1':5536, 'P2':9564}: raise ValueError('Priority cohort identity/count mismatch')
    after, changes, decisions, conflicts = enrich(current, atlas)
    allowed_payload_changes = {'description','part_of_speech','transcription','example','viword',
                               'source_example_index','example_vi','cleaning_provenance'}
    for old, new in zip(current,after):
        if {k:v for k,v in old.items() if k not in ('projection','payload')} != {k:v for k,v in new.items() if k not in ('projection','payload')}:
            raise ValueError('Protected identity/approval metadata changed')
        if any(old['payload'].get(k) != new['payload'].get(k) for k in old['payload'].keys() | new['payload'].keys() if k not in allowed_payload_changes):
            raise ValueError('Out-of-scope source/sense/topic/review metadata changed')
    if replay(current, changes) != after or replay(after, changes, True) != current:
        raise ValueError('Forward/inverse replay failed')
    if enrich(after, atlas)[1]: raise ValueError('Enrichment not idempotent')
    expected = build_snapshot(cloud, current, after)
    rows = table_changes(cloud, expected)
    patch_hash = digest(rows)
    before_stats, before_issue_rows, before_duplicate_groups = inspect(current)
    after_stats, issue_rows, _ = inspect(after)
    mapping = canonical_mapping(after, atlas)
    eligible = eligibility(after, atlas, issue_rows)
    baseline_eligible=eligibility(current,atlas,before_issue_rows)
    source_findings=source_checks(after,atlas)
    mapping_by_id={r['id']:r for r in mapping['records']}
    lesson_packages=[]
    lesson_rows={r['id']:r for r in cloud['lessons']}
    for lesson_id in sorted({r['lesson_id'] for r in eligible if r['technical_candidate_for_owner_review']}):
        members=[r for r in eligible if r['lesson_id']==lesson_id]
        selected=[r for r in members if r['technical_candidate_for_owner_review']]
        lesson_packages.append({'existing_lesson_id':lesson_id,'title':lesson_rows[lesson_id]['title'],
                                'selected_vocabulary_ids':[r['id'] for r in selected],
                                'withheld_vocabulary_ids':[r['id'] for r in members if not r['technical_candidate_for_owner_review']],
                                'proposed_sense_groups':sorted({mapping_by_id[r['id']]['group_id'] for r in selected}),
                                'estimated_minutes':None,'prerequisites':None,
                                'independent_unit':False,'expert_approved':False,'production_eligible':False,
                                'status':'owner_review_package_not_a_runtime_recommendation_unit'})
    policy={'format':'vocabulary-content-eligibility.proposed.v1','enacted_in_app_or_engine':False,
            'engine_reference':'offline_recommendation/engine.py::Candidate and eligibility',
            'word_required':['UUID','explicit_lesson_payload_binding','term','meaning_vi','definition_en','single_known_pos','ipa','example_en'],
            'word_optional':['audio','example_vi','collocations','synonyms','antonyms','word_family','secondary_ipa_variant'],
            'technical_hard_filters':['missing_required_fields','projection_payload_conflict','unknown_pos',
                                      'unresolved_source_pos_sense_or_cefr_flags','example_headword_triage','ambiguous_pos_specific_ipa'],
            'missing_handling':'Keep missing values; never fabricate, score as zero, substitute EN for VI or infer POS from the word alone. Unknown time/level/prerequisites fail the Recommendation gate.',
            'approval_policy':'Source-backed cleaning is not expert approval. Owner must approve exact field patches separately from item-level linguistic/rights/release decisions.',
            'recommendation_hard_filters':['review_status_approved','app_ready','expert_approved','rights_verified','access_allowed',
                                           'usable','independent_unit','known_positive_minutes','known_prerequisites','known_matching_level'],
            'canonical_policy':'Sidecar only; Candidate.duplicate_group remains unset until curator confirms equivalence.',
            'not_granted':['expert_approved','app_ready','rights_verified','access_allowed','pending_activation'],
            'handoff_limit':'Offline contract alignment only; no claim that a live Recommendation peer accepted this policy.'}
    output.mkdir(parents=True)
    artifacts = {'before.catalog-only.json': current, 'cleaned.candidate.json': after,
                 'proposed_changes.json': changes,
                 'rollback.changes.json': [dict(c, before=c['after'], after=c['before'], before_exists=c['after_exists'], after_exists=c['before_exists']) for c in reversed(changes)],
                 'cloud_comparison.json': comparison, 'update_manifest.json': {'format':VERSION, 'patch_sha256':patch_hash,
                    'approval_status':'OWNER_APPROVAL_REQUIRED_NOT_APPLIED', 'tables':rows},
                 'canonical_mapping.json': mapping, 'sense_alignment_decisions.json': decisions,
                 'enrichment_conflicts.json': conflicts, 'eligibility.word_candidates.json': eligible,
                 'priority_membership.json': [{'id':r['id'],'lesson_id':r['lesson_id'],'original_id':r['original_id'],
                    'namespace':r['namespace'],'priority':priority(r)} for r in current],
                 'review_queue.json': eligible,
                 'mvp.technical_candidates.json': [r for r in eligible if r['technical_candidate_for_owner_review']],
                 'p0.complete_560_checks.json': [dict(r,source_check=next(x for x in source_findings if x['id']==r['id'])) for r in eligible if r['namespace'].endswith(('.cefr','.ielts_open'))],
                 'source_field_checks.json':source_findings,
                 'content_eligibility.proposed.json':policy,
                 'mvp.lesson_review_packages.json':lesson_packages,
                 'original_duplicate_resolution.json':{name:[dict(group,canonical_ids=sorted({mapping_by_id[key]['canonical_id'] for key in group['ids']}),
                    action='sidecar_only_keep_all_UUIDs_and_memberships') for group in data['items']] for name,data in before_duplicate_groups.items()},
                 'legacy_300_review.json':legacy_review_suggestions(after,atlas,eligible,{c['id'] for c in changes})}
    for name, value in artifacts.items(): write(output/name, value)
    by_id={r['id']:r for r in after}
    with (output/'mvp.owner_review.csv').open('w',encoding='utf-8-sig',newline='') as stream:
        columns=['id','lesson_id','original_id','priority','namespace','canonical_id','term',*MIRRORS.keys(),
                 'source_flags_retained','expert_approval','production_eligible']
        writer=csv.DictWriter(stream,fieldnames=columns)
        writer.writeheader()
        for r in eligible:
            if r['technical_candidate_for_owner_review']:
                writer.writerow({**{k:r[k] for k in columns if k in r},**fields(by_id[r['id']]),
                                 'canonical_id':mapping_by_id[r['id']]['canonical_id'],
                                 'source_flags_retained':';'.join(r['source_flags_retained'])})
    (output/'forward.sql').write_text(sql(rows, patch_hash), encoding='utf-8')
    (output/'rollback.sql').write_text(sql(rows, patch_hash, True), encoding='utf-8')
    cohort = {}
    for p in ('P0','P1','P2'):
        members = [r for r in eligible if r['priority'] == p]
        cohort[p] = {'records':len(members), 'all_six_fields_present':sum(r['all_six_fields_present'] for r in members),
                     'before_all_six_fields_present':sum(r['all_six_fields_present'] for r in baseline_eligible if r['priority']==p),
                     'before_technical_candidates':sum(r['technical_candidate_for_owner_review'] for r in baseline_eligible if r['priority']==p),
                     'technical_candidates_for_owner_review':sum(r['technical_candidate_for_owner_review'] for r in members),
                     'changed_records':len({c['id'] for c in changes if c['id'] in {r['id'] for r in members}})}
    summary = {'version':VERSION, 'generated_at':datetime.now(timezone.utc).isoformat(),
               'before':before_stats, 'after':after_stats, 'cohorts':cohort,
               'changed_records':len({c['id'] for c in changes}), 'field_patches_including_provenance':len(changes),
               'content_field_patches':sum(c['reason'] not in ('retain_field_provenance','align_example_source_mapping') for c in changes),
               'logical_improvements':dict(Counter(c['field'] for c in changes if c['target']=='payload' and c['reason']!='retain_field_provenance')),
               'before_dataset_sha256':digest(current), 'after_dataset_sha256':digest(after), 'patch_sha256':patch_hash,
               'canonical_groups':mapping['canonical_groups'], 'multi_record_canonical_groups':mapping['multi_record_canonical_groups'],
               'mapped_repeat_records':mapping['mapped_repeat_records'],
               'technical_word_candidates_for_owner_review':sum(r['technical_candidate_for_owner_review'] for r in eligible),
               'technical_distinct_sense_candidates_for_owner_review':len({mapping_by_id[r['id']]['canonical_id'] for r in eligible if r['technical_candidate_for_owner_review']}),
               'production_eligible_words':0, 'production_eligible_recommendation_units':0,
               'linguistic_validation':'bounded_source_backed_alignment_not_expert_approval',
               'expert_approved_records':0, 'cloud_read_performed':True, 'cloud_write_performed':False,
               'dry_run_forward_replay':'PASS', 'dry_run_exact_rollback':'PASS', 'idempotency':'PASS',
               'snapshot_roundtrip_synchronization':'PASS', 'identity_topic_membership_preserved':True,
               'deleted_records':0, 'merged_records':0, 'cefr_relabels':0,
               'sql_execution':'NOT_RUN_BY_PYTHON_RUNNER',
               'input_hashes':{str(p):sha(p) for p in (candidate_path,historical_summary_path,manual_path,cloud_path,atlas_path)},
               'code_sha256':sha(__file__), 'artifacts':{p.name:sha(p) for p in sorted(output.iterdir())}}
    write(output/'summary.json', summary)
    return summary


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--audit-run', default='scratch/vocabulary-quality/run-20261215-v2')
    parser.add_argument('--cloud-snapshot', required=True)
    parser.add_argument('--atlas', default='tool/content_sources/word_atlas.json')
    parser.add_argument('--output', required=True)
    args = parser.parse_args()
    folder = Path(args.audit_run)
    summary = run(folder/'cleaned.candidate.json', folder/'summary.json', folder/'manual_change_candidates.json',
                  args.cloud_snapshot, args.atlas, args.output)
    print(json.dumps({k:summary[k] for k in ('changed_records','logical_improvements','cohorts','mapped_repeat_records','technical_word_candidates_for_owner_review','patch_sha256')},ensure_ascii=False,indent=2))
