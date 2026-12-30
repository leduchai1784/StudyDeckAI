# StudyDeck AI — Project Context

## Latest owner document history refinement — 2026-12-30

Persist completed private-document questions and answers in the existing
account-scoped, device-local Tutor history, including filename, timestamp and
the incomplete-answer flag. Restore them after app restart and expose them in
chat/history; history deletion applies to these exchanges too. File bytes,
unsent drafts and pending jobs remain process-only. Do not forward saved private
document text as ordinary chat context. Cloud/cross-device history is not part
of this request. See docs/DOCUMENT_CHAT_HISTORY.md for evidence and limits.

## Latest owner Tutor navigation refinement — 2026-12-30

File handling and ordinary/document questions should continue when leaving the
chat screen within the app. Restore pending status and completed result on
return without resending. Keep private documents in account-scoped process
memory, clear on account change/logout and retain explicit Stop behavior.
Process death/restart recovery is not established by this refinement.


## Latest owner document-send refinement — 2026-12-30

For DeepSeek document chat, pressing Send directly authorizes sending the selected
file and question. Show the destination in the composer; no second confirmation
dialog. Preserve authentication, account AI consent, quota and 5 MB validation.
This supersedes the earlier per-question confirmation dialog requirement.


## Latest owner startup refinement — 2026-12-18

Every cold launch returns to Welcome / Start, including a restored Google session.
Keep the session and server data. Explicit Start continues to the verified
account's survey or Home without another login when consent/session are valid.
This supersedes automatic direct routing on session restoration below.
See docs/NO_SESSION_RESTART.md for checks and limits.

## Latest owner flow refinement — no separate consent page, 2026-12-18

Remove standalone confirmation UI. Missing server consent returns to Welcome;
Start reuses the existing login bottom sheet for explicit confirmation. Retired
/consent links redirect to Welcome. No extra confirmation page or logout there.
Existing consent/version/session/server checks remain required.

## Latest UI refinement — 2026-12-18

Use spinner-only loading throughout the app: no loading cards or visible helper
copy. Survey questions have no per-question skip or introductory description;
whole-survey skip remains. This supersedes earlier per-question skip presentation
requirements while preserving historical server/data compatibility and the
final-save-only rule. See docs/LOADING_AND_SURVEY_SIMPLIFICATION.md.

## Latest owner update — Welcome after Google, 2026-12-18

Successful interactive Welcome login returns to Welcome with a success message.
Start then routes by verified account setup: incomplete to survey, completed or
skipped/verified learner to Home. Existing session restoration still routes
directly. See docs/WELCOME_AFTER_GOOGLE.md. No account-age heuristic.

## Latest owner update — final-save-only survey, 2026-12-18

Continue/skip-question keep answers in account-scoped process memory only.
The owner accepts that closing/restarting can lose unsaved answers. Persist once
on final survey completion, or record final skipped status when skipping the
survey. No logout action in survey UI. Final CTA is “Hoàn tất khảo sát”; the
survey does not generate a learning roadmap. This supersedes the per-step
server-draft requirement below. Historical server drafts remain intact.
See docs/ONBOARDING_ACTIONS_POLISH.md for the bounded change and actual checks.

## Owner update — Google-first optional onboarding, 2026-12-18

The latest owner request requires Google authentication before the four optional
survey questions. Authenticated drafts, skipped-question markers and final status
belong to the account on the server; device survey persistence remains removed.
Anonymous drafts must never be assigned automatically to a Google account.
Continue/skip saves progress; only confirmed final save establishes learning
settings. Existing verified learners enter Home; the entry check is optional.
This supersedes older guest-first and process-only authenticated draft rules.
After separate explicit owner approval, migration 20261218080311 was applied to
the existing StudyDeckAI Cloud project. Existing data hashes and RLS were verified.
See [implementation, test evidence and rollout](docs/GOOGLE_FIRST_OPTIONAL_ONBOARDING.md).

## Earlier owner update — survey storage, 2026-12-18

The owner explicitly removed device persistence for survey drafts. Keep unsent
survey answers in process memory only; clear them on sign-out or account switch.
Do not restore survey answers/results from SharedPreferences on app restart.
Remove obsolete survey preference keys without clearing SDK sessions, unrelated
settings or server profiles. Guest-to-authenticated submission may use the current
in-memory draft; saved account onboarding continues to load from its server row.
This supersedes older preserve-on-restart survey draft requirements below, not
authorization, consent, ownership or existing-account overwrite protections.
See [bounded change and verification](docs/SURVEY_SESSION_ONLY.md).

## 1. Product vision and status
**Graduation topic:** StudyDeck AI – Nền tảng học tiếng Anh cá nhân hóa ứng dụng AI Recommendation, RAG và AI Learning Agent.

Repository: https://github.com/leduchai1784/StudyDeckAI
Design/content reference: https://theieltsdictionary.com/

Goal: an adaptive English learning platform focused on IELTS and CEFR, not merely a flashcard app or chatbot. This document consolidates conversation requirements and proposed architecture. Repository, database, website CSS, licenses and deployed services have not been audited here. All schemas, algorithms, tokens and priorities below are target proposals unless verified in code. Preserve working implementation. Supabase Auth/PostgreSQL/Storage/pgvector is the intended direction; verify actual stack, including whether Flutter is used.

## 2. Navigation and responsibilities
| Tab | Core question | Main responsibilities |
|---|---|---|
| Trang chủ | Hôm nay học gì? | Daily tasks, continue learning, plan summary, due flashcards, recommendations, daily progress |
| Học tập | Có gì để học? | Browse/search/filter approved learning content, lessons, exercises, flashcards, assessments |
| AI | AI giúp tôi thế nào? | RAG Tutor, recommendation explanations, agent planning and adjustment |
| Cá nhân | Tôi tiến bộ ra sao? | Learner profile, goals, analytics, history, mistakes, bookmarks, settings |

Use a single shared implementation for each feature; shortcuts navigate to the same destination rather than duplicating logic. Preserve tab state where supported. Protect account routes.

## 3. Design system
Keep StudyDeck AI logo and actual primary purple/Indigo color. Take inspiration from TID's organization of learning content, not its proprietary assets or exact design. Proposed Modern Adaptive Learning Theme: minimal EdTech, flexible Bento grid, soft pastel cards, clear typography, restrained borders/shadows, mobile-first responsive layouts.

Fallback tokens (not extracted from TID): primary #5145E5, dark #3730A3, light #EEEBFF, background #F8F9FC, surface #FFFFFF, text #191936, secondary #6B7280, border #E5E7EB. Module accents: vocabulary #10B981, grammar #F59E0B, listening #3B82F6, reading #8B5CF6, writing #F97316, speaking #EC4899, AI #6366F1. Use accessible darker foregrounds on pastel backgrounds; WCAG AA contrast. Preserve actual brand tokens when available.

Typography: existing suitable font or Be Vietnam Pro/Inter (verify license and Vietnamese glyphs); display 32–36, headings 20–28, body 14–16, caption 12–13 logical units. Spacing 4/8/12/16/20/24/32/40/48; radius 8/12/16/20/24/28; button height 52–56; touch target >=44. Respect safe areas, text scaling, small screens, keyboard, dark mode if supported.

Centralize theme and reusable buttons, cards, module/skill/progress cards, inputs, search, filters, navigation, sheets, dialogs, skeletons and loading/error/empty states. If Flutter confirmed, use ThemeData, ColorScheme, TextTheme and ThemeExtension where appropriate. Do not change framework/state management without evidence.

## 4. Welcome, onboarding and auth

**Owner cancellation2026-12-16:** the subsequently proposed Google-first/optional-survey flow was withdrawn. Restore the immediately preceding survey/auth/entry-check implementation and retain removal of the obsolete draft-confirmation screen. Optional-flow code/migration was not deployed to Cloud. [Preserved previous implementation](docs/GUEST_DRAFT_CONTINUATION.md).
New user: Welcome → Bắt đầu ngay → guest survey → placement test if implemented → result → Lưu lộ trình và bắt đầu học → Google OAuth → consent/profile sync → Home.
Returning user: Welcome → Đã có tài khoản? Đăng nhập → OAuth → check profile/consent → Home or resume onboarding. Valid session bypasses Welcome after initialization.

Welcome: keep logo, headline and features AI Tutor, Flashcards, personalization; one primary full-width CTA, secondary inline login. Result: show actual survey outcomes, goals, time, priorities and preliminary plan if available. Distinguish self-assessment from validated test; never fabricate IELTS band. Explain account saves progress.

Shared auth sheet: contextual titles “Chào mừng trở lại!”, “Lưu lộ trình học tập”, “Đăng nhập lại”; Google CTA; loading, cancel, retry and error handling. OAuth can create new accounts even from login entry. Check actual server profile and versioned consent after auth; no repeated valid consent. Existing age declaration is 16 or guardian consent; legal/product validation pending, do not change arbitrarily. Real terms/privacy links required.

Guest draft: draft ID, schema version, current step, answers, assessment, optional proposed plan, timestamps/status. Save each step, recover after restart/kill/browser OAuth/cancel. Secure session via official SDK; no tokens in ordinary draft storage. Sync only to intended authenticated account, handle conflicts explicitly, do not overwrite established learner profile or reset progress. Use idempotent upserts/transaction or RPC as appropriate. Mark onboarding complete only after required writes succeed; clear draft after confirmed sync. Preserve draft on failure. Handle account switching and corrupt drafts.

Routing: initialization → loading; unauthenticated → welcome/resume guest flow; authenticated without consent → consent; incomplete profile → onboarding/resume; completed profile → Home; network/profile error → retry (not new user); expired session → reauth. Avoid redirect loops, duplicate listeners, duplicate navigation and back navigation into login after success.

## 5. Learning Hub and content model
Search and filter by IELTS, CEFR, topic, skill and difficulty. Continue lesson and bookmarks. Target catalog:
- Vocabulary: IELTS/CEFR/topic, word, meaning VI, definition EN, IPA, audio, examples, synonyms/antonyms, collocations, word family, bookmark/add to flashcards when data exists.
- Grammar: level/topic, theory, structure, examples, common mistakes, exercises, answers and explanations.
- Flashcards: existing/personal decks, new cards, due reviews, history, SRS.
- Pronunciation: IPA, sounds, stress, audio and practice (later if resources unavailable).
- Listening: licensed audio, transcript, questions, answers, explanations.
- Reading: passages, questions, answers, explanations.
- Writing: IELTS Task 1/2 prompts, samples and practice; AI feedback later.
- Speaking: IELTS Parts 1/2/3 topics and practice; AI feedback later.
- Assessments: vocabulary/grammar quizzes, placement and skill checks; full mock test later.

Proposed organization: course → unit → lesson → exercise; metadata supports CEFR A1–C2, IELTS skills and topics without implying direct IELTS/CEFR equivalence. Do not force all content types into an unsuitable hierarchy. Hide or clearly label unimplemented modules.

## 6. Content-first pipeline
User previously discussed existing raw content collected from TID. Audit actual files, counts, format, duplicates, missing fields, quality and source provenance. Public accessibility does not grant redistribution rights. Verify license/permission before packaging, publishing or RAG indexing. Quarantine unapproved data; prefer licensed or original reviewed material.

Pipeline: raw → validate → clean → normalize → deduplicate → classify → review → approved catalog → search/RAG index. Preserve stable IDs, source URL, license, review status, version, timestamps. Metadata proposal: content_id, type, title, level, skill, topic, difficulty, duration, prerequisites, source, license, review_status, version. Track import errors and make re-import idempotent. Do not bulk-generate unreviewed learning content. Content coverage report should identify gaps by level/skill and actual counts.

## 7. Learning Engine and personalization
Record learner profile (goal, level, study time, priority skills, interests), lesson progress, learning sessions, exercise attempts, mistakes, review history and mastery. Derive identity from authenticated session. Record content/session IDs, timestamps, duration, score/accuracy and mastery changes where meaningful. Define formulas, missing-data behavior and versioning. Mastery is not an IELTS band.

SRS: audit existing algorithm; consider SM-2 or FSRS based on data and complexity. Persist review events and next_review_at; handle due dates/time zones and repeated submissions. Use mistakes and weak skills to inform recommendations. Define daily plan completion, streak and progress consistently; do not fabricate statistics.

## 8. Home — Hôm nay học gì?
Greeting, current goal/plan summary, daily tasks with duration and progress, continue learning, due flashcards, recommendation reasons, streak. Show actual data, loading/error/empty states. Daily plan should select eligible approved content, prioritize due reviews/weak skills, fit available time and avoid duplicate tasks. Provide rule-based fallback clearly identified when AI unavailable. Do not fill Home with every catalog feature.

## 9. AI Recommendation (core thesis component)
Inputs: learner goal, CEFR/IELTS target, available time, history, mastery, mistakes, due cards, approved content metadata. Cold start uses survey and level/goal matching. Start with documented rule-based baseline, then content-based ranking; hybrid/collaborative only if sufficient data. Pipeline: retrieve candidates → eligibility/prerequisite filters → scoring → ranking/diversity → reason. Output real content IDs, score, reason, duration, timestamp, algorithm version. Integrate Home, related lessons and Agent. Evaluate against relevance labels using Precision@K, Recall@K, NDCG@K, Hit Rate and coverage; compare baseline and proposed method. No fabricated metrics.

## 10. RAG AI Tutor (core thesis component)
Approved content → chunking with metadata → embeddings → vector retrieval (pgvector if appropriate) → optional rerank → context construction → LLM → grounded answer with real source links. Support vocabulary/grammar, mistake and answer explanations, lesson-related questions. Filter by level/skill/type where useful. Track embedding model/version, document version and index freshness. Handle insufficient retrieval honestly; do not invent citations. Protect against prompt injection in retrieved documents and user-data leakage. Evaluate Hit Rate, MRR, Recall@K, context precision/recall, faithfulness, answer relevance, citation accuracy, latency and cost as feasible.

## 11. AI Learning Agent (core thesis component)
Agent is not just chat: intent → planning → tool selection → execution → observation → validation → response. Suggested typed tools (adapt to actual services): get_learner_profile, get_learning_goal, get_learning_history, get_skill_mastery, get_mistake_history, get_due_flashcards, search_learning_content, recommend_lessons, get_current_learning_plan, generate_daily_plan, propose_learning_plan_update, update_learning_plan, evaluate_progress, generate_learning_report.

Example: “Hôm nay tôi chỉ có 15 phút” → read profile, goals, due cards and weak skills → retrieve real lessons → generate plan within 15 minutes → show proposal → save after confirmation. Validate IDs, durations, prerequisites and ownership; bound tool calls/timeouts/retries; log runs safely. No unrestricted SQL, cross-user access or destructive changes. Evaluate task success, tool selection/execution, constraint satisfaction, consistency, hallucination, latency and cost.

## 12. AI Learning Center UI
Hero entry to Tutor chat with history, suggested prompts and citations; Agent card for planning/adjustment; recommendation card with reasons and actual lessons; learning insights grounded in history. Advanced optional tools: Grammar Checker, Writing Feedback, Speaking Feedback, Flashcard/Quiz Generator. Reuse RAG/Agent services rather than duplicating LLM integrations. Label estimated feedback, not official scores.

## 13. Profile & Analytics
Account avatar/name/email; learner level, goal, preferences, study time and priorities; edit goals with explicit plan update. Analytics: time, completed lessons, accuracy, words learned, due/reviewed cards, streak, mastery by skill, weekly/monthly activity, plan progress. Show no-data state when insufficient evidence. History, mistake notebook (question, wrong/correct answer, category, attempts, explanation, retry), bookmarks, personal decks, assessments and achievements. Settings: account, reminders, theme/language, audio, privacy, terms, help, logout and account deletion request. Do not promise unsupported features.

## 14. Backend and security
Target Supabase Auth, PostgreSQL, Storage, pgvector; server-side AI calls with authenticated authorization. Audit existing schema before migrations. Conceptual entities (not mandatory table names): profiles/consents; courses/units/lessons/content/exercises/topics/sources; learner_profiles/goals/assessments/mastery; sessions/progress/attempts/mistakes/decks/reviews; plans/daily_tasks/recommendations; documents/chunks/embeddings/chat/agent_runs/tool_logs; learning_events/evaluation_results. Avoid duplicate tables. Use FKs, unique constraints, indexes, pagination, transactional writes and idempotency. RLS for user-owned rows; test cross-user denial. Public catalog access only for approved content. Keep privileged keys server-side, validate inputs, rate-limit AI, sanitize logs, protect OAuth redirects and sessions. No production migration/deploy without approval.

## 15. Roadmap and scope
| Phase | Deliverable |
|---|---|
| 0 | Audit source, data, security and tests |
| 1 | Documentation, AGENTS.md, gap analysis and backlog |
| 2 | Global theme/shared UI |
| 3 | Auth/onboarding and draft sync |
| 4 | Database foundation/RLS |
| 5 | Approved content pipeline/catalog |
| 6 | Learning Hub |
| 7 | Learning Engine/SRS |
| 8 | Profile/mastery/analytics |
| 9 | Recommendation baseline and ranking |
| 10 | Home/daily learning |
| 11 | RAG Tutor |
| 12 | Learning Agent |
| 13 | AI Center integration |
| 14 | Evaluation, regression and performance |
| 15 | Deployment readiness and thesis documentation |

Adjust based on actual dependencies; verify and reuse completed features. MVP prioritizes auth, content (vocabulary/grammar plus feasible reading/listening), exercises, SRS, profile/progress, recommendation, daily plan, RAG and Agent. Advanced writing/speaking scoring, full mock tests, voice conversation and extensive gamification are later scope. Do not let UI polish delay content/AI evaluation.

## 16. Testing and acceptance
Unit/component/integration/API/database/RLS tests as applicable. Verify new/returning users, cancellation, restart, session restore/expiry, consent, network failure, idempotent sync, account switching, cross-user denial, no redirect loops, small screens and accessibility. Verify catalog filters, real lesson completion, review scheduling, mastery updates, daily plan constraints, no fabricated citations, agent authorization and confirmation. Build versioned golden datasets for recommendation, retrieval/generation and agent tasks; target at least 50 representative cases overall initially, expand by subsystem and document sampling/rubrics. Record expected/actual outputs, failures, metrics, model/algorithm versions and limitations. Separate mocks from live verification. Report actual commands and pass/fail/skipped counts.

## 17. First Codex task
Read AGENTS.md and this file. Audit actual repository without changing application code. Create/update CURRENT_STATE.md, GAP_ANALYSIS.md, ROADMAP.md and TASKS.md in docs. Include evidence paths, implemented/partial/mock/missing/broken/unverified status, content licensing/readiness, database/auth status, dependencies, risks, priorities and acceptance criteria. Report blockers and proposed next phase, then wait for approval. Maintain docs after each subsequent phase. Never overwrite existing user work or deploy automatically.

## 18. Open decisions
Actual stack/schema and working features; content inventory and reuse rights; age/consent legal requirements; embedding/LLM provider and budget; SRS and mastery algorithms; evaluation dataset size and relevance labels; deployment configuration; final scope and timeline. Resolve through audit and owner approval, not assumptions.

## 19. Owner Git checkpoint workflow — reaffirmed 2026-12-18
After every completed, coherent work batch that changes tracked project files, automatically review the exact diff, run relevant checks and the secret scan, then commit and push before reporting completion. This is standing owner authorization; do not ask again for routine commit/push. Use the current task branch, including `main` when it is already the current owner-used branch; do not merge branches under this authorization.

Coordinate a stable snapshot and exclusive Git/index access with active peer writers before staging. Include only reviewed completed work; preserve and exclude unfinished peer work, private data/backups/credentials, local agent metadata, logs and build artifacts. Report branch, commit hash, actual push result and verification limits. If checks, coordination, credentials, network or remote divergence block a checkpoint, report the concrete blocker and pending files instead of claiming it was pushed. Read-only/no-change tasks do not require empty commits.

This permission does not authorize force-push, history rewriting, destructive cleanup, deployments or Cloud changes. The local ignored `AGENTS.md` carries the same standing rule; it must not revert to requiring repeated approval for routine checkpoints. See `docs/GIT_CHECKPOINT_20261216_MVP.md` for the initial historical checkpoint.
