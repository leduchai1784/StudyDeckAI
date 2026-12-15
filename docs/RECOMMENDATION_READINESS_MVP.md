# REC-01 — Data readiness MVP

Cập nhật QA tiếp theo: đã audit local đầy đủ15.960 vocabulary, tạo cleaned
candidate/dry-run/review queues; chưa có semantic corrections được duyệt hoặc
Cloud update. Xem [VOCABULARY_DATA_QUALITY_REPORT.md](VOCABULARY_DATA_QUALITY_REPORT.md).
Các ghi chú chưa có artifact cleaning bên dưới mô tả thời điểm audit REC ban đầu;
blocker expert approval và Recommendation eligibility vẫn còn.

2026-12-15. Bổ sung theo chỉ thị owner; độc lập với tài liệu readiness lịch sử.
READY nghĩa là sẵn sàng **trong phạm vi ghi ở hàng**, không có nghĩa nghiệm thu
production/Phase 10. Kết quả được sinh bởi `offline_recommendation/metadata.py`,
`engine.py`, `events.py`, và tests; không sửa source dataset/app/database/Cloud.

## Bảng readiness

| Nhóm / phạm vi | Trạng thái | Bằng chứng thực và phần đã xử lý | Blocker / bàn giao |
|---|---|---|---|
| Metadata normalization offline | READY | `metadata.py::normalize`, output `readiness/metadata.normalized.json`: 860 word +31 grammar record có raw/value/status/source; giữ original/estimated/derived/verified/missing khác nhau | Đây là normalization, không duyệt nội dung |
| Metadata expanded pending | PARTIAL | Đọc toàn bộ 15.099 words từ snapshot; aggregate theo 23 lesson trong `metadata.summary.json`, giữ pending; CEFR nguồn/ước tính được tách | Chưa có handoff Data Cleaning mới ở các path đã kiểm tra; không tự chứng nhận cleaned |
| CEFR/topic/skill | PARTIAL | CEFR chỉ A1–C2; giữ raw IELTS, estimate riêng; custom_deck_id dùng category gốc; skill suy từ loại container được đánh dấu derived | Grammar không có CEFR gốc; semantic topic canonical và mapping codes cần curator |
| Tags/difficulty/prerequisites | NOT_AVAILABLE | Không có các field này ở 31 grammar và nguồn vocabulary gốc đã kiểm; giữ null, không gán [] cho prerequisite chưa biết | Không tạo tags từ tiêu đề, difficulty từ band hoặc prerequisite bằng thứ tự lesson |
| Duration validation | PARTIAL | Đếm đúng range120–672/tổng8.697 phút của31 lesson; cả168 subtopic thiếu duration; output có duration_empirically_verified=false | Chưa có nguồn phương pháp ước lượng/thời gian đo; không coi duration khai báo là elapsed time |
| Missing-feature scoring | READY | Null khác0; weights chuẩn hóa lại, query rỗng có fallback; tests tính tay | Thiếu eligibility metadata có thể làm pool rỗng, không được bù bằng điểm giả |
| Eligibility implementation | READY | Check review_status/app_ready/expert_approved/access_allowed/rights/usable, level/time/prerequisite/complete/due; strict boolean, synthetic gate | Access flag là hợp đồng adapter trusted, không thay thế RLS thực |
| Eligible production content | BLOCKED | `catalog.real.json`:94 item,0 eligible theo hợp đồng chặt; pending không được nâng trạng thái | Content owner cần registry gắn payload hash, access scope và bằng chứng review; không phủ nhận quyền demo trước đó |
| Candidate thử nghiệm synthetic | READY | File riêng12 fixture, allow-synthetic explicit;24 profile,0 eligibility violations | Không sử dụng vào production hoặc suy luận chất lượng học liệu thật |
| Learning unit proposals | PARTIAL |21 logical vocabulary views20–30 từ,168 subtopic proposal; giữ ID và order gốc; estimated_minutes=null | Cần pedagogy/độc lập/prerequisite, đo/ước lượng có cơ sở trước recommendation10–30 phút |
| Event contract / dedup simulator | READY | `events.py`:8 types, session-derived owner, UUID event_id, timezone, recommendation/version, duplicate/conflict/account tests | Bộ mô phỏng in-memory chỉ kiểm tra contract |
| Learning event pipeline thực | BLOCKED | logActivity không có call site; DB enum/fields khác contract; local progress không phải canonical server events | Bàn giao Backend/Learning Engine/Data Isolation; không tự sửa service/DB |
| Real behavior export | NOT_AVAILABLE | Không có consented user-event export đủ provenance trong thí nghiệm | Không tạo lịch sử giả hoặc train từ local aggregates |
| Onboarding cold start offline | READY | `data.py::onboarding_profile` map4 câu hiện tại sang goal/priority/time, giữ level tự khai không calibrated là unknown; engine không cần history;24/24 synthetic profiles có kết quả trên fixture | Adapter local chưa tích hợp app; identity/consent và mapping semantics phải review trước online |
| Relevance quality evaluation | BLOCKED | Script metrics và phiếu blind2.256 cặp, rubric0–3 đã có; metrics thực để null | Owner chưa xác định reviewer; không chặn triển khai offline |

## Metadata normalization đã thực hiện

Chạy:

```powershell
python -B -X utf8 -m offline_recommendation.metadata --output offline_recommendation/readiness --snapshot scratch/expanded-vocab/cli-import/after-1797321607.json
```

Đọc raw có thật, không dùng model Dart default duration15 phút thay cho missing.
Mỗi field gồm `raw`, `value`, `status`, `source`, thêm evidence nếu có. `original`
là có trong source, chưa đồng nghĩa verified. `derived` skill chỉ là loại container.
`estimated` CEFR giữ nguồn source_cefr_estimate; khi raw level=IELTS, giá trị CEFR
chính vẫn null, estimate lưu riêng. `verified` chỉ nhận từ handoff có evidence.
Chưa có metadata verified mới được tự sinh trong lần chạy thực này.

`record_key` là khóa tra audit source_file+original_id, **không phải content_id**
để recommendation/progress. `original_id` giữ nguyên. UUID thực vẫn do inventory
Cloud map theo source payload ID; không thay đổi lesson identity. Toàn bộ pending
expanded chỉ có aggregate audit theo lesson, không materialize nhóm học mới.

### Handoff cho agent Vocabulary Data Cleaning

Không sửa file cleaning của peer. Chưa thấy artifact cleaning mới ở docs,
scratch/vocab_by_topic, scratch/vocab_cefr và scratch/expanded-vocab lúc kiểm tra;
report import/normalization trước đó vẫn là nguồn được xác định. Adapter hiện
không đoán schema của output tương lai. Peer có thể cấp sidecar read-only:

```json
{
  "format": "rec-cleaning-handoff.v1",
  "items": [{
    "record_key": "<source_file:original_id từ metadata.normalized.json>",
    "source_sha256": "<hash đúng source file đã review>",
    "features": {
      "cefr": {"value": "<A1..C2 thực>", "status": "verified", "evidence": "<biên bản/người rà soát thực>"}
    }
  }]
}
```

`metadata.py --cleaning-handoff <file>` nhận estimated/verified có evidence,
kiểm tra đúng hash/identity, giữ raw và previous. Reject duplicate/unknown IDs,
schema lạ, duration không dương, CEFR không chuẩn, difficulty thiếu scale, hoặc
mọi cố gắng đổi review_status/app_ready/expert_approved/access/ID. Chưa có handoff
thì báo cleaning_handoff_applied=false; không coi ví dụ trên là dữ liệu đã duyệt.
Handoff expanded giữ schema riêng theo23 source payload hashes trong summary;
cần map adapter được rà soát khi output thực xuất hiện, không tự nâng pending.

## Learning units: đã xử lý gì và còn thiếu gì

Đối chiếu trực tiếp31 grammar assets:31 lesson không có level/cefr/tags/difficulty/
prerequisites/estimated_minutes; có durationMinutes.26/31 duration trùng
ceil(1.2×questionCount), nhưng đây chỉ là quan sát số học; chưa tìm được generator
hay benchmark để xác nhận cách tính. Không coi đó là thời lượng đã đo hoặc áp
công thức này để tạo thời lượng subtopic. `grammar_lesson_model.dart` còn có
fallback15 phút; normalizer offline không dùng fallback đó.

168 subtopic có ID duy nhất và theory/questions là điểm bắt đầu cho curator.
Output `logical_units.proposed.json` đề xuất view parent_source_id+subtopic_id,
target_session_minutes=[10,30] là **mục tiêu thiết kế**, estimated_minutes=null.
Curator cần xác định một mục tiêu có thể học độc lập, chọn nội dung/hoạt động,
prerequisite và đo thử/ước lượng có bằng chứng; subtopic dài có thể cần nhiều view
theo phạm vi question ID. Không tạo UUID, không đánh dấu lesson completed khi
chỉ hoàn tất một view; integration progress mapping phải có owner nghiệm thu.

Vocabulary:21 logical views trên6 CEFR category×30 từ và15 IELTS legacy deck×20
từ, giữ đúng word IDs và thứ tự nguồn. Thuật toán chia cân bằng20–30 members,
kiểm tra không thiếu/trùng ID; trường hợp cardinality không chia được (ví dụ31)
trả không có proposal thay vì thêm từ giả. Chưa có time-per-word đo được nên
không gán10/15/30 phút. IELTS open và expanded pending không materialize view
cho official recommendation. Views chưa đủ điều kiện trở thành production unit.

## Handoff ngoài phạm vi và acceptance

| Bên phụ trách cần nhận | Việc cụ thể | Điều kiện đóng dependency |
|---|---|---|
| Vocabulary Cleaning / Content curator | Handoff metadata có nguồn/hash, policy pending, approval registry và logical views | Evidence thực, IDs bảo toàn, không suy review từ import/demo |
| Grammar content owner | Xác minh duration/mục tiêu/prerequisite/CEFR/độc lập168 subtopic | Có unit manifest được duyệt và duration có phương pháp |
| Backend / Learning Engine owner | Event ingest/enum/schema/unique dedup/transaction/trusted results | Local+integration tests thực, API và migration được owner cấp quyền riêng |
| Identity / Data Isolation owner | Consent, session/lease, RLS, account switch, async queue owner | Cross-user denial/retry/idempotency được nghiệm thu |
| Flutter/onboarding owner | Canonical code adapter, empty/error/retry và event hooks sau dependency | Online được mở rõ ràng; không dùng file synthetic làm runtime fallback |

Đây là handoff bằng tài liệu, chưa xác nhận peer đã nhận/triển khai. Theo README
coordination, không spawn/điều khiển phiên khác khi identity mơ hồ. Các file shared
và services peer giữ nguyên. Phạm vi offline đã được xử lý bằng code/tests/output,
dependency ngoài phạm vi được giữ BLOCKED/NOT_AVAILABLE rõ ràng.
