# Catalog download repair — 2026-12-15

## CEFR follow-up — owner requested new dataset in CEFR section

`expandedCefrPreview()` loads the actual pending-review `expanded_cefr` release. Default CEFR screen now shows CEFR-J A1/A2/B1/B2 with their real word counts (1,166 / 1,411 / 2,445 / 2,779), review label and CEFR-J attribution. Each opens the shared topic-detail view with all available word fields; official study/progress remains gated. No new C1/C2 dataset is claimed. The existing published word service and learner IDs/history are preserved. Cloud metadata is unchanged, and generic `load('expanded_cefr')` still rejects unapproved activation. Explicit fixture/asset mode remains separate.

Large word lists now use ListView.builder and stable row storage keys, rendering only visible rows. This avoids eagerly creating thousands of expansion tiles for B1/B2; the same improvement applies to IELTS detail.

Actual verification: focused catalog/IELTS/CEFR/large-list checks **21 PASS**; `flutter test --no-pub test/unit/cloud_learning_catalog_live_test.dart --dart-define=LIVE_CATALOG_READ=true --plain-name "live expanded CEFR retains 7801 words across A1 to B2"` **1 PASS**, confirming exact level IDs/counts, 7,801 unique original word IDs and typed parsing. `flutter analyze --no-pub` **No issues found (6.7s)** after one curly-brace lint repair. APK build running. No Cloud write/migration/provider call/Git publication/phase acceptance. CEFR device viewing not yet verified.

Coordination: live verified grammar Codex at w7:p17 was notified through Herdr of catalog/UI/test/shared-document claims and build slot; no new agent was spawned. Reviewer state remains the prior onboarding review and does not independently certify this CEFR change.

CEFR final APK build **PASS** (28.5s); `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk` returned **Success**, preserving app storage. App restart requested with am start -W; final launch result recorded in builder state. Real Cloud transport and local UI tests are verified; native CEFR visual acceptance remains unverified.

Initial cold-launch wait reported timeout (11,206ms), with process 17584 running. A subsequent `am start -W` returned **Status: ok**, intent delivered to the currently running **top-most instance**, WaitTime 84ms. Installation and foreground launch are verified; no screenshot/native CEFR navigation is claimed.

Owner requested real database lesson downloads, then prioritized IELTS vocabulary by topic. No mock learning content was added. Existing onboarding changes are preserved.

`CloudLearningCatalog.load` now reads the three existing published vocabulary namespaces (`cefr`, `ielts_legacy`, `ielts_open`) through public Supabase Data API with the existing client identity/RLS. Reads select only lesson ID, order and content, filter the release course, paginate and order ascending by order_index/id. Release readiness, payload identity, duplicate/order and inventory checks remain mandatory; failed downloads do not fall back to assets. Grammar retains the answer-free server RPC; raw grammar lesson reads are not introduced.

Actual verification:

- `flutter test --no-pub test/unit/cloud_learning_catalog_test.dart`: **14 PASS**. Grammar RPC transport, public vocabulary paging, unsupported namespaces, pending releases, incomplete/duplicate/out-of-order/network failures covered. First run had one test expectation mismatch for SDK-generated null ordering; corrected assertion and reran successfully.
- `flutter test --no-pub test/unit/cloud_learning_catalog_live_test.dart --dart-define=LIVE_CATALOG_READ=true --plain-name "live public vocabulary retains 860 original words"`: **1 PASS**, read-only real Cloud comparison of all three vocabulary releases against original source assets, including 380 IDs beyond int32. This is transport/model integration evidence, not device verification.
- Separate live grammar probe: **1 FAIL**, actual `PGRST202` missing `public.get_catalog_lessons`. This remains BLOCKED and is not hidden by vocabulary success. No migration applied.
- `git diff --check`: PASS at source review checkpoint.

Owner subsequently explicitly requested all 19 expanded topic lessons. `expandedTopicPreview()` now loads `expanded_topic` through the same paginated real Data API and accepts its existing pending_review release only through this separate preview entry. Generic `load('expanded_topic')` still rejects it. All returned topic maps carry `catalog_preview=true`. IELTS-by-topic now shows these 19 topics, with a pending-review label; detail shows every word and available meaning/IPA/example/collocation. Official study remains gated, with no progress writes from this preview. Optional missing subtitles no longer crash or display null.

Actual latest checks: focused unit/UI/navigation run **18 PASS**; separate live expanded-topic read **1 PASS** (19 unique topic IDs, 7,298 unique word IDs, all words parsed into EduWord). The existing 860 published words remain available through their existing service; expanded CEFR is not activated. Test fixtures explicitly reuse bundled topics and are not real-Cloud evidence. First navigation test attempt failed because async paging had not settled; explicitly await fixture transport before mounting, then all 18 checks passed. Analyzer initially reported five const hints in the new test; const widget declaration repaired, final analyzer running.

The Cloud release remains pending_review, app_ready=false and expert_approved=false; no readiness metadata changed. This is labelled viewing access, not expert approval or phase acceptance. No Cloud write occurred.

Earlier asset-mode screen regression **2 PASS**; final `flutter analyze --no-pub` **No issues found (11.5s)**. `flutter build apk --debug --no-pub` **PASS** (53.1s), artifact `build/app/outputs/flutter-apk/app-debug.apk`. Device install/visual check not run. No Cloud write, deployment, provider request, Git commit/push or phase acceptance.

## Owner-requested app restart follow-up

Owner explicitly requested running the app again. `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk` returned **Success**. Restarted only `com.example.studydeck_ai`; `am start -W -n com.example.studydeck_ai/.MainActivity` returned **Status: ok / COLD / Complete**, TotalTime 6551ms. No app storage clearing/logout or Cloud administration. This verifies installation/launch, not visual acceptance of all 19 topics.
