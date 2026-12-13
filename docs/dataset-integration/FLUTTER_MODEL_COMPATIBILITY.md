# Flutter compatibility

Dataset JSON is not current Supabase-row JSON. Keep DTO → validated adapter → domain/repository → safe UI contracts. Existing model constructors should not become permissive coercion sinks. No production model changed.

| Requested model | Actual implementation / decision |
|---|---|
| CourseModel | [lib/models/course.dart:1](../../lib/models/course.dart#L1); String id/title, scalar level, nullable DateTime. Dataset course_id/hierarchy/metadata require adapter |
| UnitModel / LevelModel | No standalone UnitModel/LevelModel found in inspected lib; add typed DTO/domain later, not now |
| LessonModel | [lib/models/lesson.dart:1](../../lib/models/lesson.dart#L1); course_id/title/order_index/content String?, no unit/blocks/readiness; TRANSFORM |
| VocabularyModel / EduWord | [lib/models/vocabulary.dart:1](../../lib/models/vocabulary.dart#L1), [lib/models/edu_word.dart:1](../../lib/models/edu_word.dart#L1); UUID flat record vs int local ID/ACF fallback; cannot coerce external ID to 0 or absent level to A1 |
| GrammarModel | Actual GrammarLessonModel/GrammarQuestion/theory/subtopics at [lib/features/grammar/models/grammar_lesson_model.dart:1](../../lib/features/grammar/models/grammar_lesson_model.dart#L1); richer concept schema differs |
| FlashcardModel | [lib/models/flashcard.dart:1](../../lib/models/flashcard.dart#L1); private deck UUID/SRS dates; adapt references, preserve state |
| AssessmentModel | No unified AssessmentModel found; QuizModel/QuestionModel/QuizResultModel exist. QuestionModel requires correct_answer; unsafe for public placement DTO |
| UserProgressModel | Actual UserDeckProgress/CardLearningStat/QuizSession at [lib/models/user_deck_progress.dart:1](../../lib/models/user_deck_progress.dart#L1); no canonical lesson/objective mastery; percentages and 0–1 ratios differ |
| RecommendationModel | [lib/models/recommendation.dart:1](../../lib/models/recommendation.dart#L1); optional vocab/text/retention vs real ranked lesson candidates; new response DTO needed |
| StudyPlanModel | No plan model/repository implementation found; versioned typed contract proposed |
| RAG models | [lib/models/document.dart:1](../../lib/models/document.dart#L1), [lib/models/document_chunk.dart:1](../../lib/models/document_chunk.dart#L1); private uploads, nullable List<double> embedding; not shared corpus/citation response |
| Learner onboarding | [lib/models/learner_onboarding.dart:1](../../lib/models/learner_onboarding.dart#L1); typed checks around stored map; identity must remain server/session checked |

Required/optional/nullability/enums/nested variants for all 68 schemas: [inventory](evidence/schema-inventory.json). Do not flatten oneOf payloads into dynamic options. Distinguish absent optional vs explicit null; validate enum exactly with controlled version adapter. CEFR accepts A1–C2 or nullable where schema allows, IELTS numeric band parse via num.toDouble, Foundation as track level. Integer estimated_minutes vs float difficulty/mastery and PostgreSQL numeric wire representation need explicit parsing. IDs are opaque strings except approved legacy int mapping. UTC RFC3339 timestamps must have zone, local calendar dates remain Date-only, IANA timezone separate. Unknown schema major rejected; additive optional fields allowed only by version contract.

Offline Dart [model_probe.dart](model_probe.dart) exercises raw Course/Lesson/PublicQuestion rejection (expected adapter requirement) and existing null/date roundtrip; see [evidence](evidence/flutter-model-probe.json). These tests do not certify missing adapters. flutter analyze and 171 unit/widget regressions pass on current source. Full schema→DTO→DB→Flutter roundtrip and hash parity remain BLOCKED/SKIPPED until adapters and authorized integration environment exist.
