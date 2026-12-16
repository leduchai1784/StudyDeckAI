# CEFR — loại từ thiếu thông tin, 2026-12-16

## Mới nhất — gộp hai nguồn thành một bộ CEFR

Owner yêu cầu kết hợp bộ gốc và bộ mở rộng, bỏ hai nút chọn nguồn. App hiện có
một danh sách **6 cấp độ A1–C2**, không còn source chips hoặc nhãn chờ duyệt trong
catalog/chi tiết hợp nhất. Card và typography dùng theme tím/font app hiện hữu.

| Cấp độ hợp nhất | Số mục đủ thông tin |
|---|---:|
| A1 | 40 |
| A2 | 120 |
| B1 | 214 |
| B2 | 80 |
| C1 | 30 |
| C2 | 30 |
| Tổng | **514** |

`combinedCefrPage` chỉ tải metadata hai nguồn để tạo typed source references theo
cấp độ. Chọn cấp độ mới tải detail của nguồn tương ứng qua repository hiện có;
không eager-download toàn bộ từ ở màn danh sách. Giữ order/ID của bộ gốc trước,
thêm từ mở rộng phía sau; lọc required6 vẫn áp dụng. Chỉ loại trùng khi cả sáu
field chuẩn hóa khớp hoàn toàn. Snapshot hiện có0 duplicate theo điều kiện này;
3 lần xuất hiện thêm cùng term/POS nhưng khác nội dung vẫn giữ. Source-level
ID/root-level phải khớp level đang mở; ID collision khác nội dung bị từ chối.

Giữ nguồn/provenance và source IDs, không hợp nhất/xóa bảng hoặc ghi Cloud,
không đổi raw review/release flags. A1–B2 có nguồn pending nên detail hợp nhất
vẫn giữ study guard của nguồn; C1/C2 chỉ có bộ gốc, khả năng tự ôn hiện có giữ
nguyên. Không tuyên bố owner/expert approval bằng việc gỡ nhãn trên UI. Không
ghi đè progress/history; ID level gốc và thứ tự từ gốc được giữ.

Final **50 focused tests PASS / 11s**; real Cloud merged-level check **1 PASS /
24s**, so từng word/field/order/ID với export nguồn và xác nhận40/120/214/80/30/30.
Visual fixture4PASS(light/dark1×/2×) dùng snapshot thực và font app; đã xem ảnh
light1×/dark2×, không overflow. Đây là local raster, chưa native traversal.
Analyzer sạch8,9s, formatter/diffPASS, working-tree secret scan0. Peer chỉ đọc
source phát hiện thiếu payload-level binding check; đã sửa, mismatch regression
chuyển thành rejection, peer reread resolved/no blocker. Lượt trước33PASS1FAIL do
test chưa cuộn tới C1/C2 của lazy list; đã sửa thao tác test và chạy lại đúng.
Debug APK buildPASS21,4s, install-rSuccess emulator-5554 giữ dữ liệu; APK secret
scan0; cold launch Status:ok / WaitTime4.775ms. Chưa native-navigation sáu cấp độ
trong lượt này; real-service integration và local UI raster đã kiểm như trên.
Các ghi chú hai bộ riêng ở phần sau là lịch sử trước gộp.

Owner yêu cầu làm sạch bộ CEFR, bỏ từ không đủ thông tin. Áp dụng vào bộ catalog
đang dùng trong app và xuất bản dữ liệu lọc riêng; **không DELETE trên Cloud**.
Raw snapshot/source UUID/history giữ nguyên để có thể bổ sung hoặc khôi phục.

## Điều kiện giữ từ

Sáu trường bắt buộc là `title` (từ), `viword` (nghĩa Việt), `description` (định
nghĩa Anh), `part_of_speech`, `transcription` (IPA), `example` (câu Anh). Giá trị
phải là string có nội dung; blank/whitespace/zero-width và placeholder không
được tính là đủ. Không dùng fallback định nghĩa Anh để che thiếu nghĩa Việt.
Audio, bản dịch ví dụ, collocation và từ đồng/trái nghĩa là tùy chọn. Đủ trường
không khẳng định đã proofreading hoặc expert approval.

`lib/models/vocabulary_completeness.dart` là policy chung. Catalog service áp
dụng trước khi freeze/cache/convert model ở cả `vocabularyTopic` (paged detail)
và `_load` (bulk) cho riêng `cefr` / `expanded_cefr`. IELTS/grammar không lọc theo
policy này. Giữ thứ tự, ID, source/review metadata; cập nhật word/enriched/metadata
counts theo danh sách còn lại. Không tạo nội dung mới hoặc tự đổi trạng thái duyệt.

## Số liệu từ snapshot Cloud mới

Snapshot read-only: `scratch/cefr-cleaning/run-20261216-v1/before.json`.
Tool `tool/audit_cefr_completeness.py` xuất dataset lọc và exclusion ledger trong
`scratch/cefr-cleaning/run-20261216-v1/export/` (Git-ignored).

| Bộ mở rộng | Trước | Giữ | Loại khỏi bộ app |
|---|---:|---:|---:|
| A1 | 1.166 | 10 | 1.156 |
| A2 | 1.411 | 90 | 1.321 |
| B1 | 2.445 | 184 | 2.261 |
| B2 | 2.779 | 50 | 2.729 |
| Tổng | 7.801 | **334** | **7.467** |

7.467 mục bị loại đều thiếu nghĩa Việt; một phần đồng thời thiếu EN/IPA/example.
Không cộng số trường thiếu để coi thành số từ. Bộ CEFR gốc A1–C2 giữ nguyên
**180/180 mục** (30 mỗi level). Hai collection vẫn riêng, không tuyên bố 514 mục
là 514 từ khác nhau về mặt ngữ nghĩa.

`cleaned_cefr.json` giữ payload đã lọc và explicit original/UUID bindings;
`excluded.csv` giữ ID/level/term/trường thiếu; `summary.json` ghi before/after.
Snapshot được pin SHA256 trong export; không sửa raw/import source hoặc các file
enrichment/canonical/142 patches của batch trước. App vẫn tải payload nguồn qua
Data API rồi lọc; **không giảm số byte download Cloud** trong batch này.

## Kiểm chứng

- Final **47 focused unit/widget/catalog tests PASS**, gồm thiếu từng trường, placeholder,
  giữ IDs/source/order, no-op replay, empty/malformed data, paging/cache và UI.
- Fixture UI cũ thiếu POS/EN/IPA/example đã bổ sung đúng shape; assertion title
  dùng textContaining vì UI hiện cả POS. Lần đầu41PASS/4FAIL do assertion cũ;
  rerun45PASS. Peer phát hiện paged guard chặn title thiếu trước khi lọc và audit
  lookup title thiếu; đã sửa cả hai, thêm2 paging regressions, final47PASS. Python
  synthetic10-lesson missing-title export regression PASS; source reread của
  peer xác nhận hai finding resolved, không có blocker mới. Không giả kết quả
  lần đầu thành all-green.
- Real Cloud bulk CEFR: **1 PASS**, đủ counts10/90/184/50 và334 IDs/models.
- Full live paged/bulk/export comparison **1 PASS / 23s**: cả10 lessons của hai
  collection, mọi field/word ID/count khớp export, tất cả514 records giữ lại đủ
  required6. Các source titles thực đều có string; sửa guard thiếu-title cuối
  không đổi output snapshot/live này, được kiểm riêng trong2 regressions.
- Analyzer final sạch7,3s, formatter/diff checkPASS; working-tree secret scan0.
- Debug APK buildPASS25,5s, install-rSuccess emulator-5554 giữ dữ liệu; cold
  launch Status:ok / WaitTime5.284ms. APK secret scan0. Không có native traversal
  CEFR hoặc đánh giá ngôn ngữ độc lập trong batch; integration được chứng minh
  bằng real paged/bulk/export checks ở trên.

Bounded cleanup IMPLEMENTED / LOCAL_VERIFIED / INTEGRATION_VERIFIED; native
build/install/foreground launch đã kiểm, toàn phase/content linguistic approval
không suy DONE. Bản gốc trên Cloud vẫn đủ7.801 expanded records;7.467 mục được
loại khỏi active app payload và cleaned export, không xóa vĩnh viễn.

Không chạy lại toàn bộ suite Home/CEFR điều hướng rộng; 5 lỗi ngoài scope đã ghi
ở batch UI trước không được chứng nhận đã sửa. Shared CURRENT_STATE/TASKS/
CHANGELOG vẫn thuộc claim khác; report riêng này ghi bounded CONTENT-01/DB-01,
không mở task/phase mới, không Phase6 DONE. Không migration/provider/Git action.
