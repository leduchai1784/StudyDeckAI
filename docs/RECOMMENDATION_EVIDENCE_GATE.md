# REC-01 — Cổng chứng cứ học liệu trước khi xếp hạng

**23/12/2026 | local/repository validation, chưa bật runtime**

## Quyết định kỹ thuật

Tái sử dụng `offline_recommendation/data.py::snapshot_catalog`, inventory và
metadata normalizer hiện có: chúng giữ ID thật của lesson/deck, namespace, payload
hash và review pending/unknown; không tự nâng quyền từ việc đã import hoặc release
ready. Không viết lại normalizer.

Thêm module thuần `supabase/functions/_shared/recommendation_evidence.ts` để
chuẩn bị Candidate cho Ranker TypeScript hiện có. Ranker vẫn chịu trách nhiệm
lọc theo hồ sơ, CEFR/time, prerequisites đã hoàn thành, review đến hạn và xếp
hạng; gate mới chỉ kiểm tra **bằng chứng metadata/revision/access trước khi gọi
Ranker**. Không có HTTP endpoint, API mới, Supabase write, quyền, secret, Home
hay StudyPlan thay đổi. App tiếp tục rule fallback đang có sau #86.

## Hợp đồng đầu vào (chưa có registry được xác nhận)

1. `Candidate[]` + `CatalogInventoryItem[]` từ trusted snapshot adapter đã có,
   join theo cùng UUID; reject duplicate/missing/mismatched identity sets.
   Namespace chỉ 6 nguồn deck/lesson hiện có; không tạo ID cho subtopic đề xuất.
2. `CuratorEvidence[]` từ registry/nguồn đáng tin đã xác thực, gắn đúng
   `content_id`, `content_type`, `source_payload_sha256`.
   Mỗi trường `VerifiedField<T>` cần `status: verified`, giá trị đúng kiểu và
   `reference` có nội dung để truy lại. Không lấy raw review flag/declared
   duration/CEFR estimate làm evidence. Nếu source có duplicate group, cần
   chứng cứ curator khớp group; không tự suy nhóm từ title. Release phải ready và source không
   pending/rejected/draft; synthetic hoặc origin unknown luôn bị loại.
3. `RequestAccessEvidence[]` riêng, cùng identity/hash và
   `checked_for_request: true`, do authenticated server kiểm access cho
   chính request hiện tại; không tái dùng như catalog flag lâu dài.
4. Trả `admitted` (Candidate có bằng chứng đủ trường), `blocked` (ID + namespace
   + hash + reason codes), `reasonCounts` và `bySource`. Chỉ Candidate admitted
   mới được chuyển cho Ranker, vẫn phải qua bộ lọc hành vi/thời gian của Ranker.

Đây là validation **cấu trúc** trusted input, không xác thực chữ ký/reference,
không tự đọc RLS, không xác thực tài khoản hay quyền. Không được nối trực tiếp
request JSON vào module. Caller tương lai phải lấy proof từ nguồn kiểm chứng và
xác minh hash của payload thực tế; bản ghi access không được lưu hoặc xuất cùng
registry. Test fixture dương chỉ để thử hợp đồng; không phải record được duyệt.

## Đếm thiếu dữ liệu theo nguồn thực trong snapshot

Chạy read-only trên `catalog.real.json` + `inventory.json` hiện có; không kết nối
Supabase. [Report JSON](../offline_recommendation/results/evidence_readiness.snapshot.json)
giữ SHA256 của hai file và snapshot nguồn để đối chiếu.

| Nguồn | Item | Có CEFR khai báo | Có phút khai báo dương | Prereq explicit | Source review pending | Release chưa ready | Qua evidence gate |
|---|---:|---:|---:|---:|---:|---:|---:|
| CEFR gốc | 6 | 6 | 0 | 0 | 0 | 0 | 0 |
| Grammar | 31 | 0 | 31 | 0 | 0 | 0 | 0 |
| IELTS legacy | 15 | 0 | 0 | 0 | 0 | 0 | 0 |
| IELTS open | 19 | 0 | 0 | 0 | 19 | 0 | 0 |
| Expanded topic | 19 | 0 | 0 | 0 | 19 | 19 | 0 |
| Expanded CEFR | 4 | 4 | 0 | 0 | 4 | 4 | 0 |
| **Tổng** | **94** | **10** | **31** | **0** | **42** | **23** | **0** |

94/94 thiếu bằng chứng riêng về review, quyền, usable, app route, expert, CEFR,
duration, prerequisites và access theo request. 10 CEFR/31 duration khai báo
không tương đương verified. Grammar có duration cũ dài 120–672 phút; không dùng
duration ước tính mặc định để chọn phiên 5–30 phút. 63 item vocabulary không có
duration. 42 item pending và 23 release chưa ready có thể trùng nhau; reason
counts là đa nhãn, không cộng như số item độc lập. Snapshot cũ không chứng minh
trạng thái hiện tại của DB; không phủ nhận quyền demo đã được cấp.

## Checklist cần thu cho một unit thật (không yêu cầu gửi lại học liệu gốc)

Dùng ID và payload hash của inventory hiện có, đối chiếu revision live qua
trusted adapter sau khi có quyền đọc phù hợp. Chọn một vài CEFR gốc trước vì ID
và level khai báo đã có; chưa mặc định duyệt nội dung hoặc thời lượng.

| Bằng chứng bắt buộc | Cần xác minh / người chịu trách nhiệm |
|---|---|
| UUID, type, SHA256 payload hiện tại, release và review status | Catalog owner: đối chiếu row thật, không map từ tiêu đề |
| Review approval | Quyết định duyệt nội dung gắn ID + hash |
| Rights | Quyền dùng đúng phạm vi sản phẩm và Recommendation |
| Usable + app_ready | Bài có thể học, route/mapping ID vào app đã kiểm |
| Expert approval | Xác nhận học liệu/đơn vị có thể dùng cho ranking |
| CEFR | Mức A1–C2 được xác minh; IELTS band/estimate không thay CEFR |
| Duration | Thời lượng dương có phương pháp hoặc phép đo; không bịa |
| Prerequisites | Danh sách ID explicit, rỗng phải được xác nhận, không tự lấy thứ tự bài |
| Access | Server xác minh quyền của session hiện tại trên revision đó; không lưu quyền thành flag chung |

Sau đó adapter mới đưa candidate vào Ranker; vẫn giữ Học tiếp/Ôn đến hạn trước
và kết quả rỗng → rule/manual fallback. Cần thêm kiểm runtime identity/consent,
route và đánh giá độc lập trước khi chọn Hybrid production.

## Chạy lại

Node 24+, không network:

```sh
node --test tool/recommendation_evidence_test.mjs
node tool/audit_recommendation_evidence.mjs /tmp/rec-evidence-readiness.json
```

**8/8 test Node đạt** trên module thuần: raw ready/flags không đủ, positive fixture
truyền đúng verified values vào Ranker và vẫn lọc dynamic gates, pending/rejected/
synthetic/origin unknown/manifest hash mismatch/access stale bị loại; field
estimate/invalid/prereq duplicate/self-reference fail-closed; duplicate identity,
snapshot mismatch và CLI aggregate reconciliation. Chưa có live DB/access,
không có người dùng thật, không đổi trạng thái content.
