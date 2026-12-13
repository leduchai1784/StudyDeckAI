# Tiến độ · 13/12/2026

- Baseline Phase 1–2 đã công bố trên nhánh dữ liệu ở `c378b5aed8cc03fb2b9ae999de712006df8a0b1c`; 20 nguồn, 2 course, 7 level, 70 units, 350 lesson outlines, 630 objectives, 433 assessment blueprints, 12 synthetic profiles. SHA archive Phase 2 là `e8a017e34488494644d6770b106d5fdce170bf092f3db06dbc3549eb601b3798`. Validators baseline chỉ điều chỉnh đường dẫn registry; catalog và graph không đổi.
- Phase 3: JSON schema, examples, validation engine, test và bảng mapping. Kết quả kiểm trong `quality_reports/`; release này chờ `Phase 3.5`, không thử production.
- Repo code và Supabase không thay đổi. Không có ZIP hay source data lớn trong Git; danh sách tệp trong manifest. Release commit cuối được xem trực tiếp trên nhánh; không ghi tự tham chiếu SHA của file chứa chính commit.

- Phase 4: upstream RAG semantic remediations and regressions added; 10 draft bodies across two existing units, supporting skills/language and offline AI evaluation packs added. All 3 sound assets remain NOT_PRODUCED. Human review and phase acceptance pending.
