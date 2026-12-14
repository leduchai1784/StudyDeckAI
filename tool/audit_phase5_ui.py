"""Reproducible static UI/route inventory. No database, content crawl or secrets."""
from pathlib import Path
from collections import Counter
import json
import re
import argparse
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def consistency_inventory(baseline_ref):
    """Comparable source syntax counts; classifications require contextual review."""
    patterns = {
        'colors': r'Color\(0x|Colors\.', 'text_styles': r'TextStyle\(',
        'google_fonts': r'GoogleFonts\.', 'insets': r'EdgeInsets\.',
        'circular_radius': r'BorderRadius\.circular\(', 'shadows': r'BoxShadow\(',
        'button_style': r'ButtonStyle\(|(?:ElevatedButton|OutlinedButton)\.styleFrom\(',
        'input_decoration': r'InputDecoration\(', 'box_decoration': r'BoxDecoration\(',
        'scaffold': r'\bScaffold\(', 'app_bar': r'\bAppBar\(',
        'bottom_sheet': r'\b(?:showModalBottomSheet|showBottomSheet|BottomSheet)\b',
        'dialog': r'\b(?:showDialog|AlertDialog|Dialog)\b', 'snackbar': r'\bSnackBar\(',
    }
    shared = r'\b(?:CustomButton|StitchBentoCard|LearningPage|LearningSection|LearningGrid|LearningHero|LearningStat|LearningStatePanel|SurveyStepLayout|SurveyProgressHeader|AppBackButton|StudyDeckHeaderBadge|LoginScreen|LoginSheetPage)\('
    def metrics(text):
        return {name: len(re.findall(pattern, text)) for name, pattern in patterns.items()}
    files = []
    for path in sorted((ROOT/'lib').rglob('*.dart')):
        name = path.relative_to(ROOT).as_posix()
        if not (name.startswith('lib/features/') and ('/screens/' in name or '/widgets/' in name)
                or name.startswith('lib/shared/widgets/')):
            continue
        before = subprocess.run(['git', 'show', f'{baseline_ref}:{name}'], cwd=ROOT,
                                capture_output=True).stdout.decode('utf-8')
        after = path.read_text(encoding='utf-8')
        overrides = []
        for match in re.finditer(r'(?:const\s+)?Color\(0x[\dA-Fa-f]+\)|Colors\.\w+(?:\[\d+\])?', after):
            expression = match[0]
            around = after[max(0,match.start()-90):match.end()+70]
            valid = ('transparent' in expression or 'card_blast' in name or
                     'Colors.black' in expression and ('alpha:' in around or 'BoxShadow' in around))
            overrides.append({'line':after.count('\n',0,match.start())+1,'expression':expression,
                              'classification':'CONTENT_OR_COMPOSITING_OVERRIDE' if valid else 'REVIEW_REQUIRED'})
        files.append({'source':name,'screen_file':path.name.endswith('screen.dart'),
                      'before':metrics(before),'after':metrics(after),
                      'shared_components_before':len(re.findall(shared,before)),
                      'shared_components_after':len(re.findall(shared,after)),
                      'presentation_changed':before!=after,'remaining_color_expressions':overrides,
                      'runtime_verified':False,'status':'REVIEW_REQUIRED'})
    result = {'baseline_ref':baseline_ref,'scope':'feature screens/widgets and shared widgets only; same lexical expressions before/after',
              'screen_files':sum(f['screen_file'] for f in files),
              'before':{key:sum(f['before'][key] for f in files) for key in patterns},
              'after':{key:sum(f['after'][key] for f in files) for key in patterns},'files':files,
              'note':'Syntax counts are not unique styles or proof of conformance. Review-required literals and runtime states must be resolved in the human ledger; baseline does not include AppTheme.'}
    (ROOT/'docs/ui_consistency_inventory.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print(json.dumps({k:result[k] for k in ['screen_files','before','after']}))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--consistency', action='store_true')
    parser.add_argument('--baseline-ref', default='63fb01d')
    args = parser.parse_args()
    if args.consistency:
        consistency_inventory(args.baseline_ref)
        return
    source = (ROOT / "lib/app/routes/user_routes.dart").read_text(encoding="utf-8")
    matches = list(re.finditer(r"path: '([^']+)'", source))
    entries = {}
    for index, match in enumerate(matches):
        end = matches[index + 1].start() if index + 1 < len(matches) else len(source)
        for symbol in re.findall(r"\b(\w+Screen)\(", source[match.end():end]):
            entries.setdefault(symbol, []).append(match[1])
    entries["LearnerSetupScreen"] = ["/entry", "/setup-loading", "/setup-error", "/setup-conflict"]
    entries["CourseListScreen"] = ["/learning?tab=grammar (embedded)"]
    states = {name: "RESTYLE" for name in (
        "OnboardingScreen", "LoginScreen", "SurveyGoalScreen", "SurveyCurrentLevelScreen",
        "SurveyTimeScreen", "SurveyReferralScreen", "SurveySummaryScreen", "SurveyStartingPointScreen",
        "AiTutorChatScreen", "SettingsScreen", "FlashcardReviewScreen")}
    states.update({name: "REFACTOR" for name in ("HomeScreen", "ProfileScreen", "LearningRoadmapScreen")})
    states.update({name: "BLOCKED" for name in (
        "AiAssessmentScreen", "DocumentQnaScreen", "UploadDocumentScreen", "DocumentListScreen")})
    all_dart = {p: p.read_text(encoding="utf-8") for p in (ROOT / "lib").rglob("*.dart")}
    screens = []
    for path in sorted((ROOT / "lib/features").rglob("*screen.dart")):
        text = all_dart[path]
        symbols = re.findall(r"class (\w+) extends (?:StatefulWidget|StatelessWidget)", text)
        symbol = next((name for name in symbols if name.endswith("Screen")), path.stem)
        dependencies = re.findall(r"import '([^']+(?:service|repository|/data/|/models/)[^']*)';", text)
        callers = [p.relative_to(ROOT).as_posix() for p, body in all_dart.items()
                   if p != path and re.search(r"\b" + re.escape(symbol) + r"\(", body)]
        screens.append({"screen": symbol, "source": path.relative_to(ROOT).as_posix(),
                        "routes": entries.get(symbol, []),
                        "classification": states.get(symbol, "KEEP"),
                        "source_dependencies": dependencies, "constructor_callers": callers,
                        "hardcoded_colors": len(re.findall(r"Color\(0x|Colors\.", text)),
                        "text_styles": text.count("TextStyle("),
                        "fixed_heights": len(re.findall(r"height:\s*\d", text))})
    result = {"scope": "Static source evidence; no live/device acceptance implied",
              "screens": screens, "literal_routes": [m[1] for m in matches],
              "loop_routes": ["/entry", "/setup-loading", "/setup-error", "/setup-conflict",
                              "/change-password", "/forgot-password", "/reset-password"],
              "notes": ["Route mapping is lexical; query, dynamic dispatch and local Navigator entries need interpretation.",
                        "No constructor caller means unverified entry, not permission to delete a screen.",
                        "RESTYLE includes two flashcard semantic-color compatibility changes, not a complete screen rewrite."]}
    target = ROOT / "docs/ui_inventory_phase5.json"
    target.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"screens": len(screens), "literal_routes": len(matches),
                      "classification": dict(Counter(item["classification"] for item in screens))}))


if __name__ == "__main__":
    main()
