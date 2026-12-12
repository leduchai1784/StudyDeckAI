"""Structural acceptance check; does not certify translation quality."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def main():
    topics = json.loads((ROOT / 'assets/data/ielts_open_topics.json').read_text(encoding='utf8'))
    source = {w['id']: w for w in json.loads((ROOT / 'tool/content_sources/word_atlas.json').read_text(encoding='utf8'))}
    words = [w for t in topics for w in t['words']]
    assert len(topics) == 19 and len(words) == 380
    assert len({w['id'] for w in words}) == 380
    for word in words:
        for key in ('viword', 'videscription', 'example_vi'):
            assert isinstance(word.get(key), str) and word[key].strip(), (word['id'], key)
        assert isinstance(word['collocations_vi'], list)
        assert len(word['collocations_vi']) == len(word['collocations'])
        assert all(isinstance(v, str) and v.strip() for v in word['collocations_vi'])
        assert word['review_status'] == 'pending'
        entry = source[word['source_entry_id']]
        assert word['description'] == entry['senses'][word['source_sense_index']]['en']
        assert word['example'] == entry['ex'][word['source_example_index']]['en']
    print('PASS: 19 topics, 380 translated entries; source text preserved; all pending review.')


if __name__ == '__main__':
    main()
