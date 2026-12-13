# StudyDeck Master Dataset

Bộ **Dataset Schema v1.0.0**, chỉ trên nhánh `data/studydeck-dataset`. Phase 1–2 giữ baseline; Phase 3 là data contract/fixtures, không có học liệu phát hành hoặc dữ liệu người thật. **READY_FOR_CODEX_REVIEW**.

```bash
cd studydeck-data
python3 -m venv /tmp/studydeck-schema-venv
source /tmp/studydeck-schema-venv/bin/activate
pip install -r requirements.txt
PYTHONDONTWRITEBYTECODE=1 python3 validators/validate_dataset.py
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -v
```

Dùng venv bên ngoài thư mục này khi chạy kiểm manifest để tránh thêm tệp ngoài release. Validator không gọi mạng; chỉ bước cài dependency cần nguồn gói nếu môi trường chưa có.

- `research/`: nghiên cứu và giấy phép Phase 1; `curriculum/` và `learning_graph/`: Phase 2 nguyên trạng; `history/`: tài liệu quá trình, không sao chép corpus.
- `schemas/` và `examples/`: JSON Schema Draft 2020-12 và fixtures synthetic. `validators/`, `tests/` và `quality_reports/`: kiểm tra có thể chạy lại.
- `handover/`: data contract, dictionary, mapping và checklist cho Codex. `DATASET_MANIFEST.json`: inventory và SHA.
- Không chạy seed SQL cũ, không copy thư mục raw vào Git, không import Supabase. Chờ Phase 3.5, chưa làm Pilot.
