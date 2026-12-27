# StudyDeck original Grammar self-practice v1

This is a separate, newly authored practice set, not a release of the existing
reference question banks and not an official IELTS/CEFR level assessment. All
question IDs use `studydeck-original-` prefixes. The existing exact server
scoring eligibility, keys, reviews and Nouns history remain unchanged.

## Scope and source audit

At main `7d502634c43c9c5ef982d43bdbc15d113cf08f68`, existing
`assets/data/grammar_lessons.json` is blob
`ae79256777c67cbebd95fbf59533b9d0bdf5b38d`. Read-only metadata audit:
31 lessons / 168 sections / 7,246 unique question IDs. The remaining 30
lessons / 162 sections hold 6,906 records. Within each lesson, exact prompts
normalized for whitespace/case + sorted options yielded 5,094 distinct sets
and 1,812 repeats (many mixed reviews), zero conflicting indexed answers for
those exact repeats, zero duplicate option strings per item, and no missing or
out-of-domain indexed keys or empty rationales. This is a **structural audit**,
not independent linguistic validation of thousands of source items. No
production database stage/activation or publication review was performed.

## Original replacement practice

The local, independent bank covers every exact pending lesson / section pair:
139 individual sections with two original questions and immediate explanatory
review (278 distinct question prompts); 23 mixed-review sections deliberately
revisit the same lesson's individual questions, preserving their original
identities. The mixed review is not a second unique question corpus. There is
no original alternative for the already-scored Nouns sections.

Each original prompt includes three explicit options, one intended key, and
Vietnamese grammar explanation. The bank is authored from general English
grammar concepts and the existing topic names, not copied from the reference
questions or a third-party source. The `GrammarOriginalPractice.lessonSections`
manifest maps only known IDs; `totalFor` defines exact current original
denominators. Cross-lesson or unknown section lookups fail closed.

Entry: Học tập → Ngữ pháp → lesson → Bài tập → selected section → when the
existing exact assessment is unavailable, “Luyện riêng StudyDeck”.
The original practice has a distinct screen, progress, answer selection,
submission (including explicit blanks), summary and review, and no source
attempt RPC. On-device history belongs to the current user only; guest
practice does not persist. The SHA-256 section snapshot includes question
identity, wording, options, exact key and rationale; receipt parsing rejects
changed snapshots. A replay preserves original answers and date, and a retry
after a storage failure writes only the same receipt. The original local
receipt is not a server Grammar score, completion certificate, official test
band, or evidence of source mastery. No data is written to Supabase.

## Release evidence

Run exact-source tests:
```
flutter analyze --no-pub
flutter test test/features/grammar_original_practice_test.dart
flutter test test/features/grammar_exercise_flow_test.dart
```

The tests assert all exact manifest pairs, 278 unique individual prompts,
23 mixed scopes, full/blank results across all 162 sections, receipt
validation/replay and owner isolation, route entry while source scoring is
unavailable and preservation of existing gated behavior, plus 320/390 dp
light/dark with large text. These are app fixture tests, not actual learner
sessions. Separate review and release decisions remain required for the
6,906 reference questions; their private scoring gates are not bypassed.
