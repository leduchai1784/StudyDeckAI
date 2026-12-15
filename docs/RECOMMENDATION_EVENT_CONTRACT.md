# Learning Event v1 — đề xuất hợp đồng REC-01

**Contract LOCAL_VERIFIED; pipeline production BLOCKED.** `events.py` là validator
và ledger mô phỏng in-memory cho test. Không ghi Cloud/local history, không tự
migrate hay sửa LearningService. Mọi event fixture là technical test rõ ràng.

## Audit call sites và schema

`rg -n 'logActivity\(' lib` chỉ trả khai báo `learning_service.dart:46`.
Service dùng captured UserLease và `_owner(userId)` để đối chiếu session, insert
activity_type/reference_id/duration_seconds, chặn isCorrect client; caller vẫn
phải truyền userId nhưng không được tự chọn owner. Chưa thấy end-to-end event ingest.

`supabase/migrations/20261212044447_studydeck_initial_schema.sql` khai báo enum
flashcard_review/quiz_attempt/ai_tutor_chat/document_qna/lesson_view. learning_logs
có id(UUID default),user_id,activity_type,reference_id,duration_seconds,is_correct,
created_at; không có event_id/recommendation_id/algorithm_version/session_id mới.
Migration assessment finalization cấp insert giới hạn và chặn correctness client;
đây là audit source migration, không chứng nhận schema Cloud hiện tại.

`grammar_lesson_detail_screen.dart::_completeLesson` gọi
`RoadmapProgressService.recordLessonCompleted` với duration khai báo lesson,
không phải thời gian elapsed được đo. FlashcardReviewScreen và DeckQuizScreen
gọi `FlashcardProgressService.updateCardAnswer`; lịch mastery là1/3/7 ngày nếu
nhớ, sai thì due ngay. Các ghi này ở UserScopedStorage, không phải đủ event pipeline.

| Sự kiện yêu cầu | Tình trạng hiện tại / trigger tích hợp đề xuất |
|---|---|
| recommendation_impression | NOT_AVAILABLE: chưa có online list/visible exposure; chỉ ghi khi item thực sự hiển thị, kèm vị trí |
| recommendation_clicked | NOT_AVAILABLE: chưa có hook với recommendation identity; click gắn cùng exposure |
| lesson_started | NOT_AVAILABLE cho contract canonical; lesson_view không tự coi là started |
| lesson_completed | PARTIAL: local grammar completion có call site; chưa có canonical deduplicated server event |
| exercise_answered | PARTIAL: có luồng trả lời/progress local; không có pipeline canonical, correctness cần trusted scorer |
| flashcard_reviewed | PARTIAL: updateCardAnswer có call sites; thiếu append-only review event, event_id và ownership integration |
| learning_session_completed | NOT_AVAILABLE: chưa có đo session canonical/tổng hợp có provenance |
| recommendation_feedback | NOT_AVAILABLE: chưa có explicit feedback hook; không coi không click là disliked |

## Envelope đề xuất

| Field | Nguồn / luật |
|---|---|
| schema_version | learning-event.v1 |
| user_id | Chỉ server/session authority; payload client có user_id bị từ chối |
| event_id | UUID tạo một lần tại thời điểm event; retry giữ nguyên |
| session_id | UUID phiên học, không phải OAuth/session token; không chứa token |
| content_id | ID hiện có; session_completed có thể null, các event khác bắt buộc có |
| event_type | Allowlist8 loại, không tự nhét vào enum cũ |
| timestamp | Event occurrence ISO8601 có timezone, lưu UTC; backend bổ sung received_at server và chính sách clock skew |
| duration_seconds | Nullable, nonnegative finite khi đã đo bằng elapsed clock; không dùng declared lesson minutes thay phép đo |
| result/result_source | Nullable; correctness/scored result chỉ trusted server_assessment, không lấy từ client |
| recommendation_id | UUID exposure/request đã lưu; bắt buộc cho3 recommendation events; server phải kiểm tra thuộc owner |
| algorithm_version | Bắt buộc nếu linked recommendation, khớp exposure được lưu |
| position | 1-based, bắt buộc impression |
| feedback | helpful/not_helpful/dismissed do người dùng chủ động chọn; không phải assessment score |

Exercise_answered canonical result chỉ phát sau trusted scoring; có thể có event
attempt-submitted riêng về sau nếu được duyệt, không tạo correctness trong client.
Flashcard self-rating không được gọi là correctness đã validated. Result null
và duration null là hợp lệ khi chưa có phép đo, không bù bằng0 như quan sát thật.
Future API cần thêm content_type/content_version/attempt_id/question_id và catalog
snapshot evidence khi thiết kế schema được duyệt; v1 simulator hiện giới hạn envelope
trên, không giả vờ đầy đủ authorization/reference validation.

## Ownership, retry và không ghi trùng

Capture owner+lease/generation trước thao tác; kiểm tra lease khi flush và sau
async; sign-out/account switch ngăn event cũ được gắn sang owner mới. Guest không
có session thì không gửi event cá nhân hóa; chỉ đồng bộ draft với consent/ownership
được nghiệm thu, không tự chuyển lịch sử guest sang account vừa login.

Server derive auth.uid(), kiểm tra consent, allowlisted event, catalog access,
recommendation ownership, scorer provenance. Durable dedup cần unique
(user_id,event_id) và transaction insert-if-absent; payload fingerprint bất đồng
phải trả conflict, không overwrite. Không chỉ dedup bằng timestamp hoặc content_id
vì hai lượt review hợp lệ có thể cùng content. Một recommendation impression cần
stable exposure ID + vị trí + item và policy visible debounce có version, tránh
widget rebuild sinh UUID mới. Hai event retry cùng payload giữ cùng UUID.

`EventLedger.accept` kiểm tra accepted/duplicate/conflict và hai owner tách key;
đây **không phải** bằng chứng concurrency/durable dedup/RLS/account switching thật.
Không dùng trusted_result=True từ request client; chỉ adapter scorer server được
phép cấp ngữ cảnh tin cậy đó. Validator không truy vấn reference access hoặc consent.

## Kế hoạch giao cho Backend/Learning Engine/Data Isolation

1. Thống nhất schema evolution non-destructive và mapping event types, không reuse
   enum cũ với nghĩa sai. Review API/RLS/ownership; xin owner quyền migration riêng.
2. Tạo transactional ingest và idempotency enforcement; server received_at,
   timestamp skew policy, attempt/exposure FK authorization. Không mở service-role
   vào client. Reuse services/repositories hiện hữu, không tạo event table trùng.
3. Flutter hooks ở các call sites đã xác minh; queue user-scoped có lease, consent,
   stable event IDs và measured duration. Session expired retry cùng owner;
   chuyển tài khoản không retag queue. Không event nào được suy từ UI demo.
4. Kiểm thử duplicate/concurrent retry, conflict, offline replay, logout/relogin,
   A→B queue, cross-user exposure/content deny, forged result, timestamps và
   crash-before-ack. Chạy thật trên scope được duyệt trước export canonical features.
5. Sau nghiệm thu mới aggregate history/weakness/SRS và tích hợp Recommendation.
   Trong lúc chờ, engine offline cold start tiếp tục dùng onboarding metadata.
