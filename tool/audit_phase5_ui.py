"""Reproducible static UI/route inventory. No database, content crawl or secrets."""
from pathlib import Path
from collections import Counter
import json
import re

ROOT = Path(__file__).resolve().parents[1]


def main():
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
