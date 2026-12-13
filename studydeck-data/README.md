# StudyDeck Master Dataset

Nhánh orphan `dataset`. **Phase 4: controlled offline pilot; chưa duyệt phát hành.** Hai unit, mười bản nháp có nội dung, tách khỏi 350 đề cương bất biến. Wire schema/dataset/curriculum/source registry vẫn v1.0.0; validator 1.0.1 và Agent 1.1.0 chỉ là đề xuất. Không import Supabase, không merge với nhánh ứng dụng.

[Bàn giao cho Codex](handover/PILOT_HANDOVER_TO_CODEX.md) · [Pilot manifest](datasets/pilot/PILOT_DATASET_MANIFEST.json) · [Kết quả kiểm thử](quality_reports/PHASE_4_VALIDATION_REPORT.md)

## Kiểm tra lại
Từ thư mục `studydeck-data`, tạo venv **ngoài** thư mục này để tránh sai inventory. Khi chưa có dependencies, cài từ `requirements.txt`; các trình kiểm tra chạy offline. Linux/macOS:

```bash
python3 -m venv /tmp/studydeck-validator
source /tmp/studydeck-validator/bin/activate
python -m pip install -r requirements.txt
python -B -X utf8 validators/validate_dataset.py
python -B -X utf8 -m unittest discover -s tests -v
python -B -X utf8 validators/validate_pilot.py
python -B -X utf8 agent/proposals/1.1.0/validate_agent_proposals.py agent/proposals/1.1.0/source schemas/agent
```

Windows PowerShell:

```powershell
py -3 -m venv ..\.venv-studydeck
$p = '..\.venv-studydeck\Scripts\python.exe'
& $p -m pip install -r requirements.txt
$env:PYTHONUTF8 = '1'
& $p -B -X utf8 validators/validate_dataset.py
& $p -B -X utf8 -m unittest discover -s tests -v
& $p -B -X utf8 validators/validate_pilot.py
& $p -B -X utf8 agent/proposals/1.1.0/validate_agent_proposals.py agent/proposals/1.1.0/source schemas/agent
```

Dependency Windows `tzdata==2026.6` cung cấp IANA database cho `zoneinfo`; UTF-8 cần thiết cho thao tác đọc/ghi test trên tệp tiếng Việt. Không kiểm bằng Windows trong đợt này. Vận hành offline khi dependencies đã có.

- `research/`: 20 nguồn đã kiểm tra; không đưa nội dung crawl từ The IELTS Dictionary vào pilot.
- `curriculum/`, `learning_graph/`, `schemas/`, `examples/`: baseline, 68 schema và 102 fixture giữ nguyên.
- `datasets/pilot/`, `recommendation/`, `rag/`, `agent/`, `evaluation/`: nội dung dự thảo và fixture offline. Không nạp cả nhánh làm app assets.
- `DATASET_MANIFEST.json`: inventory SHA-256 byte toàn cây (trừ manifest và 2 báo cáo lịch sử đã kê khai); pilot manifest bao phủ payload pilot.
