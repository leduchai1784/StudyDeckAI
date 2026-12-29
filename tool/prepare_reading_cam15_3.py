"""Pending-only Cambridge 15 Test 3 mapping. No database/network/file writes.

The private mapping is returned solely to disposable fixtures; CLI emits counts
and fingerprints, never keys, passages or explanations. Review of answer
semantics and grading rights is still required before any real release.
"""
import hashlib
import json
import re

from prepare_reading_full_exam import (
    SOURCE, coded_options, digest, normalized,
)
from prepare_reading_import import prepare

TEST_ID = 'cam-15-3'
SOURCE_SHA = 'c7a57b4d777e004d71413b7f1c18f40e18b2d5338dc9108ca124e2c969c7d17b'
ROMAN = ('i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii', 'viii', 'ix', 'x')

# Original source stays byte-for-byte pinned. The pending private review
# projection corrects q6's inaccurate quotation and q34's misleading evidence; the
# underlying answer, options and every other source explanation are retained.
Q6_ORIGINAL_EXPLANATION_SHA = '20e590483c5087f53afb15c274cc4f2761d3caee234c712f885b09c9cdbde599'
Q6_AMENDED_EXPLANATION_SHA = '548e96af640e9fe8dc13d1755dbec5807644378d83bf74932d4b39bd9774966e'
Q6_SOURCE_PARAPHRASE = (
    'Diễn giải nguồn: Moore nhận thấy tác phẩm có sức mạnh và tính độc đáo mà ông không thấy ở những tác phẩm điêu khắc bằng đá khác.'
)


Q34_ORIGINAL_EXPLANATION_SHA = '82e45056d68c281eb3b99729065200a0857085c5c7bb7e68eb5f8e7c79b812b4'
Q34_AMENDED_EXPLANATION_SHA = 'fff19165bd29196c6f3437e2dc4ab55374f8edaf193e045fabdab0cdafb8e413'
Q34_SOURCE_PARAPHRASE = (
    'Diễn giải nguồn: Tehrani nhận thấy các tình tiết có tốc độ biến đổi không khác đáng kể so với nhân vật; độ linh hoạt của sự kiện ở giữa truyện cũng không khác đáng kể so với phần đầu và cuối.'
)


def private_explanation(qid, explanation):
    if qid == f'{TEST_ID}_q34':
        if digest(explanation) != Q34_ORIGINAL_EXPLANATION_SHA:
            raise ValueError('Reading q34 explanation source changed')
        amended, count = re.subn(r'["“][^"”]+["”]', Q34_SOURCE_PARAPHRASE, explanation)
        if count != 1 or digest(amended) != Q34_AMENDED_EXPLANATION_SHA:
            raise ValueError('Reading q34 explanation amendment mismatch')
        return amended
    if qid != f'{TEST_ID}_q6':
        return explanation
    if digest(explanation) != Q6_ORIGINAL_EXPLANATION_SHA:
        raise ValueError('Reading q6 explanation source changed')
    amended, count = re.subn(r'["“][^"”]+["”]', Q6_SOURCE_PARAPHRASE, explanation)
    if count != 1 or digest(amended) != Q6_AMENDED_EXPLANATION_SHA:
        raise ValueError('Reading q6 explanation amendment mismatch')
    return amended


def number(question):
    return int(question.get('number', question['id']))


def group_bank(questions, start, end, display, field, roman=False):
    rows = questions[start - 1:end]
    head = rows[0]
    config = head.get('_blockConfig') or {}
    group = head.get('blockId') or head.get('groupId')
    if not group or head.get('displayType') != display or config.get('type') != display:
        raise ValueError('Group source type mismatch')
    if (config.get('qStart'), config.get('qEnd')) != (start, end):
        raise ValueError('Group range mismatch')
    if any((row.get('blockId') or row.get('groupId')) != group for row in rows):
        raise ValueError('Group identity mismatch')
    if [number(row) for row in rows] != list(range(start, end + 1)):
        raise ValueError('Group question identity mismatch')
    if roman:
        raw = head.get('options')
        if not isinstance(raw, list) or len(raw) != len(ROMAN):
            raise ValueError('Missing Roman option bank')
        options = []
        for expected, item in zip(ROMAN, raw):
            match = re.fullmatch(r'([ivx]+)=\s*(.+)', item.strip(), flags=re.I)
            if not match or match[1].lower() != expected:
                raise ValueError('Roman option code mismatch')
            label = match[2].strip()
            if not label or len(label) > 512 or any(mark in label for mark in '<>'):
                raise ValueError('Invalid Roman option label')
            options.append({'value': expected, 'label': label})
    else:
        options = coded_options(head.get('options'), summary=True)
    labels = [normalized(option['label']) for option in options]
    if len(set(labels)) != len(labels) or labels != [
        normalized(value) for value in config.get(field, [])
    ]:
        raise ValueError('Option bank disagrees with group configuration')
    if display == 'summary-completion' and (
        head.get('phraseOptions') != config.get('phraseOptions')
        or config.get('summaryMode') != 'list'
    ):
        raise ValueError('Summary group configuration mismatch')
    return options


def prepare_private(source_bytes):
    if hashlib.sha256(source_bytes).hexdigest() != SOURCE_SHA:
        raise ValueError('Pinned Reading source changed')
    exams = [exam for exam in json.loads(source_bytes) if exam['testId'] == TEST_ID]
    if len(exams) != 1:
        raise ValueError('Expected one exact Reading candidate')
    exam = exams[0]
    rows = prepare(exams)
    parts = rows['reading_passages']
    public_questions = rows['reading_questions']
    questions = [q for part in exam['passages'] for q in part['questions']]
    if len(parts) != 3 or len(questions) != 40 or [number(q) for q in questions] != list(range(1, 41)):
        raise ValueError('Reading inventory mismatch')
    headings = group_bank(questions, 14, 20, 'matching-heading', 'headings', roman=True)
    endings = group_bank(questions, 27, 31, 'sentence-ending', 'sentenceEndings')
    summary = group_bank(questions, 32, 36, 'summary-completion', 'phraseOptions')
    if len(endings) != 6 or len(summary) != 9:
        raise ValueError('Shared bank inventory mismatch')

    answers = {}
    for q, public in zip(questions, public_questions):
        n = number(q)
        qid = f'{TEST_ID}_q{n}'
        if public['id'] != qid or not (public['question_text'] or public['question_html']):
            raise ValueError('Question identity or individual context mismatch')
        expected_type = ('tfng' if n <= 7 else 'matching-info' if 14 <= n <= 20
                         else 'multiple-choice' if n >= 37 else 'fill-blank')
        if q['type'] != expected_type:
            raise ValueError('Question type mismatch')
        key = q.get('correctAnswer')
        explanation = q.get('explanation')
        if not isinstance(key, str) or not key.strip() or not isinstance(explanation, str) or not explanation.strip():
            raise ValueError('Missing source key or explanation')
        key = key.strip()
        options = None
        if n <= 7:
            key = key.upper()
            if key not in ('TRUE', 'FALSE', 'NOT GIVEN'):
                raise ValueError('TFNG key mismatch')
        elif 14 <= n <= 20:
            options, key = headings, key.lower()
        elif 27 <= n <= 31:
            options = endings
        elif 32 <= n <= 36:
            options = summary
            matches = [option['value'] for option in options
                       if normalized(option['label']) == normalized(key)]
            if len(matches) != 1:
                raise ValueError('Summary key mapping is ambiguous')
            key = matches[0]
        elif n >= 37:
            options = coded_options(q.get('options'))
            if len(options) != 4:
                raise ValueError('Choice bank inventory mismatch')
        elif not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9'’ -]{0,119}", key):
            raise ValueError('Unreviewed alternate answer syntax')
        if options is not None and key not in {option['value'] for option in options}:
            raise ValueError('Key outside exact option domain')
        answers[qid] = {'answer': key, 'alternatives': [], 'options': options,
                        'explanation': private_explanation(qid, explanation)}

    # Match SQL's JSONB structural equality for block_config (already stripped
    # of scorer fields by the original public import); it is hashed into the
    # release and never emitted by the CLI.
    fingerprints = {
        'sections': [[row['id'], row['part_number'], digest(row['title']),
                      digest(row['content_html'])] for row in parts],
        'questions': [[row['id'], row['passage_id'], row['question_number'],
                       row['question_type'], digest(row['question_text']),
                       digest(row['group_id']), digest(row['group_html']),
                       digest(row['question_html']), row['block_config']]
                      for row in public_questions],
    }
    metadata = {'exam_id': TEST_ID, 'source_sha256': SOURCE_SHA, 'passages': 3,
                'mapped_questions': 40, 'heading_questions': 7, 'ending_questions': 5,
                'summary_questions': 5, 'alternate_forms': 0,
                'grading_rights': 'not reviewed', 'activation': 'not performed',
                'live_database': 'not contacted'}
    return fingerprints, answers, rows, metadata


if __name__ == '__main__':
    _, _, _, metadata = prepare_private(SOURCE.read_bytes())
    print(json.dumps(metadata, sort_keys=True))
