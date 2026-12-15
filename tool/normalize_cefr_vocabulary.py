"""Offline, lossless CEFR-J vocabulary normalization; never approves or imports.

No network/dependencies. Originals are immutable. Output is a candidate transport,
not a ready/public catalog release. Enriched records are a subset, not extra rows.
"""
from __future__ import annotations

import argparse
from collections import Counter
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import re
import zipfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
LEVELS = ('A1', 'A2', 'B1', 'B2')
COUNTS = {'A1': 1166, 'A2': 1411, 'B1': 2445, 'B2': 2779}
ENRICHED_COUNTS = {'A1': 1012, 'A2': 1204, 'B1': 1843, 'B2': 1477}
# These are the upstream builder's permissive join rules, not linguistic approval.
POS = {
    'noun': {'n.'}, 'verb': {'v.'}, 'adjective': {'adj.'},
    'adverb': {'adv.'}, 'preposition': {'prep.'}, 'conjunction': {'conj.'},
    'pronoun': {'pron.'}, 'determiner': {'det.', 'art.'},
    'interjection': {'int.', 'interj.', 'excl.'}, 'number': {'num.', 'n.'},
    'modal auxiliary': {'modal v.', 'v.', 'aux.'}, 'be-verb': {'v.'},
    'do-verb': {'v.'}, 'have-verb': {'v.'}, 'infinitive-to': {'prep.', 'part.'},
}
CONTENT_FIELDS = ('description', 'transcription', 'ipa_uk', 'ipa_us', 'example',
                  'example_everyday', 'example_ielts', 'viword', 'videscription',
                  'example_vi', 'translation_origin', 'definition_source_id')
LIST_FIELDS = ('collocations', 'word_family', 'synonyms', 'antonyms')
NS = {'m': 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
ADMISSION = 'OWNER_AUTHORIZED_PENDING_REVIEW_DATA_IMPORT'
RIGHTS_STATUS = 'CEFRJ_USE_WITH_ACKNOWLEDGEMENT_ROOT_VERIFIED'
RIGHTS_VERIFICATION = {
    'verified_by': 'Root (owner-provided live verification, 2026-12-15)',
    'url': 'https://cefr-j.org/download_eng.html',
    'retrieved_date': '2026-12-15',
    'copyright': 'Tokyo University of Foreign Studies (TUFS)',
    'use_notice': 'Research and commercial use with proper acknowledgement.',
    'citation': 'The CEFR-J Wordlist Version 1.6. Compiled by Yukio Tono, '
                'Tokyo University of Foreign Studies. Retrieved from '
                'https://cefr-j.org/download_eng.html on 2026-12-15.',
    'expert_content_approval': False,
}
ACCESS_NOTICE = {
    'evidence': 'Root-provided Cloud RLS observation, 2026-12-15; not re-probed by CEFR QA',
    'courses_lessons_select': 'true',
    'vocabulary_select': "source = 'system'",
    'pending_review_is_private': False,
    'notice': 'Separate namespace and pending_review are catalog metadata, not access controls. '
              'Imported rows may be readable via Data API before app hookup.',
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, 'Duplicate JSON property: ' + key)
        result[key] = value
    return result


def load(path):
    return json.loads(path.read_text(encoding='utf-8-sig'), object_pairs_hook=unique_object)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def canonical_hash(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, ensure_ascii=False,
                                    separators=(',', ':')).encode('utf-8')).hexdigest()


def original_id(row):
    key = f"cefrj-1.6:{row['level']}:{row['cefrj_headword']}:{row['cefrj_pos']}"
    return 4_000_000_000 + int(hashlib.sha256(key.encode()).hexdigest()[:10], 16)


def workbook_evidence(path):
    """Read original row identities and search local workbook for notice candidates.

    A keyword hit is only a location to inspect, never a license conclusion.
    """
    with zipfile.ZipFile(path) as archive:
        wb = ET.fromstring(archive.read('xl/workbook.xml'))
        rels = ET.fromstring(archive.read('xl/_rels/workbook.xml.rels'))
        links = {r.attrib['Id']: r.attrib['Target'] for r in rels}
        strings = []
        if 'xl/sharedStrings.xml' in archive.namelist():
            strings = [''.join(t.text or '' for t in si.findall('.//m:t', NS))
                       for si in ET.fromstring(archive.read('xl/sharedStrings.xml'))]
        sheets = []
        identities = []
        notices = []
        notice_context = []
        pattern = re.compile(r'copyright|licen[sc]e|permission|redistribut|著作|利用|転載', re.I)
        for sheet in wb.findall('.//m:sheet', NS):
            name = sheet.attrib['name']
            sheets.append(name)
            rid = sheet.attrib['{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id']
            target = links[rid]
            member = target.lstrip('/') if target.startswith('/') else 'xl/' + target
            rows = ET.fromstring(archive.read(member)).findall('.//m:sheetData/m:row', NS)
            for index, row in enumerate(rows):
                values = {}
                for cell in row.findall('m:c', NS):
                    node = cell.find('m:v', NS)
                    value = (node.text or '') if node is not None else ''.join(
                        t.text or '' for t in cell.findall('.//m:t', NS))
                    if cell.attrib.get('t') == 's':
                        value = strings[int(value)]
                    column = re.sub(r'\d', '', cell.attrib['r'])
                    values[column] = value.strip()
                    if name == 'README' and index < 71 and pattern.search(value):
                        notices.append({'sheet': name, 'cell': cell.attrib['r'], 'text': value})
                    if name == 'README' and cell.attrib['r'] in (
                            'A47', 'A48', 'A49', 'A50', 'A51', 'A52', 'A53',
                            'A54', 'A55', 'A56', 'A57', 'A69', 'A70', 'A71') and value:
                        notice_context.append({'sheet': name, 'cell': cell.attrib['r'], 'text': value})
                if name == 'ALL' and index > 0 and values.get('A'):
                    identities.append((values['A'], values.get('B', ''), values.get('C', '')))
        require(identities, 'Workbook ALL rows missing')
    return identities, {'sheets': sheets, 'notice_search_scope': 'README rows 1-71',
                        'notice_keyword_hits': notices, 'notice_context_cells': notice_context,
                        'interpretation': 'LOCAL_EVIDENCE_ONLY_NOT_PERMISSION'}


def normalize_word(row, atlas):
    """Add traceability/QA only; do not repair, remove, translate or merge fields."""
    word = deepcopy(row)
    flags = ['cefrj_attribution_required', 'human_review_pending']
    enriched = row['join_status'] == 'enriched_word_atlas'
    require(row['review_status'] == 'pending', 'Unexpected review state')
    require(type(row['id']) is int and 0 < row['id'] <= 2**53 - 1, 'Unsafe numeric ID')
    require(row['id'] == original_id(row), 'Original deterministic ID mismatch')
    require(row['level'] in LEVELS and row['cefrj_pos'] in POS, 'Unknown CEFR/POS')
    require(isinstance(row['title'], str) and row['title'], 'Empty headword')
    for field in CONTENT_FIELDS:
        require(isinstance(row[field], str), 'Invalid string field: ' + field)
    for field in LIST_FIELDS:
        require(isinstance(row[field], list) and all(isinstance(x, str) for x in row[field]),
                'Invalid list field: ' + field)
    source = atlas.get(row['word_atlas_entry_id'])
    if enriched:
        require(source is not None, 'Unknown enrichment source')
        index = row['word_atlas_sense_index']
        require(type(index) is int and 0 <= index < len(source['senses']), 'Invalid sense pointer')
        sense = source['senses'][index]
        variants = [s.strip().casefold() for s in row['cefrj_headword'].split('/')]
        require(source['w'].strip().casefold() in variants, 'Wrong headword enrichment')
        require(row['description'] == sense['en'].strip(), 'Definition source drift')
        require(row['part_of_speech'] == sense['pos'].strip(), 'POS source drift')
        require(row['definition_source_id'] == 'word_atlas_cc_by_4', 'Missing definition provenance')
        require(row['ipa_uk'] == source.get('uk', '').strip() and
                row['ipa_us'] == source.get('us', '').strip(), 'IPA source drift')
        if sense['pos'].strip() not in POS[row['cefrj_pos']]:
            flags.append('definition_pos_mismatch')
        if row['cefrj_pos'] in ('number', 'modal auxiliary', 'be-verb', 'do-verb',
                               'have-verb', 'infinitive-to'):
            flags.append('broad_pos_mapping_requires_review')
        # Word Atlas examples/collocations are ENTRY-level; a matching definition
        # POS does not associate those examples with the selected sense.
        if len(source['senses']) > 1:
            flags.append('entry_level_examples_sense_unverified')
        if index != 0:
            flags.append('nonprimary_sense_example_review')
        flags.append('word_atlas_ai_generated_not_individually_proofread')
        for field in ('example', 'example_everyday', 'example_ielts'):
            if row[field] and not re.search(r'\b' + re.escape(row['title']) + r'\b', row[field], re.I):
                flags.append(field + '_headword_not_found_exact')
        if row['title'].casefold() == 'about' and row['cefrj_pos'] == 'adverb':
            # Narrow audited example: both raw sentences use prepositional about.
            if row['example_everyday'] == 'We talked about our holiday plans over dinner.':
                flags.append('known_about_adverb_examples_use_preposition')
        if row['example_everyday'] == row['example_ielts'] and row['example_everyday']:
            flags.append('everyday_ielts_example_reused')
        if row['word_atlas_cefr_estimate'] != row['level']:
            flags.append('atlas_estimate_differs_from_cefrj_label')
    else:
        require(row['join_status'] in ('word_only_pos_diff', 'cefrj_only'), 'Unknown join status')
        require(all(not row[f] for f in CONTENT_FIELDS + LIST_FIELDS),
                'Metadata-only row unexpectedly contains enrichment')
        require(row['word_atlas_sense_index'] is None, 'Metadata-only sense attached')
        flags.append('metadata_only_no_definition_or_examples')
        if row['join_status'] == 'word_only_pos_diff':
            require(source is not None, 'Missing wrong-POS candidate')
            require(not any(s.get('pos', '').strip() in POS[row['cefrj_pos']] and
                            s.get('en', '').strip() for s in source['senses']),
                    'Wrong-POS status now has a matching definition; review source')
            flags.append('wrong_pos_candidate_not_attached')
    for field in ('description', 'ipa_uk', 'ipa_us', 'viword', 'videscription',
                  'example', 'example_vi'):
        if not row[field]:
            flags.append('missing_' + field)
    if any(row[f] for f in ('viword', 'videscription', 'example_vi')):
        flags.append('existing_vi_translation_requires_human_review')
    word.update({
        'enrichment_status': 'enriched' if enriched else 'metadata_only',
        'quality_flags': [{'code': flag, 'field': 'record',
                           'status': 'needs_human_review'} for flag in sorted(set(flags))],
        'source_id': 'cefrj_wordlist_1_6',
        'source_entry_id': str(row['id']),
        'source_record_sha256': canonical_hash(row),
        'admission': ADMISSION,
        'rights_status': RIGHTS_STATUS,
    })
    return word


def build(root=ROOT):
    source_dir = root / 'scratch/vocab_cefr'
    paths = [source_dir / name for name in ('README.md', 'manifest.json', 'build_vocab_cefr.py',
             'all_cefr_a1_b2.json', 'all_cefr_a1_b2_enriched.json',
             'raw/CEFRJ_wordlist_ver1.6.zip', 'raw/CEFR-J_Wordlist_Ver1.6.xlsx')]
    paths += [root / 'tool/content_sources' / name for name in
              ('word_atlas.json', 'README.md', 'WORD_ATLAS_LICENSE.md')]
    paths += [source_dir / 'levels' / f'{level}.json' for level in LEVELS]
    paths += [source_dir / 'levels_enriched' / f'{level}_enriched.json' for level in LEVELS]
    hashes = {p.relative_to(root).as_posix(): sha(p) for p in paths}
    manifest = load(source_dir / 'manifest.json')
    for file, expected in (
        ('raw/CEFRJ_wordlist_ver1.6.zip', manifest['sources']['cefr_labels']['zip_sha256']),
        ('raw/CEFR-J_Wordlist_Ver1.6.xlsx', manifest['sources']['cefr_labels']['xlsx_sha256'])):
        require(sha(source_dir / file) == expected, 'Manifest checksum mismatch: ' + file)
    require(sha(root / 'tool/content_sources/word_atlas.json') ==
            manifest['sources']['definitions_and_examples']['snapshot_sha256'], 'Atlas checksum mismatch')
    rows = load(source_dir / 'all_cefr_a1_b2.json')
    subset = load(source_dir / 'all_cefr_a1_b2_enriched.json')
    require(len(rows) == 7801 and len(subset) == 5536, 'Unexpected source inventory')
    require(len({r['id'] for r in rows}) == len(rows), 'Duplicate IDs; refusing merge/drop')
    expected_subset = [r for r in rows if r['join_status'] == 'enriched_word_atlas']
    require(subset == expected_subset, 'Enriched subset differs from full source')
    identities, workbook = workbook_evidence(source_dir / 'raw/CEFR-J_Wordlist_Ver1.6.xlsx')
    require(Counter(identities) == Counter((r['cefrj_headword'], r['cefrj_pos'], r['level'])
                                         for r in rows), 'Workbook identities differ')
    source_entries = load(root / 'tool/content_sources/word_atlas.json')
    atlas = {r['id']: r for r in source_entries}
    require(len(atlas) == len(source_entries), 'Duplicate Atlas source IDs')
    lessons = []
    for level in LEVELS:
        originals = [r for r in rows if r['level'] == level]
        enriched = [r for r in originals if r['join_status'] == 'enriched_word_atlas']
        require(len(originals) == COUNTS[level] and len(enriched) == ENRICHED_COUNTS[level],
                'Level inventory mismatch: ' + level)
        require(load(source_dir / 'levels' / f'{level}.json')['words'] == originals,
                'Per-level full file mismatch')
        require(load(source_dir / 'levels_enriched' / f'{level}_enriched.json')['words'] == enriched,
                'Per-level enriched file mismatch')
        words = [normalize_word(r, atlas) for r in originals]
        payload = {'id': 'CEFR_' + level, 'title': 'CEFR-J ' + level,
                   'level': level, 'review_status': 'pending', 'admission': ADMISSION,
                   'sources': deepcopy(manifest['sources']),
                   'rights_status': RIGHTS_STATUS,
                   'rights_verification': deepcopy(RIGHTS_VERIFICATION),
                   'access_notice': deepcopy(ACCESS_NOTICE),
                   'words': words, 'word_count': len(words),
                   'enriched_count': len(enriched), 'metadata_only_count': len(words) - len(enriched)}
        lessons.append({'format': 'studydeck.catalog.lesson.v1', 'kind': 'vocabulary_topic',
                        'external_id': payload['id'], 'review_status': 'pending', 'payload': payload})
    output = {
        'format': 'studydeck.expanded-vocabulary.v1', 'namespace': 'cefr',
        'state': 'LOCAL_NORMALIZED_PENDING_REVIEW', 'review_status': 'pending',
        'admission': ADMISSION, 'cloud_writes': 0,
        'sources': deepcopy(manifest['sources']), 'input_sha256': hashes,
        'rights_evidence': workbook,
        'rights_verification': deepcopy(RIGHTS_VERIFICATION),
        'access_notice': deepcopy(ACCESS_NOTICE),
        'rights_decision': 'OWNER_AUTHORIZED_IMPORT_WITH_ACKNOWLEDGEMENT_NOT_EXPERT_APPROVED',
        'lessons': lessons,
    }
    validate(output, rows)
    require(all(sha(root / name) == digest for name, digest in hashes.items()),
            'An input changed during normalization')
    return output


def validate(output, originals):
    require(output['format'] == 'studydeck.expanded-vocabulary.v1', 'Invalid dataset format')
    require(output['admission'] == ADMISSION and output['review_status'] == 'pending',
            'Invalid owner-authorized pending import state')
    require(output['access_notice']['pending_review_is_private'] is False,
            'Pending metadata must not claim enforced privacy')
    lessons = output['lessons']
    require([l['payload']['level'] for l in lessons] == list(LEVELS), 'Invalid level order')
    require(len({l['external_id'] for l in lessons}) == 4, 'Duplicate lesson IDs')
    words = []
    for lesson in lessons:
        payload = lesson['payload']
        require(lesson['format'] == 'studydeck.catalog.lesson.v1' and
                lesson['kind'] == 'vocabulary_topic' and lesson['external_id'] == payload['id'],
                'Importer lesson envelope mismatch')
        require(lesson['review_status'] == payload['review_status'] == 'pending', 'Approved lesson')
        require(payload['word_count'] == len(payload['words']) == COUNTS[payload['level']],
                'Payload count mismatch')
        require(all(w['level'] == payload['level'] for w in payload['words']), 'Mixed levels')
        words.extend(payload['words'])
    require(len(words) == len(originals) == 7801, 'Lost/added records')
    require([w['id'] for w in words] == [r['id'] for r in originals], 'Order/IDs changed')
    for word, original in zip(words, originals):
        require(all(k in word and word[k] == v for k, v in original.items()),
                'Original field changed: ' + str(original['id']))
        require(word['review_status'] == 'pending' and word['admission'] == ADMISSION,
                'Unsafe review/admission')
        require(word['source_record_sha256'] == canonical_hash(original), 'Record hash mismatch')
        require('audio' not in word and 'audio_url' not in word, 'Invented audio')
    require(sum(w['enrichment_status'] == 'enriched' for w in words) == 5536, 'Subset drift')
    return {'words': len(words), 'enriched': 5536, 'metadata_only': 2265,
            'levels': dict(Counter(w['level'] for w in words)),
            'quality_flags': dict(sorted(Counter(f['code'] for w in words
                                                for f in w['quality_flags']).items()))}


def render_handoff(output, summary, digest):
    flags = '\n'.join(f'| `{key}` | {value} |' for key, value in summary['quality_flags'].items())
    inputs = '\n'.join(f'- `{name}`: `{value}`' for name, value in output['input_sha256'].items())
    notices = json.dumps(output['rights_evidence'], ensure_ascii=False, indent=2)
    return f'''# CEFR normalization handoff

Status: **IMPLEMENTED / LOCAL_VERIFIED structural and provenance checks; OWNER_AUTHORIZED_PENDING_REVIEW_DATA_IMPORT**. Root supplied live CEFR-J rights verification and authorized pending-review import into a separate namespace. Content is **not expert approved**. No Cloud write, LLM, schema/app/shared-document edit, commit or push by this agent. No app hookup.

## Reproduce

```powershell
python -X utf8 -B tool/normalize_cefr_vocabulary.py
python -X utf8 -B tool/normalize_cefr_vocabulary.py --check
python -X utf8 -B -m unittest discover -s tool -p test_normalize_cefr_vocabulary.py -v
```

Normalizer runs offline with the standard library, does not run the source builder, and verifies input hashes before/after. Deterministic JSON (no changing timestamp), SHA256: `{digest}`.

## Inventory and preservation

7,801 original IDs/rows, ordered A1=1,166 / A2=1,411 / B1=2,445 / B2=2,779. Enriched subset **5,536**, metadata-only **2,265** (101 wrong-POS candidates + 2,164 CEFR-J-only). No drop, merge, reassign ID/level/POS, correction, translation or audio generation. All original fields are retained byte-value-equivalent after JSON decoding. Each original record has a canonical source hash. Missing strings/lists stay empty; existing 334 VI-prefilled entries remain pending and retain translation_origin.

Enriched means an exact-headword, builder-compatible POS definition was attached; it does **not** mean all fields are complete or examples linguistically correct. 5,536 is not appended again. Entry-level synonyms/collocations/examples are preserved, with flags when sense alignment is not established. `about` A1 adverb ID 961605969894 retains “approximately” but examples use prepositional about; flagged `known_about_adverb_examples_use_preposition`, not silently replaced. A1 preposition ID 832150758452 remains a distinct record. Broad builder mappings (number→noun, auxiliary→verb, infinitive-to→preposition) require review rather than automatic correctness claims.

## Transport / independent importer boundary

`cefr-normalized.json`: object `format=studydeck.expanded-vocabulary.v1`, namespace `cefr`, `lessons` array of four envelopes `format=studydeck.catalog.lesson.v1`, `kind=vocabulary_topic`, `external_id == payload.id`. Payload IDs CEFR_A1/A2/B1/B2, words array, real levels A1–B2; review_status pending at all levels. This matches the envelope checks in `lib/services/cloud_learning_catalog.dart::CloudLearningCatalog.load`; numeric IDs fit JS safe integers and PostgreSQL bigint, exceed int32. No SQL emitted by normalizer. Admission is OWNER_AUTHORIZED_PENDING_REVIEW_DATA_IMPORT, never expert approval. Preserve metadata, source IDs and IPA UK/US even though `EduWord.fromJson` currently consumes only transcription and a subset of fields. Grouped payload is not a standalone DB row; p12 must unwrap lessons, assign stable order externally, and preserve payload as JSON. No release marker state=ready is emitted.

**Exposure correction:** Root reports courses/lessons SELECT true and vocabulary SELECT source=system on Cloud. Therefore pending_review and a separate namespace do NOT enforce private quarantine. Imported rows may be readable via Data API even while the app does not load expanded_cefr. Earlier LOCAL_QUARANTINE labels were local admission intent, not an enforced Cloud guarantee; they are superseded. This agent does not change RLS/grants or claim privacy.

At generation time p12 importer acknowledgement/execution is not implied. See `CEFR_COORDINATION.md`; separate independent review results go in `CEFR_IMPORTER_REVIEW.md` when importer is available. This normalizer has no import/network action.

## Rights: Root live verification plus preserved local evidence

Root reports live verification of [CEFR-J download page](https://cefr-j.org/download_eng.html) on 2026-12-15: Wordlist copyright TUFS; research/commercial use allowed with proper acknowledgement. This handoff records Root's supplied evidence, not a new live probe by this agent. Required citation: **{RIGHTS_VERIFICATION['citation']}**

CEFR-J ZIP contains workbook only. Its README A69–A71 contains consistent local use/attribution wording; exact original context is retained below, alongside Japanese A47–A57. Original sources/manifests/word fields remain unchanged. Rights verification/acknowledgement and owner import authorization are additive metadata, separate from expert language review. Word Atlas CC BY 4.0 attribution and AI-generation notice remain attached to its own source. Existing VI translations keep their separate provenance and pending review. Root owns any Cloud import; this agent performs only local preparation/QA.

Workbook keyword search (not a complete legal audit, no license inferred from zero matches):

```json
{notices}
```

## QA flags (overlapping, not rejection counts)

| Flag | Rows |
|---|---:|
{flags}

These rules catch known issues and source/identity mismatches; they are not a grammar parser or exhaustive semantic evaluation. All records, including flagged ones, remain in the candidate. A zero `definition_pos_mismatch` count only means compatibility with the builder map, not professionally verified senses.

## Input SHA256 evidence

{inputs}
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='Validate existing output against regenerated data; no writes')
    args = parser.parse_args()
    output = build()
    destination = ROOT / 'scratch/expanded-vocab'
    path = destination / 'cefr-normalized.json'
    raw = (json.dumps(output, ensure_ascii=False, indent=2) + '\n').encode('utf-8')
    if args.check:
        require(path.read_bytes() == raw, 'Output differs; regenerate/review explicitly')
    else:
        destination.mkdir(parents=True, exist_ok=True)
        path.write_bytes(raw)
    originals = load(ROOT / 'scratch/vocab_cefr/all_cefr_a1_b2.json')
    summary = validate(output, originals)
    if not args.check:
        (destination / 'CEFR_HANDOFF.md').write_text(
            render_handoff(output, summary, hashlib.sha256(raw).hexdigest()), encoding='utf-8')
    print(json.dumps({'mode': 'CHECK' if args.check else 'NORMALIZE', 'result': 'PASS',
                      **summary, 'output_sha256': hashlib.sha256(raw).hexdigest()}, ensure_ascii=True))


if __name__ == '__main__':
    main()
