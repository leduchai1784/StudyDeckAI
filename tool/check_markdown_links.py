"""Check local Markdown link targets; external URLs and anchors are not fetched."""
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
EXCLUDED = {'.git', '.dart_tool', '.agents', 'build', 'scratch', 'node_modules', '.idea'}


def main():
    checked = 0
    missing = []
    files = [path for path in ROOT.rglob('*.md') if not any(p in EXCLUDED for p in path.relative_to(ROOT).parts)]
    for path in files:
        in_code = False
        for number, line in enumerate(path.read_text(encoding='utf-8-sig').splitlines(), 1):
            if line.lstrip().startswith(('```', '~~~')):
                in_code = not in_code
                continue
            if in_code:
                continue
            for match in re.finditer(r'!?\[[^\]]*\]\((<[^>]+>|[^)\s]+)(?:\s+"[^"]*")?\)', line):
                target = match.group(1).strip('<>')
                if target.startswith('#') or re.match(r'^[a-zA-Z][a-zA-Z0-9+.-]+://|^mailto:', target):
                    continue
                target = target.split('#', 1)[0].replace('%20', ' ')
                checked += 1
                if not (path.parent / target).exists():
                    missing.append({'path': path.relative_to(ROOT).as_posix(), 'line': number, 'target': target})
    print(json.dumps({'markdown_files': len(files), 'local_links_checked': checked, 'missing': missing}, ensure_ascii=True))
    return 1 if missing else 0


if __name__ == '__main__':
    raise SystemExit(main())
