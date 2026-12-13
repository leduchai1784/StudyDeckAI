# 41-row remediation status

Existing CSV order retained; not new roadmap task IDs. See [original matrix](SCHEMA_COMPATIBILITY_MATRIX.md) for source line evidence and actual field types.

| Row | Entity / field | Phase 3.6 disposition |
|---|---|---|
| 1 | Course / course_id | Original disposition retained; typed course/lesson/vocabulary/EduWord bridge supports relevant aliases only; no learner import |
| 2 | Course / title | UNCHANGED REUSE; original adapter/migration requirement deferred, no bulk schema expansion |
| 3 | Course / description | UNCHANGED REUSE; original adapter/migration requirement deferred, no bulk schema expansion |
| 4 | Level / level_id | UNCHANGED ADD_TABLE; original adapter/migration requirement deferred, no bulk schema expansion |
| 5 | Unit / unit_id | UNCHANGED ADD_TABLE; original adapter/migration requirement deferred, no bulk schema expansion |
| 6 | Lesson Outline / lesson_id | Original disposition retained; typed course/lesson/vocabulary/EduWord bridge supports relevant aliases only; no learner import |
| 7 | Lesson Outline / course_id | Original disposition retained; typed course/lesson/vocabulary/EduWord bridge supports relevant aliases only; no learner import |
| 8 | Lesson Outline / unit_id | UNCHANGED ADD_COLUMN; original adapter/migration requirement deferred, no bulk schema expansion |
| 9 | Lesson Outline / sequence | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 10 | Lesson Outline / title_en / title_vi | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 11 | Lesson Content / content_blocks | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 12 | Objective / objective_id | UNCHANGED ADD_TABLE; original adapter/migration requirement deferred, no bulk schema expansion |
| 13 | Graph / from_id / to_id | UNCHANGED ADD_TABLE; original adapter/migration requirement deferred, no bulk schema expansion |
| 14 | Knowledge Tag / tag_id | UNCHANGED ADD_TABLE; original adapter/migration requirement deferred, no bulk schema expansion |
| 15 | Vocabulary / vocabulary_id | Original disposition retained; typed course/lesson/vocabulary/EduWord bridge supports relevant aliases only; no learner import |
| 16 | Vocabulary / lemma | UNCHANGED REUSE; original adapter/migration requirement deferred, no bulk schema expansion |
| 17 | Vocabulary / definition_en / vi | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 18 | Vocabulary / part_of_speech | Corrected target vocabulary.part_of_speech TEXT; no duplicate column |
| 19 | Vocabulary / source_references / license | UNCHANGED ADD_TABLE; original adapter/migration requirement deferred, no bulk schema expansion |
| 20 | Vocabulary / legacy_id | Original disposition retained; typed course/lesson/vocabulary/EduWord bridge supports relevant aliases only; no learner import |
| 21 | Vocabulary / cefr_level | UNCHANGED REUSE; original adapter/migration requirement deferred, no bulk schema expansion |
| 22 | Grammar / grammar_id | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 23 | Assessment / assessment_id | Original disposition retained; typed course/lesson/vocabulary/EduWord bridge supports relevant aliases only; no learner import |
| 24 | Assessment / lesson_id | Original disposition retained; typed course/lesson/vocabulary/EduWord bridge supports relevant aliases only; no learner import |
| 25 | Question / question_id | Original disposition retained; typed course/lesson/vocabulary/EduWord bridge supports relevant aliases only; no learner import |
| 26 | Question / question_type | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 27 | Question / private_answer_key | LOCAL_VERIFIED mitigation; deployment/runtime BLOCKED (private scoring boundary) |
| 28 | Reading / passage | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 29 | Reading / question format | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 30 | Listening / transcript | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 31 | Listening / audio_asset | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 32 | Speaking / prompt | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 33 | Speaking / rubric_id | UNCHANGED ADD_TABLE; original adapter/migration requirement deferred, no bulk schema expansion |
| 34 | Writing / rubric_id | UNCHANGED ADD_TABLE; original adapter/migration requirement deferred, no bulk schema expansion |
| 35 | RAG Document / document_id | DESIGN_RESOLVED shared/private split; shared corpus implementation deferred |
| 36 | RAG Chunk / chunk_id | UNCHANGED TRANSFORM; original adapter/migration requirement deferred, no bulk schema expansion |
| 37 | Recommendation / lesson_id | UNCHANGED ADD_COLUMN; original adapter/migration requirement deferred, no bulk schema expansion |
| 38 | Mastery / objective_id / score | UNCHANGED ADD_TABLE; original adapter/migration requirement deferred, no bulk schema expansion |
| 39 | Agent / scenario_id / expected calls | UNCHANGED ADD_TABLE; original adapter/migration requirement deferred, no bulk schema expansion |
| 40 | Learner / user_id | Original disposition retained; typed course/lesson/vocabulary/EduWord bridge supports relevant aliases only; no learner import |
| 41 | Live database / current production compatibility | BLOCKED runtime; no authorized staging/current Cloud compatibility certification |
