# Schema compatibility matrix

Repository evidence only. Historical Cloud metadata is a separate snapshot, not current runtime certification. All four migrations were read. The 41 rows below correspond one-to-one to the supplied CSV. Numbers are CSV row ordinals, not new task IDs.

| Row | Entity / field | Current target / evidence | Decision | Integration action |
|---|---|---|---|---|
| 1 | Course / course_id | `public.courses.id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:31](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L31) | TRANSFORM | stable external alias to UUID; no execution |
| 2 | Course / title | `public.courses.title`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:31](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L31) | REUSE | none for display |
| 3 | Course / description | `public.courses.description`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:31](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L31) | REUSE | none for display |
| 4 | Level / level_id | `public.courses.level`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:31](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L31) | ADD_TABLE | normalize Level |
| 5 | Unit / unit_id | `-.-`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:520](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L520) | ADD_TABLE | normalized Unit with level FK |
| 6 | Lesson Outline / lesson_id | `public.lessons.id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:42](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L42) | TRANSFORM | external stable key map |
| 7 | Lesson Outline / course_id | `public.lessons.course_id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:42](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L42) | TRANSFORM | resolve within course hierarchy |
| 8 | Lesson Outline / unit_id | `public.lessons.-`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:42](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L42) | ADD_COLUMN | unit linkage after schema review |
| 9 | Lesson Outline / sequence | `public.lessons.order_index`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:42](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L42) | TRANSFORM | derive stable course order or design unit-local order |
| 10 | Lesson Outline / title_en / title_vi | `public.lessons.title`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:42](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L42) | TRANSFORM | localized projection or later bilingual column |
| 11 | Lesson Content / content_blocks | `public.lessons.content`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:42](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L42) | TRANSFORM | published body adapter after review |
| 12 | Objective / objective_id | `-.-`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:520](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L520) | ADD_TABLE | objective and link tables |
| 13 | Graph / from_id / to_id | `-.-`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:520](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L520) | ADD_TABLE | typed edges with DAG checks |
| 14 | Knowledge Tag / tag_id | `-.-`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:520](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L520) | ADD_TABLE | controlled tag registry |
| 15 | Vocabulary / vocabulary_id | `public.vocabulary.id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:53](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L53) | TRANSFORM | stable sense-to-UUID mapping |
| 16 | Vocabulary / lemma | `public.vocabulary.term`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:53](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L53) | REUSE | normalize search separately |
| 17 | Vocabulary / definition_en / vi | `public.vocabulary.meaning`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:53](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L53) | TRANSFORM | bilingual sense adapter |
| 18 | Vocabulary / part_of_speech | `public.vocabulary.part_of_speech` (corrected target); [supabase/migrations/20261212044447_studydeck_initial_schema.sql:62](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L62) | TRANSFORM | Correct Dots mapping: use existing vocabulary.part_of_speech TEXT; vocabulary.type is word/grammar, not POS. No new POS column needed. |
| 19 | Vocabulary / source_references / license | `public.vocabulary.source`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:53](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L53) | ADD_TABLE | record/field-level provenance and review |
| 20 | Vocabulary / legacy_id | `public.eduwords.id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:475](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L475) | TRANSFORM | preserve existing integer alias |
| 21 | Vocabulary / cefr_level | `public.eduwords.level`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:475](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L475) | REUSE | valid CEFR values only |
| 22 | Grammar / grammar_id | `public.vocabulary.id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:53](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L53) | TRANSFORM | richer grammar adapter |
| 23 | Assessment / assessment_id | `public.quizzes.id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:94](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L94) | TRANSFORM | stable UUID map; blueprint/readiness gate |
| 24 | Assessment / lesson_id | `public.quizzes.lesson_id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:94](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L94) | TRANSFORM | resolve canonical UUID |
| 25 | Question / question_id | `public.questions.id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:104](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L104) | TRANSFORM | stable UUID mapping |
| 26 | Question / question_type | `public.questions.question_type`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:104](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L104) | TRANSFORM | explicit format mapping; add types later if required |
| 27 | Question / private_answer_key | `public.questions.correct_answer`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:104](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L104) | SECURITY_BLOCKER | Move real keys to unexposed scorer store; remove raw-table client access before placement integration. |
| 28 | Reading / passage | `public.reading_passages.content_html`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:387](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L387) | TRANSFORM | sanitize content and maintain stable IDs |
| 29 | Reading / question format | `public.reading_questions.question_type`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:399](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L399) | TRANSFORM | typed code mapping |
| 30 | Listening / transcript | `public.listening_sections.full_transcript`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:214](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L214) | TRANSFORM | timed segment adapter; text flattening loses boundaries |
| 31 | Listening / audio_asset | `public.listening_sections.audio_url`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:214](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L214) | TRANSFORM | rights, MIME, checksum and availability map |
| 32 | Speaking / prompt | `public.speaking_questions.question_text`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:440](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L440) | TRANSFORM | approved prompt set mapper |
| 33 | Speaking / rubric_id | `public.speaking_practice_records.fluency_score / lexical_score / grammar_score / pronunciation_score`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:452](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L452) | ADD_TABLE | rubric catalog separate from attempts |
| 34 | Writing / rubric_id | `public.writing_submissions.score / feedback`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:191](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L191) | ADD_TABLE | writing prompt and rubric catalog |
| 35 | RAG Document / document_id | `public.documents.id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:141](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L141) | CONFLICT | separate shared curriculum corpus |
| 36 | RAG Chunk / chunk_id | `public.document_chunks.id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:154](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L154) | TRANSFORM | shared corpus adapter, explicit model review |
| 37 | Recommendation / lesson_id | `public.recommendations.-`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:178](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L178) | ADD_COLUMN | explicit lesson reference later |
| 38 | Mastery / objective_id / score | `public.learning_logs.reference_id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:166](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L166) | ADD_TABLE | objective evidence tables proposed |
| 39 | Agent / scenario_id / expected calls | `-.-`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:520](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L520) | ADD_TABLE | optional staging-only fixtures store |
| 40 | Learner / user_id | `public.users.id`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:16](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L16) | REUSE | isolated synthetic namespace; never create auth fixture |
| 41 | Live database / current production compatibility | `-.-`; [supabase/migrations/20261212044447_studydeck_initial_schema.sql:520](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L520) | BLOCKED | Verify staging parts with Codex, no migrations now |

Primary classifications: ADD_COLUMN=2, ADD_TABLE=10, BLOCKED=1, CONFLICT=1, REUSE=5, SECURITY_BLOCKER=1, TRANSFORM=21. Multiple secondary actions may apply; these counts do not mean full entity compatibility.

All REUSE rows reuse a field only: governance, identity, review and eligibility still require adapters. Learner UUID field reuse never permits importing synthetic profiles into auth.users. Column types, PK/FK/uniques/indexes are defined in the cited initial migration; pending governance columns and policies are in [supabase/migrations/20261212161000_approved_catalog_access.sql:1](../../supabase/migrations/20261212161000_approved_catalog_access.sql#L1).

## Complete schema inventory

68 schemas include payload variants, catalogs and common contracts; schema count is not a count of tables or authored learning entities. Required fields/enums/types/$refs are retained in [machine inventory](evidence/schema-inventory.json). Existing app model comparisons are in [Flutter review](FLUTTER_MODEL_COMPATIBILITY.md).

| Schema | App/database disposition | Dataset evidence |
|---|---|---|
| `activities/learning_activity.schema.json` | TRANSFORM / ADD_TABLE: typed activity payloads absent from DB | [schemas/activities/learning_activity.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/activities/learning_activity.schema.json#L1) |
| `agent/agent_scenario.schema.json` | ADD_TABLE / BLOCKED: contract only; no runtime tools/plans | [schemas/agent/agent_scenario.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/agent/agent_scenario.schema.json#L1) |
| `agent/agent_tool_call.schema.json` | ADD_TABLE / BLOCKED: contract only; no runtime tools/plans | [schemas/agent/agent_tool_call.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/agent/agent_tool_call.schema.json#L1) |
| `agent/agent_tool_result.schema.json` | ADD_TABLE / BLOCKED: contract only; no runtime tools/plans | [schemas/agent/agent_tool_result.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/agent/agent_tool_result.schema.json#L1) |
| `agent/learning_rule.schema.json` | ADD_TABLE / BLOCKED: contract only; no runtime tools/plans | [schemas/agent/learning_rule.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/agent/learning_rule.schema.json#L1) |
| `agent/study_plan.schema.json` | ADD_TABLE / BLOCKED: contract only; no runtime tools/plans | [schemas/agent/study_plan.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/agent/study_plan.schema.json#L1) |
| `agent/study_plan_task.schema.json` | ADD_TABLE / BLOCKED: contract only; no runtime tools/plans | [schemas/agent/study_plan_task.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/agent/study_plan_task.schema.json#L1) |
| `assessment/answer_key_private.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/answer_key_private.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/answer_key_private.schema.json#L1) |
| `assessment/assessment.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/assessment.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/assessment.schema.json#L1) |
| `assessment/payload_error_correction.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/payload_error_correction.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/payload_error_correction.schema.json#L1) |
| `assessment/payload_fill_in_the_blank.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/payload_fill_in_the_blank.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/payload_fill_in_the_blank.schema.json#L1) |
| `assessment/payload_matching.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/payload_matching.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/payload_matching.schema.json#L1) |
| `assessment/payload_multiple_choice.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/payload_multiple_choice.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/payload_multiple_choice.schema.json#L1) |
| `assessment/payload_pronunciation.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/payload_pronunciation.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/payload_pronunciation.schema.json#L1) |
| `assessment/payload_sentence_ordering.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/payload_sentence_ordering.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/payload_sentence_ordering.schema.json#L1) |
| `assessment/payload_speaking.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/payload_speaking.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/payload_speaking.schema.json#L1) |
| `assessment/payload_true_false.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/payload_true_false.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/payload_true_false.schema.json#L1) |
| `assessment/payload_writing.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/payload_writing.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/payload_writing.schema.json#L1) |
| `assessment/question_public.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/question_public.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/question_public.schema.json#L1) |
| `assessment/rubric.schema.json` | SECURITY_BLOCKER / TRANSFORM: public/scorer split, typed formats, rubrics | [schemas/assessment/rubric.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/assessment/rubric.schema.json#L1) |
| `common/asset.schema.json` | TRANSFORM: metadata/asset gates absent from current DTOs | [schemas/common/asset.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/common/asset.schema.json#L1) |
| `common/metadata.schema.json` | TRANSFORM: metadata/asset gates absent from current DTOs | [schemas/common/metadata.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/common/metadata.schema.json#L1) |
| `curriculum/assessment_blueprint.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/assessment_blueprint.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/assessment_blueprint.schema.json#L1) |
| `curriculum/assessment_blueprint_catalog.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/assessment_blueprint_catalog.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/assessment_blueprint_catalog.schema.json#L1) |
| `curriculum/baseline_activity.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/baseline_activity.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/baseline_activity.schema.json#L1) |
| `curriculum/course.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/course.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/course.schema.json#L1) |
| `curriculum/course_catalog.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/course_catalog.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/course_catalog.schema.json#L1) |
| `curriculum/graph_edge.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/graph_edge.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/graph_edge.schema.json#L1) |
| `curriculum/graph_node.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/graph_node.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/graph_node.schema.json#L1) |
| `curriculum/knowledge_tag.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/knowledge_tag.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/knowledge_tag.schema.json#L1) |
| `curriculum/knowledge_tag_catalog.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/knowledge_tag_catalog.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/knowledge_tag_catalog.schema.json#L1) |
| `curriculum/learning_graph.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/learning_graph.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/learning_graph.schema.json#L1) |
| `curriculum/learning_objective.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/learning_objective.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/learning_objective.schema.json#L1) |
| `curriculum/learning_objective_catalog.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/learning_objective_catalog.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/learning_objective_catalog.schema.json#L1) |
| `curriculum/lesson_content.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/lesson_content.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/lesson_content.schema.json#L1) |
| `curriculum/lesson_outline.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/lesson_outline.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/lesson_outline.schema.json#L1) |
| `curriculum/lesson_outline_catalog.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/lesson_outline_catalog.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/lesson_outline_catalog.schema.json#L1) |
| `curriculum/level.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/level.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/level.schema.json#L1) |
| `curriculum/level_catalog.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/level_catalog.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/level_catalog.schema.json#L1) |
| `curriculum/prerequisites.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/prerequisites.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/prerequisites.schema.json#L1) |
| `curriculum/unit.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/unit.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/unit.schema.json#L1) |
| `curriculum/unit_catalog.schema.json` | TRANSFORM / ADD_TABLE: hierarchy, objectives and graph; outline is not content | [schemas/curriculum/unit_catalog.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/curriculum/unit_catalog.schema.json#L1) |
| `evaluation/agent_eval_case.schema.json` | ADD_TABLE or offline files: no evaluator/golden acceptance | [schemas/evaluation/agent_eval_case.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/evaluation/agent_eval_case.schema.json#L1) |
| `evaluation/rag_eval_case.schema.json` | ADD_TABLE or offline files: no evaluator/golden acceptance | [schemas/evaluation/rag_eval_case.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/evaluation/rag_eval_case.schema.json#L1) |
| `evaluation/recommendation_eval_case.schema.json` | ADD_TABLE or offline files: no evaluator/golden acceptance | [schemas/evaluation/recommendation_eval_case.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/evaluation/recommendation_eval_case.schema.json#L1) |
| `governance/attribution.schema.json` | ADD_TABLE / TRANSFORM: provenance/release/review import controls | [schemas/governance/attribution.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/governance/attribution.schema.json#L1) |
| `governance/content_license.schema.json` | ADD_TABLE / TRANSFORM: provenance/release/review import controls | [schemas/governance/content_license.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/governance/content_license.schema.json#L1) |
| `governance/content_review.schema.json` | ADD_TABLE / TRANSFORM: provenance/release/review import controls | [schemas/governance/content_review.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/governance/content_review.schema.json#L1) |
| `governance/content_source.schema.json` | ADD_TABLE / TRANSFORM: provenance/release/review import controls | [schemas/governance/content_source.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/governance/content_source.schema.json#L1) |
| `governance/content_version.schema.json` | ADD_TABLE / TRANSFORM: provenance/release/review import controls | [schemas/governance/content_version.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/governance/content_version.schema.json#L1) |
| `governance/dataset_manifest.schema.json` | ADD_TABLE / TRANSFORM: provenance/release/review import controls | [schemas/governance/dataset_manifest.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/governance/dataset_manifest.schema.json#L1) |
| `governance/source_reference.schema.json` | ADD_TABLE / TRANSFORM: provenance/release/review import controls | [schemas/governance/source_reference.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/governance/source_reference.schema.json#L1) |
| `grammar/grammar_concept.schema.json` | TRANSFORM: GrammarLessonModel/theory/subtopics are different wire shapes | [schemas/grammar/grammar_concept.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/grammar/grammar_concept.schema.json#L1) |
| `rag/citation.schema.json` | CONFLICT / ADD_TABLE: shared corpus separate from private documents | [schemas/rag/citation.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/rag/citation.schema.json#L1) |
| `rag/knowledge_chunk.schema.json` | CONFLICT / ADD_TABLE: shared corpus separate from private documents | [schemas/rag/knowledge_chunk.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/rag/knowledge_chunk.schema.json#L1) |
| `rag/knowledge_document.schema.json` | CONFLICT / ADD_TABLE: shared corpus separate from private documents | [schemas/rag/knowledge_document.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/rag/knowledge_document.schema.json#L1) |
| `rag/tutor_request.schema.json` | CONFLICT / ADD_TABLE: shared corpus separate from private documents | [schemas/rag/tutor_request.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/rag/tutor_request.schema.json#L1) |
| `rag/tutor_response.schema.json` | CONFLICT / ADD_TABLE: shared corpus separate from private documents | [schemas/rag/tutor_response.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/rag/tutor_response.schema.json#L1) |
| `recommendation/interaction_event.schema.json` | TRANSFORM / ADD_TABLE: features/events/ranking not implemented | [schemas/recommendation/interaction_event.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/recommendation/interaction_event.schema.json#L1) |
| `recommendation/lesson_features.schema.json` | TRANSFORM / ADD_TABLE: features/events/ranking not implemented | [schemas/recommendation/lesson_features.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/recommendation/lesson_features.schema.json#L1) |
| `recommendation/recommendation_request.schema.json` | TRANSFORM / ADD_TABLE: features/events/ranking not implemented | [schemas/recommendation/recommendation_request.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/recommendation/recommendation_request.schema.json#L1) |
| `recommendation/recommendation_result.schema.json` | TRANSFORM / ADD_TABLE: features/events/ranking not implemented | [schemas/recommendation/recommendation_result.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/recommendation/recommendation_result.schema.json#L1) |
| `recommendation/user_features.schema.json` | TRANSFORM / ADD_TABLE: features/events/ranking not implemented | [schemas/recommendation/user_features.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/recommendation/user_features.schema.json#L1) |
| `skills/listening.schema.json` | TRANSFORM / ADD_TABLE: skill-specific authoring and safe delivery projection | [schemas/skills/listening.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/skills/listening.schema.json#L1) |
| `skills/reading.schema.json` | TRANSFORM / ADD_TABLE: skill-specific authoring and safe delivery projection | [schemas/skills/reading.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/skills/reading.schema.json#L1) |
| `skills/speaking.schema.json` | TRANSFORM / ADD_TABLE: skill-specific authoring and safe delivery projection | [schemas/skills/speaking.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/skills/speaking.schema.json#L1) |
| `skills/writing.schema.json` | TRANSFORM / ADD_TABLE: skill-specific authoring and safe delivery projection | [schemas/skills/writing.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/skills/writing.schema.json#L1) |
| `vocabulary/vocabulary_sense.schema.json` | TRANSFORM: sense identity/bilingual provenance versus flat vocabulary/EduWord | [schemas/vocabulary/vocabulary_sense.schema.json:1](../../scratch/worktrees/dataset/studydeck-data/schemas/vocabulary/vocabulary_sense.schema.json#L1) |

## PostgreSQL source field verification

Exact CREATE TABLE definitions, source lines, FK references and index statements for all 33 local tables are in [repository inventory](evidence/repository-db-inventory.json). Dynamic RLS/grant loops and pending ALTERs must be read in the cited migrations; this inventory does not pretend to expand policies or certify Cloud.

| CSV row | Existing field declaration(s), or missing target |
|---|---|
| 1 | `id uuid not null default gen_random_uuid()` |
| 2 | `title text not null` |
| 3 | `description text` |
| 4 | `level text` |
| 5 | No direct field/table exists; see proposed typed relation or BLOCKED disposition above. |
| 6 | `id uuid not null default gen_random_uuid()` |
| 7 | `course_id uuid not null` |
| 8 | No direct field/table exists; see proposed typed relation or BLOCKED disposition above. |
| 9 | `order_index integer` |
| 10 | `title text not null` |
| 11 | `content text` |
| 12 | No direct field/table exists; see proposed typed relation or BLOCKED disposition above. |
| 13 | No direct field/table exists; see proposed typed relation or BLOCKED disposition above. |
| 14 | No direct field/table exists; see proposed typed relation or BLOCKED disposition above. |
| 15 | `id uuid not null default gen_random_uuid()` |
| 16 | `term text not null` |
| 17 | `meaning text not null` |
| 18 | `part_of_speech text` |
| 19 | `source public.vocab_source default 'system'` |
| 20 | `id integer primary key` |
| 21 | `level text not null check (level in ('A1', 'A2', 'B1', 'B2', 'C1', 'C2'))` |
| 22 | `id uuid not null default gen_random_uuid()` |
| 23 | `id uuid not null default gen_random_uuid()` |
| 24 | `lesson_id uuid` |
| 25 | `id uuid not null default gen_random_uuid()` |
| 26 | `question_type public.quiz_type_enum default 'multiple_choice'` |
| 27 | `correct_answer text not null` |
| 28 | `content_html TEXT NOT NULL,               -- Toàn bộ nội dung bài đọc chuẩn HTML` |
| 29 | `question_type TEXT NOT NULL,              -- 'tfng', 'fill-blank', 'matching-heading', 'multiple-choice'` |
| 30 | `full_transcript text` |
| 31 | `audio_url text` |
| 32 | `question_text TEXT NOT NULL,              -- e.g. 'In what conditions would you use a computer?'` |
| 33 | `fluency_score NUMERIC(3, 1),              -- Tiêu chí Fluency & Coherence` ; `lexical_score NUMERIC(3, 1),              -- Tiêu chí Lexical Resource` ; `grammar_score NUMERIC(3, 1),              -- Tiêu chí Grammatical Range & Accuracy` ; `pronunciation_score NUMERIC(3, 1),        -- Tiêu chí Pronunciation` |
| 34 | `score double precision` ; `feedback text` |
| 35 | `id uuid not null default gen_random_uuid()` |
| 36 | `id uuid not null default gen_random_uuid()` |
| 37 | No direct field/table exists; see proposed typed relation or BLOCKED disposition above. |
| 38 | `reference_id uuid` |
| 39 | No direct field/table exists; see proposed typed relation or BLOCKED disposition above. |
| 40 | `id uuid not null` |
| 41 | No direct field/table exists; see proposed typed relation or BLOCKED disposition above. |
