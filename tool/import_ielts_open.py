"""Import a licensed Word Atlas snapshot; keep existing edited cards on repeat runs."""
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'tool/content_sources/word_atlas.json'
DEST = ROOT / 'assets/data/ielts_open_topics.json'
SOURCE_SHA256 = 'c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5'
NAMES = {
    'education': ('Education & Learning', 'Giáo dục và học tập'),
    'work': ('Work & Careers', 'Công việc và nghề nghiệp'),
    'technology': ('Technology', 'Công nghệ'),
    'science': ('Science & Research', 'Khoa học và nghiên cứu'),
    'environment': ('Environment', 'Môi trường'),
    'health': ('Health', 'Sức khỏe'),
    'society': ('Society', 'Xã hội'),
    'government': ('Government', 'Chính phủ'),
    'economy': ('Economy & Business', 'Kinh tế và kinh doanh'),
    'media': ('Media', 'Truyền thông'),
    'arts': ('Arts & Culture', 'Nghệ thuật và văn hóa'),
    'travel': ('Travel', 'Du lịch'),
    'city': ('Cities', 'Đô thị'),
    'nature': ('Nature', 'Thiên nhiên'),
    'daily': ('Daily Life', 'Đời sống'),
    'emotion': ('Feelings', 'Cảm xúc'),
    'thinking': ('Thinking & Ideas', 'Tư duy và ý tưởng'),
    'sport': ('Sport', 'Thể thao'),
    'history': ('History', 'Lịch sử'),
}


def main():
    if hashlib.sha256(SOURCE.read_bytes()).hexdigest() != SOURCE_SHA256:
        raise ValueError('Source snapshot changed; review the data and migration before importing')
    data = json.loads(SOURCE.read_text(encoding='utf-8'))
    existing = json.loads(DEST.read_text(encoding='utf-8')) if DEST.exists() else []
    by_topic = {topic['id']: topic for topic in existing}
    stored_ids = [word['id'] for topic in existing for word in topic['words']]
    ids = set(stored_ids)
    if len(ids) != len(stored_ids):
        raise ValueError('Duplicate IDs in existing data')
    for slug, (title, subtitle) in NAMES.items():
        deck = 'IELTS_OPEN_' + slug.upper()
        topic = by_topic.setdefault(deck, {'id': deck, 'title': title, 'subtitle': subtitle, 'words': []})
        old = {word['source_entry_id']: word for word in topic['words']}
        # B1/B2 are source estimates, not official CEFR or IELTS band labels.
        candidates = [entry for entry in data if entry['topic'] == slug and entry['cefr'] in ('B1', 'B2')
                      and re.search(r'\b' + re.escape(entry['w']) + r'\b', entry['ex'][1]['en'], re.I)]
        assert len(candidates) >= 20, 'Not enough usable examples in ' + slug
        for entry in candidates[:20]:
            if entry['id'] in old:
                continue
            sense = entry['senses'][0]
            ident = 3_000_000_000 + int(hashlib.sha256(('word-atlas:' + entry['id'] + ':0').encode()).hexdigest()[:10], 16)
            assert ident not in ids, 'ID collision'
            ids.add(ident)
            example_index = 0 if entry['id'] == 'multiply' else 1
            example = entry['ex'][example_index]['en']
            assert sense['en'].strip() and example.strip()
            assert re.search(r'\b' + re.escape(entry['w']) + r'\b', example, re.I), 'Example does not contain the headword'
            topic['words'].append({
                'id': ident, 'title': entry['w'], 'part_of_speech': sense['pos'],
                'viword': '', 'description': sense['en'], 'videscription': '',
                'transcription': entry['uk'], 'example': example, 'level': 'IELTS',
                'custom_deck_id': deck,
                'collocations': [item.split('｜', 1)[0] for item in entry.get('col', [])],
                'synonyms': entry.get('syn', []), 'source_id': 'word_atlas_cc_by_4',
                'source_entry_id': entry['id'], 'source_sense_index': 0,
                'source_example_index': example_index,
                'source_cefr_estimate': entry['cefr'], 'review_status': 'pending',
            })
    DEST.write_text(json.dumps(list(by_topic.values()), ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print('Topics:', len(by_topic), 'Cards:', sum(len(t['words']) for t in by_topic.values()))
    print('Snapshot SHA256:', hashlib.sha256(SOURCE.read_bytes()).hexdigest())


if __name__ == '__main__':
    main()
