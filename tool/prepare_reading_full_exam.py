"""Offline, fail-closed preparation for the single owned Cam 15 Test 4 pilot.

Default output is metadata only. The optional passwordless operator artifact
contains answers, must be stored outside any checkout, and only stages disabled
private rows. This script never connects to a database.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re

from prepare_reading_import import prepare


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'assets/data/reading_tests.json'
TEST_ID = 'cam-15-4'
EXPLICIT_PREFIX_POLICY = 'explicit_prefixed_forms_only'
OPTIONAL_PREFIX_POLICY = 'optional_bare_stem'


def digest(value):
    return hashlib.sha256(value.encode('utf-8')).hexdigest() if value is not None else None


def normalized(value):
    return ' '.join(value.split()).casefold()


def word_variants(key, optional_prefix=False):
    """Only expand the precisely reviewed forms; do not split ambiguously."""
    match = re.fullmatch(r'\(([A-Za-z-]+(?:/[A-Za-z-]+)+)\) ([A-Za-z-]+)', key)
    if match:
        prefixes, word = match.groups()
        variants = [p + ' ' + word for p in prefixes.split('/')]
        if optional_prefix:
            variants.append(word)
    elif re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9'’ -]{0,119}", key):
        variants = [key]
    else:
        raise ValueError('An answer uses an unreviewed alternate syntax')
    if len(set(map(normalized, variants))) != len(variants):
        raise ValueError('Duplicate alternate form')
    return variants


def coded_options(raw, *, summary=False):
    if not isinstance(raw, list) or not 2 <= len(raw) <= 26:
        raise ValueError('Missing public option labels')
    result = []
    for i, value in enumerate(raw):
        if not isinstance(value, str):
            raise ValueError('Unexpected public option format')
        pattern = r'([A-Z])=\s*(.+)' if summary else r'([A-Z])[.)]\s+(.+)'
        m = re.fullmatch(pattern, value.strip())
        if not m or m[1] != chr(ord('A') + i):
            raise ValueError('Public option codes are not contiguous')
        label = m[2].strip()
        if not label or len(label) > 512 or any(mark in label for mark in '<>'):
            raise ValueError('Invalid public option label')
        result.append({'value': m[1], 'label': label})
    return result


def prepare_private(source_bytes, optional_prefix=False):
    document = json.loads(source_bytes)
    eligible = [exam for exam in document if exam['testId'] == TEST_ID]
    if len(eligible) != 1:
        raise ValueError('Expected the single exact Reading exam')
    exam = eligible[0]
    public_rows = prepare(eligible)
    parts = public_rows['reading_passages']
    questions = public_rows['reading_questions']
    if len(parts) != 3 or len(questions) != 40 or exam['totalQuestions'] != 40:
        raise ValueError('The Reading exam is incomplete')
    groups = {}
    source_questions = [q for part in exam['passages'] for q in part['questions']]
    for q in source_questions:
        if q.get('displayType') in ('multiple-choice-2', 'multi-choice-2'):
            raise ValueError('Paired multiple answers need a separate scorer')
        if q.get('phraseOptions'):
            group = q.get('blockId') or q.get('groupId')
            if not group or group in groups:
                raise ValueError('Cannot resolve shared phrase options')
            options = coded_options(q.get('options'), summary=True)
            phrases = q['phraseOptions']
            if phrases != (q.get('_blockConfig') or {}).get('phraseOptions') or [
                    normalized(phrase) for phrase in phrases] != [
                    normalized(option['label']) for option in options]:
                raise ValueError('Public phrase options disagree')
            groups[group] = options

    answers = {}
    alternate_questions = 0
    alternate_form_variants = 0
    for q in source_questions:
        number = int(q.get('number', q['id']))
        qid = f'{TEST_ID}_q{number}'
        answer = q.get('correctAnswer')
        explanation = q.get('explanation')
        if not isinstance(answer, str) or not answer.strip() or not isinstance(explanation, str):
            raise ValueError('An answer or explanation is unavailable')
        answer = answer.strip()
        kind = q['type']
        options = None
        if kind in ('tfng', 'ynng'):
            permitted = ('TRUE', 'FALSE', 'NOT GIVEN') if kind == 'tfng' else ('YES', 'NO', 'NOT GIVEN')
            answer = answer.upper()
            if answer not in permitted:
                raise ValueError('True/false/unknown key does not match its type')
            variants = [answer]
        elif kind == 'multiple-choice':
            options = coded_options(q.get('options'))
            if answer not in {option['value'] for option in options}:
                raise ValueError('Choice key does not match the public options')
            variants = [answer]
        elif kind == 'fill-blank':
            group = q.get('blockId') or q.get('groupId')
            options = groups.get(group)
            if options is not None:
                matches = [option['value'] for option in options
                           if normalized(option['label']) == normalized(answer)]
                if len(matches) != 1:
                    raise ValueError('The summary key cannot be mapped to an option')
                variants = matches
            else:
                variants = word_variants(answer, optional_prefix=optional_prefix)
                if len(variants) > 1:
                    # This exact source has three explicit prefixed forms per
                    # alternate question; the optional stem requires review.
                    if len(variants) != (4 if optional_prefix else 3):
                        raise ValueError('The expected alternate forms changed')
                    alternate_questions += 1
                    alternate_form_variants += len(variants)
        else:
            raise ValueError('Unsupported source question type in this release')
        answers[qid] = {
            'answer': variants[0], 'alternatives': variants[1:],
            'options': options, 'explanation': explanation,
        }

    confirmed = sorted(questions, key=lambda row: row['question_number'])
    if sorted(answers) != sorted(row['id'] for row in confirmed):
        raise ValueError('Missing or ambiguous answer identity')
    if any(not (row['question_text'] or row['question_html']) for row in confirmed):
        raise ValueError('A question needs individually reviewed prompt context')
    if alternate_questions != 2:
        raise ValueError('The expected alternate forms changed')

    hashes = {
        'sections': [[row['id'], row['part_number'], digest(row['title']),
                      digest(row['content_html'])]
                     for row in sorted(parts, key=lambda row: row['part_number'])],
        'questions': [[row['id'], row['passage_id'], row['question_number'],
                       row['question_type'], digest(row['question_text']),
                       digest(row['group_id']), digest(row['group_html']),
                       digest(row['question_html'])]
                      for row in confirmed],
    }
    metadata = {
        'exam_id': TEST_ID, 'passages': len(parts), 'verified_mapping_rows': len(answers),
        'alternate_form_questions': alternate_questions,
        'alternate_form_variants': alternate_form_variants,
        'source_sha256': hashlib.sha256(source_bytes).hexdigest(),
        'optional_prefix_reviewed': optional_prefix,
        'prefix_policy': OPTIONAL_PREFIX_POLICY if optional_prefix else EXPLICIT_PREFIX_POLICY,
        'prefix_policy_confirmed': False,
        'live_database': 'not contacted',
        'activation': 'not performed',
    }
    return hashes, answers, metadata


def private_sql(hashes, answers, source_sha, *, prefix_policy):
    if prefix_policy not in {EXPLICIT_PREFIX_POLICY, OPTIONAL_PREFIX_POLICY}:
        raise ValueError('Unrecognized prefix policy')
    def literal(value):
        return "'" + json.dumps(value, ensure_ascii=False, separators=(',', ':')).replace("'", "''") + "'::jsonb"

    return (
        f"-- Reviewed prefix policy: {prefix_policy}\n"
        "begin;\nset local standard_conforming_strings = on;\n"
        "select studydeck_private.stage_reading_full_exam(\n"
        f"{literal(hashes)},\n{literal(answers)},\n'{source_sha}'\n) as staged_release_sha;\n"
        "commit;\n"
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write-private-sql', type=Path)
    parser.add_argument('--inventory-hashes', action='store_true',
                        help='Print only stable catalog identifiers and content hashes.')
    policy = parser.add_mutually_exclusive_group()
    policy.add_argument('--confirm-explicit-prefix-alternatives', action='store_true',
                        help='Operator confirms only the explicitly recorded prefixed forms; no inferred bare stems.')
    policy.add_argument('--confirm-optional-prefixes', action='store_true',
                        help='Operator confirms that this exact source accepts optional prefixes.')
    args = parser.parse_args()
    hashes, answers, metadata = prepare_private(
        SOURCE.read_bytes(), optional_prefix=args.confirm_optional_prefixes)
    metadata['prefix_policy_confirmed'] = bool(
        args.confirm_explicit_prefix_alternatives or args.confirm_optional_prefixes)
    if args.write_private_sql:
        if not metadata['prefix_policy_confirmed']:
            raise SystemExit('Confirm one reviewed prefix policy before generating the private SQL.')
        destination = args.write_private_sql
        if destination.resolve().is_relative_to(ROOT) or destination.is_symlink():
            raise SystemExit('Private output must be outside the checkout.')
        fd = os.open(destination, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, 'w', encoding='utf-8', newline='\n') as private:
            private.write(private_sql(hashes, answers, metadata['source_sha256'],
                                      prefix_policy=metadata['prefix_policy']))
    print(json.dumps(hashes if args.inventory_hashes else metadata,
                     ensure_ascii=False, sort_keys=True))


if __name__ == '__main__':
    main()
