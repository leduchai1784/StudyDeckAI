"""Check built asset inventories, without reading archived content."""
import argparse
import base64
import json
from pathlib import Path
from zipfile import ZipFile

ARCHIVES = {
    'speaking_forecast_part1.json',
    'speaking_forecast_part1_compulsory.json',
    'speaking_forecast_part2_3.json',
    'writing_translation_buoc1.json',
    'writing_translation_buoc2.json',
    'writing_translation_buoc3.json',
    'writing_translation_buoc4.json',
    'writing_translation_buoc5.json',
    'tutor_local_lookup_v2.json',
    'tutor_local_extension_v3.json',
}
LOGO = b'assets/images/app_logo_full.png'


RETIRED_AUDIO_PREFIXES = (
    'dictation_sd_v1_', 'shd_sd_', 'shadowing_sd_v1_manifest',
    'speaking_sd_starter_v1_',
)
RETIRED_PATH_PREFIX = 'assets/audio/listening_original/'
AUDIO_ROOT = Path(__file__).resolve().parent.parent / 'assets' / 'audio'


def _required_audio_names():
    # Exact source-linked IPA and vocabulary entries, plus EntryCheck.
    return {
        path.name for path in AUDIO_ROOT.iterdir()
        if path.is_file() and (
            path.name == 'entry_check_v1.mp3' or
            path.name.startswith(('ipa_sd_', 'vocab_sd_'))
        )
    }


def _forbidden_name(name):
    basename = Path(name).name
    return (basename in ARCHIVES or
            basename.startswith(RETIRED_AUDIO_PREFIXES) or
            RETIRED_PATH_PREFIX in name)


def check_names(names):
    names = list(names)
    present = sorted({name for name in names if _forbidden_name(name)})
    if present:
        raise ValueError(f'Unexpected bundled retired lesson assets: {present}')
    missing = _required_audio_names() - {Path(name).name for name in names}
    if missing:
        raise ValueError(f'Missing active audio assets: {sorted(missing)}')


def check_manifest(data):
    if LOGO not in data:
        raise ValueError('Not the expected StudyDeck asset manifest')
    for name in sorted(ARCHIVES):
        if name.encode('utf-8') in data:
            raise ValueError(f'Unexpected archived lesson manifest entry: {name}')
    for prefix in (*RETIRED_AUDIO_PREFIXES, RETIRED_PATH_PREFIX):
        if prefix.encode('utf-8') in data:
            raise ValueError(f'Unexpected retired audio manifest entry: {prefix}')
    for name in sorted(_required_audio_names()):
        if f'assets/audio/{name}'.encode('utf-8') not in data:
            raise ValueError(f'Missing active audio manifest entry: {name}')


def check_web(root):
    assets = root / 'assets'
    check_names(path.relative_to(root).as_posix() for path in root.rglob('*') if path.is_file())
    manifests = []
    binary = assets / 'AssetManifest.bin'
    web = assets / 'AssetManifest.bin.json'
    if binary.is_file():
        manifests.append(binary.read_bytes())
    if web.is_file():
        manifest = json.loads(web.read_text(encoding='utf-8'))
        if not isinstance(manifest, str):
            raise ValueError('Unexpected Web asset manifest encoding')
        manifests.append(base64.b64decode(manifest, validate=True))
    if not manifests:
        raise ValueError('Missing Web asset manifest')
    for manifest in manifests:
        check_manifest(manifest)


def check_apk(path):
    with ZipFile(path) as apk:
        check_names(apk.namelist())
        check_manifest(apk.read('assets/flutter_assets/AssetManifest.bin'))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    target = parser.add_mutually_exclusive_group(required=True)
    target.add_argument('--web', type=Path)
    target.add_argument('--apk', type=Path)
    args = parser.parse_args()
    if args.web is not None:
        check_web(args.web)
    else:
        check_apk(args.apk)
    print('PASS: retired lesson archives/audio absent; active assessment and source audio retained')


if __name__ == '__main__':
    main()
