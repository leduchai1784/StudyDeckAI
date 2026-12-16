# IELTS / CEFR data entry — 2026-12-16

Owner requested data in the IELTS and CEFR vocabulary sections. Inspection found the paginated browser initialized the old `cefr` / `ieltsLegacy` collections, whereas the previously requested expanded datasets were available only through collection chips.

`VocabularyCatalogBrowser.initState` now selects `expandedCefr` for CEFR and `expandedTopic` for IELTS. Their chips appear first; old collections remain selectable. Existing paginated metadata loading and topic-detail loading are reused. This is a display/default selection change; no content import, Cloud write, RLS/consent change, approval promotion or new learning logic.

Expanded datasets remain labelled **Chờ duyệt nội dung · Chỉ xem trước**. Detail study/progress controls remain gated by the existing preview checks. CEFR-J attribution/source links are preserved. No C1/C2 coverage or linguistic approval inferred.

## Direct read evidence

Read-only public Data API probe on the existing project confirmed:

| Collection | Release | Lessons | First page | First topic words |
|---|---|---:|---:|---:|
| expanded_cefr | pending_review | 4 | 4 | 1,166 |
| expanded_topic | pending_review | 19 | 10 | 378 |

The first payload was read through its actual `content.payload.words` envelope. Orders returned 0–3 / 0–9. This verifies metadata and one nonempty real detail per expanded collection, **not** an exhaustive current count/linguistic audit of all words. Historical full-source evidence is in [catalog download report](CATALOG_DOWNLOAD_REPAIR.md). Probe is Git-ignored `scratch/probe_vocabulary_display.py`; it emits only catalog counts/shape, no credentials or learner data. Default sandbox network failed, the authorized escalated read succeeded. No mock fallback added.

## Verification handoff

Updated existing browser regressions to select legacy explicitly where intended and cover both expanded defaults, deferred detail fetch, preview study gating and stale-response discard after switching away. Scoped diff check PASS. No Flutter/formatter/build/device run by this peer; coordinating root executed the combined checks.

## Final coordinating-root evidence

- Combined nine-file run: **98 PASS / 1 FAIL**. Browser, vocabulary paging and expanded IELTS checks passed; the sole old expanded-CEFR fixture exhausted its fake-clock timeout while awaiting real HTTP/isolate work. Root repaired the fixture's initial event-loop wait; affected three-file rerun **20 PASS / 0 FAIL**, including CEFR and the pending-favorite regression. These are separate runs/revisions, not a single all-green nine-file run.
- Final navigation-label-only checks: **19 PASS**; whole analyzer **clean, 3.8s**. Formatter/diff/secret scan reported PASS/zero findings by root.
- Final debug APK build **PASS, 19.5s**, install-r **Success**, 304 library fingerprints unchanged during build. Artifact SHA256 `49265470346801607a45256a353d219c946aa3644739022491dc28707db78e7d`.
- This peer independently re-read browser SHA256 `A9811778FF23A33A6405C3537D28363B9FC8026D952B028041BA790EDA3190D7`, unchanged from handoff. Root's native inspection covered favorites/audio/help/empty history; it does **not** establish native expanded IELTS/CEFR traversal or full-word rendering acceptance. No duplicate checks or device actions performed here.

Favorites review found a separate pending-IELTS-Open study bypass and root fixed it before final build: the new favorites resolver reads raw CEFR/IELTS Legacy only and filters review status before model conversion, preserving unknown/pending IDs. This peer's bounded source rereview marked P1 resolved; see [navigation report](NAVIGATION_COMPLETION.md). Expanded vocabulary remains preview-only.

No Git publication, migration, provider call or new phase acceptance. Shared CURRENT_STATE/TASKS/CHANGELOG remain the coordinating root's ownership.
