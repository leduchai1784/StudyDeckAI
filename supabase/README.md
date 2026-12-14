# Supabase

## Current login repair — 2026-12-13

Final real-device-scope outcome on Pixel 7 Pro emulator: owner survey saved, Cloud completion/consent counts both 1; private screens/Home and reopening app to Home verified. This single-account path does not certify the full auth/RLS matrix.

Owner approved and CLI applied `20261212150900_learner_onboarding.sql` and `20261212160000_learner_profile_integrity.sql` only to StudyDeckAI `sxrbxlsuuqidjrpgzxwb`. Catalog migration remains pending. The actual Google session now recovers into authenticated survey with consent saved; no app-source change or RLS bypass. Fresh counts/grants/backup/verification limits: [repair report](../docs/AUTH_LOGIN_REPAIR.md). Earlier staging-only and three-pending statements below are historical, not current rollout status. Do not replay applied files or automatically apply remaining catalog migration.

## Phase 5.1B — cloud staging first

Owner explicitly chose separate Supabase cloud staging and prohibited production
migrations in this session. No staging ref is confirmed; the older StudyDeck
project is not authorized staging. Production metadata/counts and backup listings
were inspected read-only; no usable restore point/restore drill is verified.
Follow the [cloud staging report](../docs/PHASE5_1_STAGING_REPORT.md) for project
setup, independent migration review, catalog/consent impact and environment
status, and the [production gate](../docs/PRODUCTION_MIGRATION_CHECKLIST.md) for
future approval conditions. Never infer staging from a cached CLI link or use
production for write acceptance. New local SQL consent/catalog tests remain
PostgreSQL WASM fixtures, not real Google OAuth/JWT acceptance.

## Phase 5.1 — verified production blocker (2026-12-13)

Read-only live SQL and CLI migration list confirm project `sxrbxlsuuqidjrpgzxwb`
(production) has only initial migration `20261212044447`. `learner_onboarding`
and onboarding/consent/profile-sync RPCs are absent, not merely stale in the API
cache. The three later migrations are PENDING. Dry-run with `--skip-vault`
lists exactly those three; no migration, vault update, seed or role file applied.
Local SQL clean/upgrade/RLS regressions pass. The initial migration is unchanged.

The concrete target/backup/risk/approval/validation/recovery plan is maintained in
[Phase 5.1 report](../docs/PHASE5_1_REPORT.md); read-only metadata query is
[phase5_1_readonly_audit.sql](tests/phase5_1_readonly_audit.sql). Do not run this
metadata audit as a normal anonymous app user; it is an administrative read-only
inspection. Real-user API acceptance uses
[verify_auth_backend.py](../tool/verify_auth_backend.py), with staging-only opt-in
writes and two externally supplied JWTs. Production apply remains separately
unapproved; never reset/repair history or manually create a duplicate table.

## Phase 3 — Migration guide hiện hành (12/12/2026)

Đây là tài liệu migration/recovery chuẩn; không tạo thêm docs/MIGRATION_GUIDE trùng chức năng. Schema hiện trạng tại [Database Schema](../StudyDeckAI_Database_Schema.md), auth/session/manual OAuth tại [AUTHENTICATION_FLOW](../docs/AUTHENTICATION_FLOW.md). PROJECT_CONTEXT ở gốc.

| Version | Mục đích / dependency | Local PostgreSQL WASM | Supabase live |
|---|---|---|---|
| 20261212044447 | Initial schema, 32 bảng; database sạch | PASS và khớp metadata 266 cột/type/nullability với live | Đã applied theo migration history read-only |
| 20261212150900 | learner_onboarding + consent/complete RPC; phụ thuộc initial | PASS clean/upgrade + regressions cũ | Chưa applied |
| 20261212160000 | Profile integrity/nullable target fields/strict idempotency/sync RPC; phụ thuộc onboarding | PASS clean/upgrade, data preservation, invalid dependency fail/rollback | Chưa applied |
| 20261212161000 | Catalog review_status + restrictive approved-only policies; phụ thuộc initial, sau profile theo convention | PASS anon/A/B và parent visibility | Chưa applied |

Hai migration mới được tạo bằng Supabase CLI 3.6.0 `migration new` rồi resequence file chưa applied: đồng hồ CLI tạo timestamp sớm hơn onboarding pending 15:09, nên version mới đặt sau dependency. Không sửa version/nội dung migration initial đã applied hoặc rewrite history. Onboarding pending có từ trước được giữ nguyên, lỗi/contract bổ sung ở migration tiếp theo.

### Kiểm chứng local an toàn, tái chạy được

Docker Desktop daemon chưa chạy được dù đã kiểm tra ngoài sandbox. Không tự khởi động dịch vụ cloud. Runner dưới dùng PostgreSQL WASM dùng thử riêng, không nhận remote URL/password/key:

```powershell
npm.cmd install --prefix scratch/phase3-db --no-save @electric-sql/pglite@0.6.3 @electric-sql/pglite-pgvector@0.1.3
node tool/test_database.mjs
```

Runner tạo engine in-memory sạch rồi một engine upgrade khác, đăng ký vector extension thật, bootstrap auth/users/roles/claims fixtures. Chạy toàn bộ migrations theo timestamp, đối chiếu live metadata snapshot, kiểm tra thiếu dependency rollback; so dữ liệu 32 bảng trước/sau upgrade; chạy [onboarding SQL tests](tests/learner_onboarding.sql) và [Phase 3 SQL tests](tests/phase3.sql). Các seed/demo chỉ dùng làm test fixtures trong engine này; không nạp lên remote. Kết quả tại [database_test_results.json](../docs/database_test_results.json), ghi phiên bản thực tế PGlite/pgvector/PostgreSQL và từng nhóm kiểm tra.

Không coi PostgreSQL WASM là full Supabase stack: auth.uid/JWT là fixtures; chưa có GoTrue/PostgREST/Storage hoặc nhiều connection để đánh giá races/load. Các test RPC CAS/row locking không thay thế kiểm thử concurrency staging. Không chạy các fixture SQL chứa auth.users trên production.

### Staging rollout cần owner duyệt riêng

1. Chốt project staging tách production, snapshot schema/data và migration history; backup/recovery có người chịu trách nhiệm. Không dùng project live hiện tại để làm test.
2. Kiểm tra metadata/constraints/grants so với [snapshot read-only](../docs/database_catalog_20261212.json) và [effective grants](../docs/database_grants_20261212.json). Initial migration chỉ dành database sạch, không chạy lại trên 32 bảng đang có.
3. Nếu có learner_onboarding ngoài migration history, dừng đối chiếu thay vì tạo bảng trùng hoặc sửa history. Với dữ liệu onboarding đã có, kiểm tra các row completed có đủ draft ID, answers và minutes; sửa dữ liệu chỉ sau quyết định owner, không tự xóa.
4. Review từng pending migration theo thứ tự bảng trên. Mỗi file dùng transaction; validate dependencies trước. Chỉ apply sau phê duyệt môi trường và tác động; phiên này không apply remote.
5. **Tác động catalog:** mọi row hiện có có review_status=pending sau migration. Không tự duyệt hàng loạt. Backend chỉ trả content đã được reviewer chấp thuận; cần kế hoạch review trước rollout để tránh catalog rỗng ngoài ý muốn. Assets local chưa có governance tương đương vẫn thuộc CONTENT-01.
6. Tạo hai tài khoản nghiệm thu qua Google OAuth; kiểm tra owner access, pending/approved, forged owner/role, storage unavailable, consent/draft/CAS và retry qua API thật. Không log/copy JWT, refresh token hoặc secret vào báo cáo.
7. Chỉ phát hành client tương ứng sau khi schema/RPC trên staging đạt. Production migration và rollout vẫn cần phê duyệt riêng; không có lệnh db push/reset tự động trong repo cho phase này.

CLI v3 có thay đổi command/default-target; dùng `supabase --help` và help của command trên CLI đã pin để chuẩn bị một kế hoạch triển khai cụ thể. Lệnh db push --remote/skip-vault trong hướng dẫn cũ đã bỏ khỏi luồng được hỗ trợ; không đoán cờ theo phiên bản cũ.

### Validation sau apply trong môi trường đã được duyệt

```sql
select to_regclass('public.learner_onboarding');
select column_name, data_type, is_nullable from information_schema.columns
where table_schema='public' and table_name='learner_onboarding' order by ordinal_position;
select policyname, roles, cmd, qual, with_check from pg_policies
where schemaname='public' and tablename='learner_onboarding';
select has_column_privilege('authenticated','public.users','role','UPDATE'); -- false
select has_function_privilege('anon','public.sync_learner_profile()','EXECUTE'); -- false
select proname, prosecdef, proconfig from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and proname in ('accept_learner_consent','complete_learner_onboarding','sync_learner_profile');
```

RPC definer cần identity check, search_path rỗng, grants hạn chế; public helpers không dùng metadata role để authorize. [Supabase RLS reference](https://supabase.com/docs/guides/database/postgres/row-level-security). Storage hiện không bucket/policy app: giữ unavailable, không tạo public bucket để vượt lỗi.

### Recovery và bảo toàn dữ liệu

- File lỗi trong transaction: rollback toàn file; không ghi migration applied nếu chưa commit. Runner có test dependency missing và failed profile transaction.
- Sau commit: dùng forward fix, giữ các cột/status/answers và snapshot dữ liệu; không DROP/TRUNCATE, không reset remote, không xóa bảng chưa dùng. Không tự khôi phục grants rộng hoặc tắt RLS để cứu UI.
- Client cũ dùng best-effort profile upsert có thể không tương thích grants audit timestamp mới; phải kiểm thử khi rollback app. Không hứa rollback app là đủ; giữ profile editing unavailable cho tới khi forward fix an toàn.
- Không chạy lại migration đã applied để “đồng bộ”; đối chiếu history/schema và tạo additive file sau review. Danh sách migration applied trong phiên này trên remote: **không có**.

## Tài liệu nền và học liệu demo

Project đích là `sxrbxlsuuqidjrpgzxwb`. `config.toml` dùng tên `studydeckai` cho môi trường CLI local.

Khi bật GitHub Integration trong Supabase Dashboard, chọn repo `leduchai1784/StudyDeckAI` và đặt **Working directory** là `.` vì `supabase/` nằm ở gốc repo. Tích hợp đọc cấu hình và migration đã được đưa lên GitHub. [Tài liệu Supabase GitHub Integration](https://supabase.com/docs/guides/deployment/branching/github-integration)

Đặt migration đã kiểm tra trong `migrations/`. Đã bỏ script cấp quyền rộng/tắt RLS và các script dựng schema Reading/Speaking cũ. Chỉ dùng migrations có phiên bản để dựng schema; không chạy seed legacy ở gốc repo.

Xem [thứ tự dựng bảng cho project mới](../KE_HOACH_BANG_SUPABASE_MOI.md) để biết nhóm nào đã được app sử dụng.

## Schema và dữ liệu mẫu

Migration [studydeck_initial_schema.sql](migrations/20261212044447_studydeck_initial_schema.sql) dành cho database mới. Migration tạo 32 bảng nghiệp vụ và bật RLS cho tất cả bảng.

| Nhóm | Bảng |
| --- | --- |
| Hồ sơ và khóa học | `users`, `courses`, `lessons`, `vocabulary`, `eduwords` |
| Flashcard và quiz | `decks`, `flashcards`, `quizzes`, `questions`, `quiz_results`, `quiz_answers` |
| Listening, Dictation và IPA | `listening_tests`, `listening_sections`, `listening_questions`, `listening_results`, `dictation_exercises`, `dictation_sentences`, `dictation_submissions`, `ipa_categories`, `ipa_questions` |
| Reading, Speaking và Writing | `reading_tests`, `reading_passages`, `reading_questions`, `reading_results`, `speaking_topics`, `speaking_questions`, `speaking_practice_records`, `writing_submissions` |
| Tài liệu và cá nhân hóa | `documents`, `document_chunks`, `learning_logs`, `recommendations` |

`public.users.id` tham chiếu `auth.users.id`. Bảng tiến độ tham chiếu hồ sơ và học liệu tương ứng. `learning_logs.reference_id` có thể trỏ đến nhiều loại đối tượng và được diễn giải theo `activity_type`.

Học liệu công khai dành cho luyện tập có sẵn đáp án và lời giải. Các bản ghi cá nhân chỉ hiển thị cho chủ sở hữu. Điểm quiz, kết quả chấm Writing/Speaking, đoạn tài liệu và đề xuất do server ghi. Điểm tự báo cáo ở Reading, Listening và Dictation dùng để theo dõi luyện tập, không dùng làm điểm đánh giá có xác thực.

Khi nối chức năng tải tài liệu, `documents.file_path` là đường dẫn đối tượng bắt đầu bằng UUID của chủ sở hữu. Cần cấu hình bucket riêng tư và policy Storage trước khi cho app tải file hoặc cho worker RAG đọc file.

[seed học liệu](seed.sql) và [seed tài khoản thử](seed_demo_account.sql) là demo fixtures; chỉ dùng trên môi trường thử tách biệt sau review. Không coi điểm/feedback mẫu trong seed là kết quả production hoặc bằng chứng AI hoạt động. File PDF/embedding chưa có pipeline thực tế. Hướng dẫn rollout/recovery hiện hành ở đầu tài liệu; không áp dụng production từ các file SQL legacy ở gốc.
