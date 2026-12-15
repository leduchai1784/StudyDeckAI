# REC-01 — bàn giao trạng thái và changelog riêng

## Vocabulary Cleaning Phase B — 2026-12-15

**IMPLEMENTED / LOCAL_VERIFIED bounded cleaning; semantic/expert acceptance
PARTIAL; không production activation/Phase 6 DONE.** Xem kết quả mới ở
[VOCABULARY_DATA_QUALITY_REPORT.md](VOCABULARY_DATA_QUALITY_REPORT.md).

Đã đọc Cloud READ ONLY:10 courses/267 lessons/15960 vocabulary; vocabulary
khớp hoàn toàn audit candidate qua bindings. Pipeline Python tái sử dụng QA;
candidate thực cải thiện19 rows:16 Legacy bổ sung EN definition/IPA/POS/example,
3 volunteer sửa example noun/verb, giữ bản dịch cũ trong provenance và clear3
example_vi lỗi thời. 284 Legacy tiếp tục review;0 nghĩa VI tự sinh. 142 field
patches,19 vocabulary+11 lessons, exact before-images, forward/rollback SQL có
approval hash guard; chưa chạy Cloud. Run cuối scratch/vocabulary-quality/phase-b-20261215-v4.

Canonical sidecar bao phủ2923 exact-six-field/4938 term groups;4717 nhóm nhiều
record/5068 repeated mappings, giữ UUID/topic/progress; chưa curator-confirmed
hoặc bật engine suppression. Policy eligibility đề xuất dựa trên engine hiện
hữu, không tự gán approved/app_ready/expert/access. 1088 word UUID/535 sense
groups đủ đề cử kỹ thuật,551 UUID P0;0 production Recommendation units. Owner
review CSV,560-source checks,300 Legacy donor suggestions và existing-lesson
review packages có sẵn; duration/prerequisites vẫn unknown.

Checks:22 Python cleaning tests +40 Recommendation regression tests PASS; full-data forward/inverse/idempotency/roundtrip
PASS;8 generated-SQL PGlite regression groups PASS (real affected before-images,
fixture columns; không chứng nhận Cloud RLS/triggers/recovery). Không Dart/app/
provider/Cloud write/commit/push/deploy. Shared summaries vẫn Builder-owned;
đây là handoff current state/tasks/changelog riêng, không tuyên bố peer đã nhận.
Task tiếp: owner/curator duyệt patch cụ thể và subset P0; linguistic/rights/unit
metadata approval tách khỏi patch approval. Chưa cấp quyền apply Cloud.

Phần QA bên dưới là lịch sử before, không phải kết quả Phase B mới nhất.

## Vocabulary QA follow-up — 2026-12-15

Owner yêu cầu kiểm tra và tiếp tục QA, không cập nhật Supabase. Đã audit local
đủ15.960 records (snapshot lịch sử), tạo candidate/before-after/dry-run/rollback
và manual queues,9 tests PASS. Thiếu nghĩaVI14.385/IPA2.565/definitionEN2.566/
exampleEN2.565;4.938 nhóm term trùng,6.532 repeated occurrences.0 safe automatic
changes, không tự dịch/merge/delete/approve. QA ngữ nghĩa còn PARTIAL; official
Recommendation eligible vẫn0. [Báo cáo](VOCABULARY_DATA_QUALITY_REPORT.md).

2026-12-15: owner cho phép REC-01 offline/local song song, giữ nguyên thứ tự
nghiệm thu chính thức. Bổ sung yêu cầu 24 synthetic profiles, rubric 0–3 và phiếu
blind sau khi owner xác nhận chưa có reviewer. Không chờ reviewer để xây engine.

**REC-01 offline: IMPLEMENTED / LOCAL_VERIFIED; chất lượng đánh giá PARTIAL/BLOCKED
thiếu nhãn đã rà soát; online BLOCKED dependencies; Phase 10 không DONE.**

Đã thêm `offline_recommendation/`: ba phương pháp, versioned weights, eligibility,
encoding/cosine, hybrid score, missing/cold start, deterministic Top-K, duplicate
suppression, evidence-based explanations, CLI, snapshot/profile adapters,
evaluation, 24 synthetic profiles, 12 technical content fixtures, 94 real metadata
items, phiếu 2.256 cặp trống nhãn, report JSON thực và 40 tests PASS.

Bổ sung readiness owner yêu cầu: normalization891 record nguồn và aggregate audit
15.099 expanded pending; provenance/cleaning-handoff có hash;21 logical vocabulary
views20–30 từ và168 subtopic proposals chưa gán thời lượng; eligibility bổ sung
app_ready/expert_approved/access_allowed;8 event contracts và ledger mô phỏng
dedup/account isolation. Adapter onboarding bốn câu hiện tại map goal/priority/time,
giữ level chưa calibrated là unknown và không suy priority thành weakness.
Bảng READY/PARTIAL/BLOCKED/NOT_AVAILABLE và handoff ngoài
phạm vi ở [readiness](RECOMMENDATION_READINESS_MVP.md),
[events](RECOMMENDATION_EVENT_CONTRACT.md). Chưa có pipeline server thực.

Tài liệu: [thiết kế/audit/thesis/integration](RECOMMENDATION_DESIGN.md),
[kết quả và giới hạn](RECOMMENDATION_EVALUATION.md).

Handoff đề xuất cho sole writer của CURRENT_STATE/TASKS/CHANGELOG: gắn các tài liệu
này vào REC-01 Phase 10, ghi đúng trạng thái ở trên; không sửa trạng thái chính thức
các phase khác hoặc overwrite thay đổi đang làm. Phiên này không viết ba file
shared vì `.agents/coordination/README.md` giao quyền duy nhất cho Builder;
identity Herdr kế thừa bị stale, không đoán/điều khiển pane khác để giành quyền.
Đây là bản cập nhật current state/tasks/changelog riêng để peer có thể merge an toàn.

Giữ các bước tiếp theo trong cùng REC-01: curator xác nhận eligibility metadata;
nhãn độc lập 0–3 khi có người thật; chạy quality metrics trên cùng eligible pool.
Online chỉ sau nghiệm thu content approval, identity/consent/RLS/progress/events.
Không sửa UI/Auth/Database, không network/provider/Gemini/FastAPI/training,
Cloud mutation, commit/push/deploy hoặc đổi ID/activate pending trong phiên này.
