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
}
LOGO = b'assets/images/app_logo_full.png'


def check_names(names):
    present = sorted({Path(name).name for name in names} & ARCHIVES)
    if present:
        raise ValueError(f'Unexpected bundled Speaking/Writing archives: {present}')


def check_manifest(data):
    if LOGO not in data:
        raise ValueError('Not the expected StudyDeck asset manifest')
    for name in sorted(ARCHIVES):
        if name.encode('utf-8') in data:
            raise ValueError(f'Unexpected Speaking/Writing manifest entry: {name}')


def check_web(root):
    assets = root / 'assets'
    check_names(path.name for path in root.rglob('*') if path.is_file())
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
    print('PASS: built Speaking/Writing archive files and manifest entries absent (8)')


if __name__ == '__main__':
    main()
