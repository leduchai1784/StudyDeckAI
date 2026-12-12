"""Translate pending IELTS entries using the project's configured Gemini service."""
import base64
import json
import os
from pathlib import Path
import re
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
PATH = ROOT / 'assets/data/ielts_open_topics.json'
FIELDS = ('viword', 'videscription', 'example_vi', 'collocations_vi')


def missing(word, field):
    value = word.get(field)
    if field == 'collocations_vi':
        return not isinstance(value, list) or len(value) != len(word['collocations']) or any(not isinstance(v, str) or not v.strip() for v in value)
    return not isinstance(value, str) or not value.strip()


def main():
    service = (ROOT / 'lib/features/ai_tutor/services/gemini_ai_tutor_service.dart').read_text(encoding='utf8')
    encoded = re.search(r"base64.decode\('([^']+)'\)", service)
    key = os.environ.get('GEMINI_API_KEY') or (base64.b64decode(encoded.group(1)).decode() if encoded else '')
    if not key:
        raise RuntimeError('Configure GEMINI_API_KEY before translating')
    models = re.findall(r"'(gemini-[^']+)'", service)[:4]
    topics = json.loads(PATH.read_text(encoding='utf8'))
    for topic_id in [t['id'] for t in topics]:
        topics = json.loads(PATH.read_text(encoding='utf8'))
        topic = next(t for t in topics if t['id'] == topic_id)
        pending = [w for w in topic['words'] if w.get('review_status') != 'approved' and any(missing(w, k) for k in FIELDS)]
        if not pending:
            continue
        payload = [{k: w[k] for k in ['id', 'title', 'part_of_speech', 'description', 'example', 'collocations']} for w in pending]
        prompt = ('Translate these English learning entries into natural Vietnamese, using the supplied sense and part of speech. '
                  'Return ONLY a JSON array with exactly the same IDs and keys id, viword (concise Vietnamese meaning), '
                  'videscription (Vietnamese definition), example_vi (Vietnamese translation of the whole example), '
                  'collocations_vi (array of Vietnamese translations in the same order). Preserve numbers and facts. '
                  'Do not add senses or claim approval. Data: ' + json.dumps(payload, ensure_ascii=False))
        translated = None
        for model in models:
            body = json.dumps({'contents': [{'parts': [{'text': prompt}]}], 'generationConfig': {'responseMimeType': 'application/json'}}).encode()
            request = urllib.request.Request('https://generativelanguage.googleapis.com/v1beta/models/' + model + ':generateContent', data=body, headers={'Content-Type': 'application/json', 'x-goog-api-key': key})
            try:
                with urllib.request.urlopen(request, timeout=90) as response:
                    result = json.load(response)
                raw = ''.join(p.get('text', '') for p in result['candidates'][0]['content']['parts'])
                rows = json.loads(raw)
                if isinstance(rows, dict):
                    rows = next(v for v in rows.values() if isinstance(v, list))
                mapped = {r['id']: r for r in rows}
                assert len(mapped) == len(rows)
                assert set(mapped) == {w['id'] for w in pending}
                for word in pending:
                    row = mapped[word['id']]
                    assert all(isinstance(row[k], str) and row[k].strip() for k in ['viword', 'videscription', 'example_vi'])
                    assert len(row['collocations_vi']) == len(word['collocations'])
                    assert isinstance(row['collocations_vi'], list) and all(isinstance(v, str) and v.strip() for v in row['collocations_vi'])
                translated = mapped
                break
            except Exception as error:
                print(topic['id'], model, type(error).__name__, flush=True)
        if translated is None:
            raise RuntimeError('Translation unavailable; original content retained')
        for word in pending:
            word.update({k: translated[word['id']][k] for k in FIELDS if missing(word, k)})
            word['translation_origin'] = 'AI-assisted Vietnamese translation; pending human review'
            word['translation_model'] = model
            word['review_status'] = 'pending'
        temporary = ROOT / 'tool/ielts_translation.pending.json'
        try:
            temporary.write_text(json.dumps(topics, ensure_ascii=False, indent=2) + '\n', encoding='utf8')
            temporary.replace(PATH)
        finally:
            temporary.unlink(missing_ok=True)
        print(topic['id'], 'translated', len(pending), flush=True)


if __name__ == '__main__':
    main()
