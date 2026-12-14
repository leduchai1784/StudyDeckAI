"""Collect only test-harness UI screenshots, never general app/private files."""
import argparse
import io
from pathlib import Path
import subprocess
import tarfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('phase', choices=['before', 'after'])
    parser.add_argument('--series', choices=['ui-consistency', 'ui-sizing'],
                        default='ui-consistency')
    parser.add_argument('--device', default='emulator-5554')
    parser.add_argument('--label', choices=['pixel9', 'pixel9-scale15', 'pixel7-scale15', 'symmetry', 'entry'])
    args = parser.parse_args()
    directory = f"app_flutter/{args.series.replace('-', '_')}_{args.phase}"
    result = subprocess.run(
        ['adb', '-s', args.device, 'exec-out', 'run-as',
         'com.example.studydeck_ai', 'tar', '-cf', '-', directory],
        capture_output=True, timeout=30)
    if result.returncode:
        raise SystemExit('Test screenshot directory unavailable; run harness with --no-uninstall')
    target = Path('docs/screenshots') / args.series / args.phase
    if args.label:
        target = target / args.label
    target.mkdir(parents=True, exist_ok=True)
    count = 0
    with tarfile.open(fileobj=io.BytesIO(result.stdout)) as archive:
        for member in archive:
            if not member.isfile() or not member.name.startswith(directory + '/'):
                continue
            name = Path(member.name).name
            if not name.endswith(('.png', '.json')) or member.size > 20000000:
                raise SystemExit('Unexpected test screenshot artifact')
            with archive.extractfile(member) as source:
                (target / name).write_bytes(source.read())
            count += name.endswith('.png')
    print(f'Collected {count} {args.phase} runtime screenshots')


if __name__ == '__main__':
    main()
