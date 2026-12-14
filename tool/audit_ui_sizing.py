"""Inventory sizing expressions without treating every fixed value as a bug."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
PATTERNS = {
    'fixed_dimensions': r'\b(?:width|height|size|radius|fontSize):\s*\d+(?:\.\d+)?',
    'insets': r'\bEdgeInsets\.(?:all|symmetric|only|fromLTRB)\(',
    'spacer': r'\bSizedBox(?:\.square)?\(',
    'radius': r'\bBorderRadius\.circular\(',
    'constraints': r'\bBoxConstraints\(',
    'viewport': r'\bMediaQuery\.',
    'layout_builder': r'\bLayoutBuilder\(',
    'fitted_box': r'\bFittedBox\(',
    'transform_scale': r'\bTransform\.scale\(',
    'aspect_ratio': r'\b(?:AspectRatio\(|childAspectRatio:)',
    'fractional_size': r'\bFractionallySizedBox\(',
    'text_scaling': r'\b(?:TextScaler\.|textScaleFactor:|textScaler:|textScalerOf\()',
    'screen_util': r'\bScreenUtil\b|\b\d+(?:\.\d+)?\.(?:w|h|sp|r)\b',
    'theme_type': r'(?:Theme\.of\(context\)|AppTheme)\.textTheme',
    'dimension_token': r'\bAppDimensions\.',
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('phase', choices=['before', 'after'])
    args = parser.parse_args()
    files, totals = [], Counter()
    for path in sorted((ROOT / 'lib').rglob('*.dart')):
        relative = path.relative_to(ROOT).as_posix()
        if not relative.startswith(('lib/features/', 'lib/shared/', 'lib/app/')):
            continue
        source = path.read_text(encoding='utf-8')
        occurrences = []
        for kind, pattern in PATTERNS.items():
            for match in re.finditer(pattern, source):
                occurrences.append({'kind': kind,
                    'line': source.count('\n', 0, match.start()) + 1,
                    'expression': match[0]})
                totals[kind] += 1
        files.append({'source': relative,
            'sha256': hashlib.sha256(source.encode()).hexdigest(),
            'counts': dict(Counter(item['kind'] for item in occurrences)),
            'occurrences': sorted(occurrences, key=lambda item: item['line'])})
    result = {'scope': 'lib/features, lib/shared, lib/app; lexical occurrence inventory',
        'note': 'Counts include legitimate geometry and are not conformance/defect totals.',
        'phase': args.phase, 'totals': dict(totals), 'files': files}
    (ROOT / f'docs/ui_sizing_{args.phase}.json').write_text(
        json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(json.dumps({'files': len(files), 'phase': args.phase, 'totals': dict(totals)}))


if __name__ == '__main__':
    main()
