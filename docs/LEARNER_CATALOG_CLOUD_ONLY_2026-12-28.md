# Learner catalog source boundary (2026-12-28)

Production catalog routes use existing Supabase data only. Failure/empty is not permission to serve an unrelated authored sample. No database changes; do not infer that a missing source or assessment is now playable.

| Catalog | Retired local lesson entry | Existing path retained |
|---|---|---|
| Reading | 6-question original, 40-question original, 15 typed original | ReadingCatalogService public Supabase catalog, existing server-gated assessment |
| Listening | Two independent 40-question originals | ListeningService fetchTests/fetch parts, same verified source/audio gates |
| Grammar | Separate local authored substitute for ungraded sections; sample cluster and all local asset fallback removed | CloudLearningCatalog namespace grammar; existing server-gated scoring |
| Dictation | Three original five-sentence sets | ListeningService fetchDictationExercises; exact existing sentence and audio paths |
| Speaking | Three-question starter, four-card mock Roulette, local Shadowing library | SpeakingService and SpeakingForecastRepository Part 1/2/3 |
| Writing | Seven locally authored chart prompts | WritingCatalogRepository prompts, WritingTranslationRepository Cloud namespace |
| Vocabulary | Older packaged catalog compatibility mode cannot override Cloud on release | CloudLearningCatalog CEFR/IELTS, exact audio for remote word, learner's private deck contents |
| IPA | No authored lesson substitute identified in active screen | ListeningService current source category and questions; bundled TTS clips require exact source fingerprint |

Local historical receipts and existing personal card values are retained. Immutable lesson definitions used to interpret historical receipts may remain in source; they are not new catalog entries. Archived component widget tests explicitly supply fixture data in debug widget tests; production constructors supply none and release cannot opt in. Entry Check placement assessment is separate from learner catalog; its existing local questions/audio are not changed by this catalog retirement.

Legacy Reading mock hub, WritingTranslationScreen mock list, and DictationArchiveRepository are archive/reference code, not current production catalog routes. Retire any shared deep-link path that could launch these; see coordinated routing changes.

Integration owner verified live Supabase metadata at 19:49 ICT: 9 catalog courses including CEFR 6, IELTS legacy 15/open 19, grammar 31, writing prompts 9, translation 51, speaking 112, expanded IELTS topic 19/CEFR 4; Reading 12 catalog tests (all categories), Listening 42 published, Dictation 220, IPA 43. These are source row counts, not validated playback, assessment or answer-key completeness. The source widget regression itself uses fixtures. No replacement Cambridge answer keys, transcripts, provider, or source rights were invented. No learner records or remote rows are modified.
