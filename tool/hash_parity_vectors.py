"""Generate authoritative Python-v1 canonical bytes; no algorithm changes."""
import hashlib
import json
from pathlib import Path


def main():
    records = [
        {'metadata': {'checksum': 'excluded'}, 'text': 'Tiếng Việt — chào bạn', 'null': None},
        {'z': [None, True, False], 'a': {'b': 2, 'a': 1}, 'metadata': {}},
        *({'metadata': {}, 'value': n} for n in (1, 1.0, -0.0, 0.5, 1e-7, 1e20)),
        {'metadata': {}, 'text': 'é'}, {'metadata': {}, 'text': 'e\u0301'},
        {'metadata': {}, 'text': '\n\t😀'},
    ]
    vectors = []
    for i, record in enumerate(records):
        shadow = {**record, 'metadata': {k: v for k, v in record['metadata'].items() if k != 'checksum'}}
        canonical = json.dumps(shadow, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False)
        vectors.append({'name': f'record-{i}', 'record': record, 'canonical': canonical,
                        'sha256': hashlib.sha256(canonical.encode('utf-8')).hexdigest()})
    files = []
    for name, data in [('utf8-crlf', 'Tiếng Việt\r\n'.encode('utf-8')),
                       ('utf8-bom', b'\xef\xbb\xbf' + 'Tiếng Việt\n'.encode('utf-8')),
                       ('binary-asset', bytes(range(256)))]:
        files.append({'name': name, 'bytes': list(data), 'sha256': hashlib.sha256(data).hexdigest()})
    path = Path('docs/dataset-integration/evidence/phase3_6/hash-vectors.json')
    path.write_text(json.dumps({'algorithm': 'python-json-v1', 'records': vectors, 'files': files}, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'{len(vectors)} record vectors, {len(files)} byte vectors')


if __name__ == '__main__':
    main()
