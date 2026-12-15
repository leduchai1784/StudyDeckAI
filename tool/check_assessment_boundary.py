"""Read-only production import/asset audit. Does not scan private backups."""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / 'lib'
KEY_BANKS = {
    'reading_mock_data.dart', 'listening_mock_data.dart', 'reading_sample_cluster.dart',
    'dictation_archive_repository.dart', 'ipa_mock_data.dart',
}
KEY_ASSETS = {
    'grammar_lessons.json', 'grammar_sample_cluster.json', 'reading_tests.json',
    'dictation_archive_lessons.json',
}


def audit():
    seen = set()
    pending = [LIB / 'main.dart']
    while pending:
        path = pending.pop().resolve()
        if path in seen or not path.is_file():
            continue
        if not path.is_relative_to(LIB.resolve()):
            raise ValueError('Import leaves application source root')
        seen.add(path)
        for uri in re.findall(r'''(?:import|export|part)\s+['"]([^'"]+)['"]''',
                              path.read_text(encoding='utf-8-sig')):
            if uri.startswith('package:studydeck_ai/'):
                pending.append(LIB / uri.split('/', 1)[1])
            elif ':' not in uri:
                pending.append(path.parent / uri)
    reachable_keys = [str(p.relative_to(LIB.resolve())) for p in seen
                      if p.name in KEY_BANKS or (p.name.startswith('cambridge_') and 'data' in p.name)]
    manifest = (ROOT / 'pubspec.yaml').read_text(encoding='utf-8')
    bundled_keys = [name for name in KEY_ASSETS if re.search(
        r'^\s*-\s*assets/data/' + re.escape(name) + r'\s*$', manifest, re.M)]
    if re.search(r'^\s*-\s*assets/data/\s*$', manifest, re.M):
        bundled_keys.append('assets/data/*')
    result = {'entry': 'lib/main.dart', 'reachable_source_files': len(seen),
              'reachable_key_banks': sorted(reachable_keys), 'bundled_key_assets': sorted(bundled_keys),
              'original_key_files_preserved': all((ROOT / 'assets/data' / name).is_file() for name in KEY_ASSETS),
              'scope': 'Static import/manifest check, not compiled APK or runtime verification'}
    result['pass'] = not reachable_keys and not bundled_keys and result['original_key_files_preserved']
    return result


if __name__ == '__main__':
    result = audit()
    print(json.dumps(result, ensure_ascii=False, indent=2))
    raise SystemExit(0 if result['pass'] else 1)
