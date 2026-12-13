"""Read only public Supabase Auth settings; never authenticate or print keys."""
import json
from pathlib import Path
import re
import urllib.error
import urllib.parse
import urllib.request

ROOT = Path(__file__).resolve().parents[1]


def main():
    config = (ROOT / 'lib/app/config/supabase_config.dart').read_text(encoding='utf8')
    url = re.search(r"url\s*=\s*'([^']+)'", config).group(1)
    key = re.search(r"anonKey\s*=\s*'([^']+)'", config).group(1)
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme != 'https' or not parsed.hostname.endswith('.supabase.co'):
        raise RuntimeError('Expected the configured HTTPS Supabase project')
    request = urllib.request.Request(url + '/auth/v1/settings', headers={'apikey': key})
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            data = json.load(response)
            result = {'source': 'Read-only public Auth settings; no login or OAuth exchange',
                      'http_status': response.status, 'google_enabled': data.get('external', {}).get('google'),
                      'disable_signup': data.get('disable_signup'),
                      'oauth_device_tested': False, 'redirect_allowlist_verified': False}
    except (urllib.error.URLError, TimeoutError):
        print('Public Auth settings unavailable; no raw request/error was printed')
        return 1
    (ROOT / 'docs/auth_public_settings_20261212.json').write_text(json.dumps(result, indent=2) + '\n', encoding='utf8')
    print(json.dumps(result))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
