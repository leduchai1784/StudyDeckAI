# Agent Tool Contract Alignment — Phase 4

**Kết luận:** cấu trúc **PASS 8/8**, đúng như fixture gốc (4 ACCEPTED, 4 REJECTED); hai công cụ chỉ ở đề xuất **1.1.0**. Kiểm tra runtime **BLOCKED_NOT_IMPLEMENTED**. Không có lần gọi tool, dữ liệu learner hoặc điểm thi nào được tạo từ việc kiểm tra này.

## Nguồn và phạm vi

- [Handover chính thức tại 95df488](https://github.com/leduchai1784/StudyDeckAI/blob/95df4885f54049ffdbb11f3247a286bcd20cf038/docs/dataset-integration/HANDOVER_TO_DOTS.md), [báo cáo compatibility](https://github.com/leduchai1784/StudyDeckAI/blob/95df4885f54049ffdbb11f3247a286bcd20cf038/docs/dataset-integration/AGENT_TOOL_COMPATIBILITY.md) và [contract-proposals](https://github.com/leduchai1784/StudyDeckAI/tree/95df4885f54049ffdbb11f3247a286bcd20cf038/docs/dataset-integration/contract-proposals). Bốn schema Agent và agent-fixtures.json đã xác thực; tệp thứ sáu trong thư mục, rag-semantic-fixtures.json, thuộc luồng RAG riêng.
- v1.0.0 giữ nguyên 9 biến thể ở call và result: get_user_profile, get_learning_progress, get_skill_mastery, get_due_reviews, search_lessons, recommend_lessons, retrieve_knowledge, create_study_plan, update_study_plan. Đối chiếu hai schema với baseline 0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951: không có diff. Payload v1 vẫn đóng. Không thêm hai tên mới vào v1, evaluator chính thức hay Agent runtime.
- Giữ 4 schema/8 fixture của Codex nguyên bytes dưới proposal; JSON schema IDs có /proposals/agent/, không dùng /v1/. Chủ dự án và Codex cần review/version negotiation trước khi công bố 1.1.0.

## Kết quả fixture thực chạy

| Fixture | Kỳ vọng = Quan sát | Chứng cứ |
|---|---|---|
| mastery-input | ACCEPTED | Một OBJECTIVE có external ID và as_of hợp lệ |
| mastery-owner-forgery | REJECTED | additionalProperties chặn user_id; entities rỗng cũng vi phạm minItems, kiểm riêng cả lý do owner |
| mastery-unknown-output | ACCEPTED | Không evidence: mastery=null, evidence_count=0, evidence_ids=[] |
| mastery-fabricated-no-evidence | REJECTED | Khi evidence_count=0, ràng buộc if/then buộc result.items[0].mastery là null |
| assessment-input | ACCEPTED | Assessment ID, limit trong 1–100 và cursor null |
| assessment-owner-forgery | REJECTED | additionalProperties chặn user_id |
| assessment-unavailable | ACCEPTED | Error DEPENDENCY_UNAVAILABLE chứ không trả điểm giả |
| assessment-key-leak | REJECTED | additionalProperties chặn correct_answer trong result |

Lệnh kiểm tra: `python validate_agent_proposals.py <proposal_dir> <dataset_root>/schemas/agent`. FormatChecker được bật để kiểm tra UUID/date-time, không chỉ check_schema. Python 3.12.16, jsonschema 4.26.0, referencing 0.37.0; thời gian vòng kiểm tra 0,0613 giây. Xem agent_proposal_validation.json cho verdict và SHA-256 theo bytes. Trên Windows chạy với `python -X utf8` sau khi cài dependencies của repo.

## Ranh giới cấu trúc và runtime

- **get_knowledge_mastery.** entities là danh sách 1–100 OBJECTIVE/KNOWLEDGE_TAG duy nhất theo JSON object, external ID có giới hạn/naming pattern; as_of là thời điểm. Schema output đóng, mastery trong 0–1 hoặc null; khi count bằng 0, IDs phải rỗng. Đối chiếu count với IDs thực trả, allowlist ID với request và typed persisted mapping, khớp as_of/item timestamps, method/version cho known state, provenance/độ tươi evidence là *invariant runtime*. Không dùng evidence của learner khác, synthetic profile hoặc score legacy chưa chứng thực để tính mastery. Không materialize mastery hoặc tiến độ trong lúc đọc.
- **get_assessment_results.** Input chỉ có assessment_ids, limit 1–100, cursor nullable. Mảng ID rỗng được JSON Schema chấp nhận; quy định phía server không cho phép trở thành truy vấn xuyên owner và phải chốt semantics (khuyến nghị invalid argument nếu không có chế độ owner-history được review riêng). Output chỉ chứa các trường công khai cho một attempt, gồm content version, score provenance, STUDYDECK_LOCAL và feedback status. Schema không thể xác minh session owner, trạng thái thực tế đã phát hành, cursor token, score<=total_points, requested-limit parity hoặc trusted scorer. Mặc dù enum feedback_status có PENDING/WITHHELD, không tiết lộ outcome/feedback chưa được cấp quyền; Codex chốt release-filter trước staging. Response không kèm answer keys, rubric riêng, transcript riêng hoặc raw answers. AI không tự chuyển điểm nội bộ sang IELTS band.
- **Auth / isolation.** Owner lấy từ session/JWT đã xác minh, không lấy từ caller; kiểm consent hiện hành cho data scope. Query/cache/cursor khóa theo owner, consent epoch, tool, version và scope/filter; ký cursor, khớp scope, hạn dùng, fail closed khi token bị sửa hoặc dùng khác chủ. Tuân thủ giới hạn timeout/payload và không ghi dữ liệu; log chỉ thông tin tối thiểu, không bản ghi nhạy cảm. Hai thao tác đọc một snapshot ổn định/idempotent; gọi lại không sinh attempt, plan hay mutation.
- **Typed errors riêng của proposal:** UNAUTHENTICATED, FORBIDDEN, CONSENT_REQUIRED, INVALID_ARGUMENT, NOT_FOUND, DEPENDENCY_UNAVAILABLE, VERSION_CONFLICT, RATE_LIMITED. Sanitized message, retryable có chủ đích; không đặt tokens, scorer-only info hoặc PII vào message dù schema text có thể nhận. Không phát sinh enum khác trong proposal.
- **Runtime negative cases để lại BLOCKED:** token/consent không hợp lệ hoặc bị thu hồi; A truy cập evidence/attempt của B; cursor bị sửa, hết hạn, khác scope/version hoặc dùng lại nơi khác; outcome pending/withheld hoặc item vượt limit; score bất khả/hai version không khớp; private rubric/answer key/raw answer lọt qua DTO/log/message; synthetic/legacy scoring không được nhận là evidence thật; lặp request không có side effects. Không suy ra các ca này PASS từ structural fixtures.

## Kịch bản phụ thuộc proposal

Hai specs có trạng thái DEFERRED, review DRAFT, chỉ offline/synthetic: `scenario.proposal.a1.first-meeting.unknown-knowledge` và `scenario.proposal.if.campus-registration.released-assessment`. ID lesson, profile và objective/assessment đến từ baseline. File proposal là test specification, không phải kết quả execution và không nằm trong v1 scenarios. Kịch bản pilot dùng 9 tool v1 được phép tiếp tục độc lập. Staging/production vẫn NO GO.
