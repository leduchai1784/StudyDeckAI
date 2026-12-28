"""Repository-specific secret guard. Prints rule/path/line only, never matches.

This is a bounded pattern scanner, not a replacement for a managed secret scanner.
--history reports historical exposure without modifying Git or contacting providers.
"""
import argparse
import base64
import json
import os
from pathlib import Path
import re
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
EXCLUDED = {'.git', '.dart_tool', 'build', '.agents', '.idea', 'scratch',
            'node_modules', '__pycache__', '.pub-cache', '.pub'}
EXTENSIONS = {'.dart', '.py', '.json', '.yaml', '.yml', '.toml', '.xml', '.plist',
              '.properties', '.md', '.sh', '.ps1', '.cmd', '.gradle', '.kts', '.env',
              '.sql', '.txt', '.xcconfig', '.kt', '.swift', '.ts', '.js', '.mjs', '.cjs', '.bat',
              '.ini', '.conf', '.config', '.pem', '.key', '.cpp', '.h', '.log', '.jsonl', '.ndjson'}
RULES = {
    'provider_key_literal': re.compile(r'AIza[\w-]{30,}|\bsk-(?:proj-)?[A-Za-z0-9_-]{25,}'),
    'private_key': re.compile(r'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),
    'encoded_key_fallback': re.compile(r"base64\.decode\(\s*['\"][A-Za-z0-9+/=]{24,}['\"]\s*\)"),
    'supabase_secret_key': re.compile(r'\bsb_secret_[A-Za-z0-9_-]{15,}'),
    'google_oauth_secret': re.compile(r'\bGOCSPX-[A-Za-z0-9_-]{20,}'),
}
PRIVATE_ASSIGNMENT = re.compile(
    r'''(?ix)\b(?:[A-Z_]*(?:API_KEY|CLIENT_SECRET|SERVICE_ROLE_KEY)|DB_PASSWORD|DATABASE_PASSWORD|POSTGRES_PASSWORD|PGPASSWORD|REFRESH_TOKEN)\b[\x27\x22]?\s*[:=]\s*[\x27\x22]([^\x27\x22]+)[\x27\x22]''')
DATABASE_URI = re.compile(r'''(?i)\bpostgres(?:ql)?://[^\s:@/]+:([^\s@\x27\x22/]+)@''')
BEARER_LITERAL = re.compile(r'(?i)\bBearer\s+([A-Za-z0-9._~-]{16,})')
JWT = re.compile(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+')
CLIENT = re.compile(r'generativelanguage\.googleapis\.com|api\.openai\.com|api\.anthropic\.com|x-goog-api-key|(?:GEMINI|OPENAI|ANTHROPIC|LLM)_API_KEY|SUPABASE_SERVICE_ROLE_KEY', re.IGNORECASE)


def placeholder(value):
    """Recognize explicit documentation/test placeholders, not arbitrary keys."""
    lowered = value.lower()
    return (value.startswith(('$', '<', '{')) or lowered.startswith(('test-', 'test_', 'fake-', 'example-', 'replace-', 'your-'))
            or lowered in {'', 'changeme', 'change-me', 'placeholder', 'private_sentinel', 'private_key_sentinel', 'private_diagnostic_sentinel'})


def client_asset_findings():
    """Check Flutter asset entries without reading operator-owned secrets."""
    manifest = ROOT / 'pubspec.yaml'
    if not manifest.exists():
        return []
    findings = []
    in_assets = False
    for number, line in enumerate(manifest.read_text(encoding='utf-8-sig').splitlines(), 1):
        if re.fullmatch(r'  assets:\s*(?:#.*)?', line):
            in_assets = True
            continue
        if not in_assets:
            continue
        if line.strip() and not line.lstrip().startswith('#') and not line.startswith('    '):
            in_assets = False
            continue
        match = re.match(r'    -\s+[\x27\"]?([^\x27\"#\s]+)', line)
        if not match:
            continue
        asset = ROOT / match.group(1)
        candidates = asset.rglob('*') if asset.is_dir() else [asset]
        for candidate in candidates:
            name = candidate.name.lower()
            if (name.startswith('.env') or candidate.suffix.lower() in {'.pem', '.key', '.jks', '.keystore', '.p12'}
                    or (name.endswith('.json') and ('service-account' in name or 'credentials' in name))):
                findings.append({'path': 'pubspec.yaml', 'line': number, 'rule': 'private_configuration_in_client_assets'})
    return findings


def scan_text(path, text):
    findings = []
    for number, line in enumerate(text.splitlines(), 1):
        for rule, pattern in RULES.items():
            if pattern.search(line):
                findings.append({'path': path, 'line': number, 'rule': rule})
        if path.startswith('lib/') and CLIENT.search(line):
            findings.append({'path': path, 'line': number, 'rule': 'client_provider_access'})
        for match in PRIVATE_ASSIGNMENT.finditer(line):
            value = match.group(1)
            # Public Supabase keys are intentionally client-visible.
            if not value.startswith('sb_publishable_') and not placeholder(value):
                findings.append({'path': path, 'line': number, 'rule': 'private_credential_assignment'})
        for match in DATABASE_URI.finditer(line):
            if not placeholder(match.group(1)):
                findings.append({'path': path, 'line': number, 'rule': 'database_password_in_uri'})
        for match in BEARER_LITERAL.finditer(line):
            if not placeholder(match.group(1)):
                findings.append({'path': path, 'line': number, 'rule': 'literal_bearer_token'})
        for match in JWT.finditer(line):
            try:
                part = match.group().split('.')[1]
                claims = json.loads(base64.urlsafe_b64decode(part + '=' * (-len(part) % 4)))
                if claims.get('role') == 'service_role':
                    findings.append({'path': path, 'line': number, 'rule': 'service_role_jwt'})
                elif claims.get('role') == 'authenticated' or claims.get('sub'):
                    findings.append({'path': path, 'line': number, 'rule': 'private_session_jwt'})
            except (ValueError, UnicodeError):
                continue
    return findings


def working_tree():
    findings = client_asset_findings()
    tracked = set(subprocess.check_output(['git', 'ls-files'], cwd=ROOT, text=True).splitlines())
    # Prune before traversal: never enter private ignored backup/venv directories.
    paths = []
    for directory, children, filenames in os.walk(ROOT):
        children[:] = [name for name in children if name not in EXCLUDED]
        paths.extend(Path(directory) / name for name in filenames)
    for path in paths:
        relative = path.relative_to(ROOT)
        if any(part in EXCLUDED for part in relative.parts) or not path.is_file():
            continue
        if path.suffix.lower() not in EXTENSIONS and not path.name.startswith('.env'):
            continue
        # Operator-owned, ignored environment secrets are never read or printed.
        if path.name.startswith('.env') and path.name != '.env.example' and relative.as_posix() not in tracked:
            continue
        try:
            findings.extend(scan_text(relative.as_posix(), path.read_text(encoding='utf-8-sig')))
        except UnicodeError:
            continue
    return findings


def history():
    findings = []
    revisions = subprocess.check_output(['git', 'rev-list', '--all'], cwd=ROOT, text=True).splitlines()
    # Capture all grep text internally. Only classified locations leave this process.
    expression = 'AIza|sk-|base64[.]decode|eyJ|sb_secret_|GOCSPX-|BEGIN .*PRIVATE KEY|generativelanguage[.]googleapis[.]com|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|CLIENT_SECRET|REFRESH_TOKEN|Bearer '
    for revision in revisions:
        result = subprocess.run(['git', 'grep', '-I', '-n', '-E', expression, revision, '--',
                                 'lib', 'tool', 'backend', 'supabase', 'docs', 'assets', '*.env', '*.json', '*.yaml', '*.toml', '*.md', '*.log'],
                                cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        if result.returncode not in (0, 1):
            raise RuntimeError('Git history scan failed; no raw output was printed')
        for line in result.stdout.decode('utf-8', errors='replace').splitlines():
            parts = line.split(':', 3)
            if len(parts) != 4:
                continue
            for finding in scan_text(parts[1], parts[3]):
                findings.append({**finding, 'line': int(parts[2]), 'commit': revision[:12]})
    return findings


def apk(path):
    """Look for the known historical fallback in a freshly built APK, silently.

    Comparing bytes handles encoded constants in native Dart snapshots. This
    does not claim to detect every unknown or obfuscated secret in a binary.
    """
    source_path = 'lib/features/ai_tutor/services/gemini_ai_tutor_service.dart'
    revisions = subprocess.check_output(['git', 'log', '--all', '--format=%H', '--', source_path],
                                        cwd=ROOT, text=True).splitlines()
    known = set()
    for revision in revisions:
        result = subprocess.run(['git', 'show', revision + ':' + source_path],
                                cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        if result.returncode != 0:
            continue
        for match in re.finditer(rb"base64\.decode\(\s*['\"]([A-Za-z0-9+/=]{24,})['\"]", result.stdout):
            encoded = match.group(1)
            known.add(encoded)
            known.add(base64.b64decode(encoded))
    if not known:
        raise RuntimeError('No historical fallback available; artifact comparison is unverified')
    findings = []
    with zipfile.ZipFile(path) as archive:
        for entry in archive.infolist():
            data = archive.read(entry)
            if any(value in data for value in known):
                findings.append({'path': entry.filename, 'rule': 'historical_provider_secret_in_apk'})
            findings.extend(artifact_patterns(entry.filename, data))
    return findings


def artifact_patterns(path, data):
    """Bounded literal pattern checks across decoded ZIP entries, including ELF."""
    findings = []
    for rule in ('provider_key_literal', 'supabase_secret_key', 'google_oauth_secret'):
        if re.search(RULES[rule].pattern.encode('ascii'), data):
            findings.append({'path': path, 'rule': rule + '_in_artifact'})
    # Crypto parsers in SDK snapshots contain PEM delimiter strings. A delimiter
    # without encoded key material is not itself a packaged private key.
    pem = rb'-----BEGIN ((?:RSA |EC |OPENSSH )?PRIVATE KEY)-----(?:\r?\n|\\n)[A-Za-z0-9+/=\\\r\n]{48,}-----END \1-----'
    if re.search(pem, data):
        findings.append({'path': path, 'rule': 'private_key_in_artifact'})
    for match in re.finditer(JWT.pattern.encode('ascii'), data):
        for item in scan_text('artifact', match.group().decode('ascii')):
            findings.append({'path': path, 'rule': item['rule'] + '_in_artifact'})
    if path.lower().endswith(('.json', '.txt', '.env', '.yaml', '.yml', '.xml', '.js', '.log')):
        for item in scan_text('artifact', data.decode('utf-8', errors='replace')):
            if item['rule'] in {'private_credential_assignment', 'database_password_in_uri', 'literal_bearer_token'}:
                findings.append({'path': path, 'rule': item['rule'] + '_in_artifact'})
    return findings


def logs():
    """Audit local text logs without entering backup or dependency directories."""
    findings = []
    for base in (ROOT / 'scratch', ROOT / 'build'):
        if not base.exists():
            continue
        for directory, children, filenames in os.walk(base):
            children[:] = [name for name in children if name not in EXCLUDED | {'backups', '.venv', 'venv'}]
            for name in filenames:
                path = Path(directory) / name
                if path.suffix.lower() not in {'.log', '.txt', '.jsonl', '.ndjson'} or '.private.' in name:
                    continue
                findings.extend(scan_text(path.relative_to(ROOT).as_posix(), path.read_text(encoding='utf-8', errors='replace')))
    return findings


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--history', action='store_true')
    parser.add_argument('--apk', type=Path)
    parser.add_argument('--logs', action='store_true')
    args = parser.parse_args()
    if sum((args.history, bool(args.apk), args.logs)) > 1:
        parser.error('Choose one scan scope')
    findings = apk(args.apk) if args.apk else history() if args.history else logs() if args.logs else working_tree()
    print(json.dumps({'scope': 'apk' if args.apk else 'history' if args.history else 'logs' if args.logs else 'working_tree',
                      'finding_count': len(findings), 'findings': findings}, ensure_ascii=True))
    return 1 if findings else 0


if __name__ == '__main__':
    raise SystemExit(main())
