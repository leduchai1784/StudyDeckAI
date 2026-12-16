# Learning UI optimization — 2026-12-16

Owner-requested bounded presentation improvement of the existing Learning tab. Status: **IMPLEMENTED / LOCAL_VERIFIED**; no new roadmap phase or phase acceptance.

`lib/features/learning/widgets/learning_overview.dart` groups vocabulary, grammar and IELTS together under “Kiến thức nền tảng”, following the owner's refinement. Vocabulary/grammar share a row and the IELTS topic-vocabulary card follows immediately within that section. Four skills and learning tools follow. Compact paired cards retain semantic pastel icons and a consistent navigation arrow. Tool descriptions are visible. The old exam section that only repeated Reading/Listening entry points is removed. Existing BeVietnamPro, purple brand/theme tokens and all nine destinations are preserved.

Search remains a local directory filter, now accepting Vietnamese multiword queries with or without accents. Existing clear, empty-state recovery, navigation behavior, focus and touch targets are retained. No content, progress, recommendation, AI, authentication or backend behavior is introduced.

Owner tools refinement: replaced the generic “Phát âm” shortcut with separate “Chép chính tả” (`/dictation`) and “Phân biệt âm IPA” (`/listening/ipa`) entries directly in “Công cụ học tập”. Both use existing screens; the route owner added the IPA route to the shared router. Existing Listening links are retained. The directory now has ten destinations. Updated the existing navigation test cases; final combined checks/build are owned by the coordinating root, pending at this handoff. No duplicate Flutter run or device work performed here.

Final combined evidence reported by coordinating root: **61 tests PASS, 5s**, whole analyzer clean **9.4s**, APK build PASS **18.9s**, `install -r` Success. This peer did not rerun those commands. Independently re-read source/test fingerprints: overview `EE9CD0C7079D3AA9B64A9D12A7389F16444EE5BE14C01ADCDD9E9114DA586AEF`, test `658049D712C673608E71A91D0468EE7F91F14A9313325E0547EF2ED123DEEC3E`; both match the frozen tools handoff. IPA native traversal/audio remains unverified by this peer; installation alone does not establish it. Root owns native smoke and subsequent shared-summary evidence.

## Actual verification

Owner grouping refinement: formatter and scoped diff check PASS; `flutter test --no-pub test/features/learning_overview_layout_test.dart`: **22 PASS / 0 FAIL** on the grouped foundation layout. Earlier full analyzer/raster/76-test evidence below belongs to the preceding layout revision; no new build/device check or full analyzer rerun for this section reorder.

- `dart format lib/features/learning/widgets/learning_overview.dart test/features/learning_overview_layout_test.dart`: PASS.
- `flutter test --no-pub test/features/learning_overview_layout_test.dart test/features/design_foundation_test.dart test/features/route_recovery_test.dart`: **76 PASS / 0 FAIL**. New tests cover all nine destinations, multiword/accent-insensitive search and 320/390/800dp at 1x/2x text in light/dark themes. Existing checks include empty-state reset, accessibility labels/targets and route recovery.
- `flutter analyze --no-pub`: no issues, 15.8s.
- `python tool/scan_secrets.py`: zero findings in working tree.
- Scoped `git diff --check`: PASS.
- Ignored local raster harness `scratch/learning_ui_visual_test.dart`: **2 PASS**. Inspected actual-font light/dark renders at 390dp (`scratch/learning-ui-light.png`, `scratch/learning-ui-dark.png`). Earlier harness attempt interrupted after async capture stalled; corrected test-zone raster handling and loaded bundled fonts before this successful run. These are widget renders, not device screenshots.

No APK build/install, native/device journey, Cloud change, provider request, Git publication or phase DONE claimed. Uncommitted peer Home/auth/entry-check work is preserved. Shared CURRENT_STATE/TASKS/CHANGELOG are owned by the existing Home peer; supplied this report for linking rather than editing overlapping files.
