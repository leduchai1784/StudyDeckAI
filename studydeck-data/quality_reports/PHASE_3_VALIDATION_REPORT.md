# Phase 3 Validation Report · 13/12/2026

**Kết quả offline: PASS. Trạng thái bàn giao: READY_FOR_CODEX_REVIEW.** Không phải tuyên bố tương thích Supabase production.

| Kiểm tra | Kết quả |
|---|---:|
| JSON Schema Draft 2020-12, meta-schema và offline $ref | 68 |
| Baseline Phase 1 source registry | 20 |
| Baseline Phase 2 courses / levels / units / outlines | 2 / 7 / 70 / 350 |
| Mục tiêu / assessment blueprints / synthetic profiles | 630 / 433 / 12 |
| Graph edges / hard prerequisites | 2.993 / 280 |
| Duplicate IDs, dangling references, hard cycles | 0 / 0 / 0 |
| Fixture cases (42 hợp lệ + 60 lỗi dự kiến) | 102/102 đạt kỳ vọng |
| unittest suite (bao gồm subtests dựa trên fixtures) | 5/5 |
| File có checksum payload trong manifest | 135 |
| Mapping rows tới migration đã ghim | 41 |

Đã test phân loại 14 activity và 9 agent tool arguments, tham chiếu graph, field provenance, IELTS format baseline, câu hỏi/đáp án truyền riêng, điểm đánh giá nội bộ, sai logic options/NOT_GIVEN, audio chưa sinh, timestamp sai, dữ liệu cá nhân, giả mạo quyền/review, điều kiện mở bài, quá quỹ phút, chia validation/held-out và tamper SHA. Cả validator lẫn test chạy trên workspace, không kết nối production. Có hai lỗi cài đặt phát hiện lúc chạy: thiếu format checker date-time trong môi trường và một giá trị word_count fixture sai; đã thêm checker RFC3339 độc lập, sửa fixture rồi chạy lại. Kết quả parse JSON, byte checksums, version và header rollup đã đối chiếu.

**Git, Phase 0:** đọc repo công khai và nhánh hiện hữu; ghim migration gốc 42a49eee9dd1ef161309becd42a515420d25dbc1. Baseline 45 tệp đã push và xác minh cây Git/nguồn/curriculum/manifest. Ba commit:
- `ecf81a46e0cc403964cc2b0f95ca335b9f1a7a5f` data(sources): publish phase 1 source registry
- `9eaefe9de5695c9a7035f86fe1ed6b1836b71c93` data(curriculum): publish phase 2 curriculum
- `c378b5aed8cc03fb2b9ae999de712006df8a0b1c` docs(dataset): initialize dataset documentation
Chỉ thay đổi `studydeck-data/`; không sửa app, main hoặc Supabase. Commit Phase 3 có thể xem theo Git history vì báo cáo này nằm trong tree cần kiểm.

**Còn lại cho Phase 3.5:** Codex xác minh RLS/PostgREST trên staging và ngăn key placement xuất ra client, thống nhất external ID/UUID/int alias, kiểm quyền shared vs private RAG, giữ progress, đồng nhất canonicalization. Tệp audio/citation/nguồn quyền sử dụng cần kiểm từng asset trước pilot. Không import lesson outlines, không có embedding, dữ liệu người thật, model hay agent chạy. Không chuyển Phase 4.
