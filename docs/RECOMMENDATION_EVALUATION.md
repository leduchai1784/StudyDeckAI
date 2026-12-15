# REC-01 — Đánh giá offline ngày 2026-12-15

**LOCAL_VERIFIED về kỹ thuật; chất lượng recommendation BLOCKED_NO_REVIEWED_LABELS.**
Owner xác nhận chưa xác định được người rà soát. Công việc engine tiếp tục;
không tạo chuyên gia, nhãn hoặc kết quả thực nghiệm giả. Phase 10 chưa DONE.

## Dữ liệu và phương pháp

`fixtures/profiles.synthetic.json`: **24 hồ sơ synthetic**. Tái sử dụng 12 hồ sơ
DRAFT từ dataset worktree, bổ sung 12 tình huống CEFR A1–C2 × hai nhu cầu/time
budget. Phủ beginner/daily/travel/work/IELTS; có level unknown, vocabulary/grammar
và các ưu tiên skill khác. Không đổi IELTS target thành CEFR. Adapter bỏ
expected_gate, objective observations, completed IDs và due reviews của bộ DRAFT
vì không map được sang ID catalog này; không tạo hành vi người học thật. Do vậy
**cả 24 là cold start đối với engine hiện tại**. Warm history/SRS chỉ được kiểm
tra bằng unit fixtures được đặt tên rõ, chưa phải benchmark trên người học thật.

Hai lượt chạy tách biệt:

- `results/real_catalog.json`: metadata thực của 94 item thuộc snapshot import
  cục bộ, không phải Cloud query mới. Strict filtering trả 0 eligible cho cả 24
  hồ sơ; chưa có registry expert approval/usable/rights, còn thiếu CEFR/time và
  prerequisites. 23 nhóm expanded/15.099 từ luôn pending. Đây là kiểm tra an
  toàn hợp đồng dữ liệu thực, chưa có ranking thực để kết luận chất lượng.
- `results/synthetic_technical.json`: 12 fixture deck/lesson tự tạo, đánh dấu
  synthetic=true, dùng để exercise đường ranking với 24 hồ sơ. Flag approved
  trong fixture chỉ có ý nghĩa kiểm thử; mặc định engine loại synthetic content.
  Không đưa fixture vào app/Cloud hoặc trình bày là học liệu đã được chuyên gia duyệt.

Mỗi phương pháp Knowledge/Content/Hybrid chạy 10 lần/hồ sơ trên **cùng hàm sinh
candidate và cùng bộ lọc**. Timestamp scoring cố định; report ghi riêng thời điểm
chạy thật và evaluation_as_of. Có 240 latency samples/phương pháp; latency gồm
filtering/encoding/scoring/sort/output Python trong process, loại thời gian import
và đọc file. Không có network, DB, Flutter, HTTP hoặc concurrent load.
Environment ghi trong JSON: Python 3.11.9, Scikit-learn 1.8.0, Windows.
Report pin SHA256 catalog/profiles/engine/config/evaluator để gắn kết quả với revision.

## Kết quả chạy thực tế

Lượt **synthetic technical**, số liệu đo trên máy phiên này:

| Phương pháp | Mean latency ms | P95 ms | Eligible violations | Determinism mismatch | Cold-start có kết quả |
|---|---:|---:|---:|---:|---:|
| Knowledge | 0.5482 | 0.6626 | 0 | 0 | 24/24 |
| Content | 0.5710 | 0.8376 | 0 | 0 | 24/24 |
| Hybrid | 0.5606 | 0.6636 | 0 | 0 | 24/24 |

Coverage synthetic = **12/12 = 100%** của union eligible catalog cho cả ba
phương pháp. Catalog nhỏ và có ít ứng viên/hồ sơ (2–6), nên coverage này không
chứng minh khả năng cá nhân hóa hoặc chất lượng ranking. Số mismatch so kết quả
đầy đủ của các lần lặp cùng now; unit test còn đảo thứ tự input để kiểm tra tie-break.

Lượt **real snapshot**, mean/P95 ms: Knowledge 0.0814/0.0841;
Content 0.0840/0.0904; Hybrid 0.0830/0.0853. Cả ba có 0 served profiles,
0 violations, 0 mismatch; coverage **undefined/null** vì union eligible rỗng.
Latency này chỉ đo nhánh loại dữ liệu, không phải hiệu năng ranking catalog thực.
Rejection counts trong JSON tính theo cặp hồ sơ–item và có thể nhiều lý do/một cặp;
không cộng chúng thành số học liệu. Không diễn giải 0 violations với empty set
thành bằng chứng đủ điều kiện triển khai.

**Precision@5, Recall@5, NDCG@5 và cold-start quality đều null**, chưa có nhãn.
Không so sánh “Hybrid tốt hơn” dựa trên latency/coverage hoặc unit-test scores.
Không coi số câu có đáp án là relevance labels. Chưa có learning outcome study.

## Script metrics và quy trình gán nhãn

`offline_recommendation/evaluate.py::metrics` đã có tính toán:

- Relevant = grade ≥2. Precision@5 = relevant được trả /5, kể cả trả dưới 5.
- Recall@5 = relevant được trả /tổng relevant trong toàn candidate set của hồ sơ.
- NDCG@5 dùng gain 2^grade−1 và discount log2(rank+1), IDCG trên toàn pool.
- Không có relevant thì Recall=null; IDCG=0 thì NDCG=null. Không gọi là đạt 100%.
- Macro average bỏ giá trị undefined theo từng metric; report ghi số hồ sơ đã
  đánh giá. Hồ sơ không có eligible item không được chấm chất lượng.

`labeling/labeling.csv` có **2.256 cặp =24×94**, còn trống nhãn. Dùng toàn inventory
để người duyệt thấy các lỗ hổng eligibility trước khi khóa candidate. Hash case_id
sắp phiếu độc lập với ranking, ẩn score và tên thuật toán. Có metadata mục tiêu,
skill, topic, level, time budget, title và trạng thái duyệt. Tra mapping ID về
học liệu gốc trong inventory; không chấm dựa trên title khi chưa xem nội dung.

Rubric 0–3 và hướng dẫn tác giả/chuyên môn chấm riêng, thống nhất bất đồng ở
[`RUBRIC.md`](../offline_recommendation/labeling/RUBRIC.md). Chưa có reviewer được
chỉ định; **không có nhãn heuristic** được tạo trong deliverable này. Nếu dùng
heuristic về sau, lưu dataset riêng và ghi technical-only; quality loader hiện
từ chối label_source=heuristic.

Khi có catalog đủ điều kiện: tạo phiếu lại, khóa catalog/profile/weights, rà soát
toàn bộ eligible set cho từng hồ sơ (không chỉ Top-5 của Hybrid). Điền reviewer,
rationale, reviewed_at thực và manifest provenance/hash như rubric. Loader kiểm
tra nhãn 0–3, duplicate/unknown pairs, coverage đầy đủ và input hashes; không
xác thực nghề nghiệp của người ghi manifest. Cần giữ biên bản review thực.
Chưa train hoặc tune nên chưa báo train/test metrics; nếu tune sau này phải tách
development/test theo nhóm nội dung để tránh leakage và báo rõ thiết kế split.

## Lệnh tái chạy

Từ repository root, các artifact đầu vào đã nằm trong `fixtures/`:

```powershell
python -B -X utf8 -m unittest offline_recommendation.test_engine offline_recommendation.test_readiness -v
python -B -X utf8 -m offline_recommendation.evaluate --catalog offline_recommendation/fixtures/catalog.real.json --profiles offline_recommendation/fixtures/profiles.synthetic.json --output scratch/rec-real.json --forms scratch/rec-labeling
python -B -X utf8 -m offline_recommendation.evaluate --catalog offline_recommendation/fixtures/catalog.synthetic.json --profiles offline_recommendation/fixtures/profiles.synthetic.json --output scratch/rec-technical.json --allow-synthetic
python -B -X utf8 -m offline_recommendation.evaluate --catalog path/to/approved-catalog.json --profiles path/to/profiles.json --labels path/to/reviewed.csv --review-manifest path/to/review-manifest.json --output scratch/rec-quality.json
```

Lệnh cuối là hướng dẫn, **chưa chạy với nhãn chuyên gia**. Chuẩn bị lại từ nguồn
cục bộ (các file scratch riêng không cần để chạy tests/fixtures đã cung cấp):

```powershell
python -B -X utf8 -m offline_recommendation.data --snapshot scratch/expanded-vocab/cli-import/after-1797321607.json --profiles scratch/worktrees/dataset/studydeck-data/recommendation/synthetic_profiles.json --output scratch/rec-fixtures
```

Đã chạy **40 unit tests PASS**; có oracle tính tay cho cosine, weighted score,
Precision/Recall/NDCG; kiểm tra pending/missing/prerequisite/time/duplicate,
completed/due/timezone, synthetic gate, blinded forms, provenance và determinism;
thêm normalization/cleaning-handoff, logical grouping, onboarding cold-start adapter
và8 event contracts/dedup.
Positive label-loader test dùng provenance fixture được ghi TECHNICAL_TEST_ONLY
trong thư mục tạm, không xuất nhãn hoặc quality metrics vào kết quả thí nghiệm.
`git diff --check` PASS (có cảnh báo Git LF→CRLF ở thay đổi có sẵn).
Chưa chạy Flutter analyze/test/build vì không sửa Dart, dependency hoặc app;
không làm trùng kiểm tra ứng dụng của agent khác. Chưa có independent code review,
Cloud/device test hoặc nghiệm thu của owner cho Phase 10.

## Hạn chế phải giữ trong báo cáo tốt nghiệp

Kết quả hiện tại xác nhận nguyên mẫu vận hành đúng các hợp đồng kỹ thuật đã kiểm
tra. Chúng chưa đo độ phù hợp trên học liệu thực đủ điều kiện, chưa có chuyên gia
độc lập, người học thật, tương tác đa người dùng, impression logs, mức hài lòng
hoặc hiệu quả học tập. Mọi số liệu synthetic phải ghi rõ nguồn; trọng số chưa tối
ưu; không dùng kết quả hiện tại để tuyên bố Hybrid vượt baseline.
