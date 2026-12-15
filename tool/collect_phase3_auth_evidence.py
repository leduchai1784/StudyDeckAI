"""Collect ONLY allowlisted acceptance markers; never persist raw device logs."""
import argparse
import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LABELS = {
    'A server_validated_google_session', 'B server_validated_google_session',
    'PASS sdk_existing_session_server_validated',
    *{f'PASS {owner}_{check}' for owner in ('A', 'B') for check in (
        'own_profile_exists', 'own_onboarding_exists',
        'cannot_read_other_existing_profile', 'cannot_read_other_existing_onboarding')},
}


def markers(pid):
    if not re.fullmatch(r'[1-9][0-9]{0,8}', pid):
        raise ValueError('Invalid process ID')
    result = subprocess.run(['adb', '-s', 'emulator-5554', 'logcat', '-d', '--pid', pid,
                             '-s', 'flutter:I'], capture_output=True, timeout=20, check=True)
    found = set()
    for line in result.stdout.decode('utf-8', errors='replace').splitlines():
        if 'PHASE3_AUTH ' in line:
            label = line.split('PHASE3_AUTH ', 1)[1].strip()
            if label in LABELS:
                found.add(label)
    return sorted(found)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--initial-pid', required=True)
    parser.add_argument('--restart-pid', required=True)
    args = parser.parse_args()
    initial = markers(args.initial_pid)
    restored = markers(args.restart_pid)
    required = LABELS - {'PASS sdk_existing_session_server_validated'}
    report = {
        'environment': 'Owner-assisted Google OAuth, Android 15 emulator, real Supabase Cloud',
        'project_ref': 'sxrbxlsuuqidjrpgzxwb',
        'two_accounts_distinct_and_server_validated': required.issubset(initial),
        'rls_existing_profile_onboarding_checks_passed': sum(
            label.startswith('PASS ') and label != 'PASS sdk_existing_session_server_validated' for label in initial),
        'process_restart_observed': args.initial_pid != args.restart_pid,
        'restored_sdk_session_server_validated': args.initial_pid != args.restart_pid
            and 'PASS sdk_existing_session_server_validated' in restored,
        'initial_markers': initial, 'after_restart_markers': restored,
        'cloud_database_writes': False, 'raw_logs_or_credentials_saved': False,
        'limits': ['Read-only users/onboarding RLS only; no live assessment migration or scoring',
                   'Existing SDK session validation is not full native onboarding/consent/profile-sync acceptance'],
    }
    path = ROOT / 'docs/phase3/real-auth.json'
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(json.dumps({k: v for k, v in report.items() if k not in ('initial_markers', 'after_restart_markers')}, indent=2))
    return 0 if report['two_accounts_distinct_and_server_validated'] and report['restored_sdk_session_server_validated'] else 2


if __name__ == '__main__':
    raise SystemExit(main())
