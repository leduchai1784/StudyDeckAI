# REC-01 — Kiểm thử xếp hạng Top-3 theo kịch bản kỹ thuật

## Kết luận và quyết định triển khai (23/12/2026)

Chưa bật Hybrid vào Home. Mã Flutter hiện tại (`RecommendationService` →
`EntryCheckRecommender`) chọn bài thật theo quy tắc đầu vào, thiết lập học và
catalog; tiếp tục bộ thẻ/ôn đến hạn có ưu tiên riêng. Đây không phải baseline
Knowledge của REC-01. `StudyPlanService` cũng là bộ lập kế hoạch theo quỹ phút,
không phải Agent AI. Nhánh #86 đang đồng bộ mục tiêu và ưu tiên Home/Cá nhân;
không sửa các service đó trong thử nghiệm này.

REC-01 đã có Python Ranker và bản port TypeScript thuần tại
`supabase/functions/_shared/recommendation.ts`. Đầu vào của thuật toán đòi
metadata học liệu approved, quyền/usable/app_ready/expert_approved/access_allowed,
CEFR, thời lượng, prerequisites đã xác định và tài khoản được phép; không dùng
preview/pending hoặc hồ sơ giả làm dữ liệu production. Snapshot cũ có 94 item
`catalog.real.json`; đánh giá với 9 hồ sơ kỹ thuật trong lần chạy này trả
**0 item đủ điều kiện cho cả 9 hồ sơ**. Đây là kiểm tra **snapshot lịch sử**,
không phải truy vấn Supabase hiện tại hay phủ nhận quyền demo. Không có căn cứ
để bỏ bộ lọc hoặc bật Hybrid trực tiếp trên dữ liệu hiện có.

## Phương pháp và dữ liệu

- Catalog: 12 item CEFR vocabulary/grammar **synthetic** hiện có, không phải bài
  thực. Trọng số `rec-offline-v1.0.0` không thay đổi.
- 9 kịch bản định nghĩa trước khi chạy (4 cold-start; 5 returning). 8 có item
  đủ điều kiện, 1 có chủ ý không có item. Có **34 cặp hồ sơ–item đủ điều kiện**
  được gán nhãn 0–3 theo yêu cầu kỹ thuật trong
  [fixture cố định](../offline_recommendation/fixtures/ranking_scenarios.synthetic.json).
  0 = không hữu ích, 1 = ưu tiên thấp, 2 = hữu ích, 3 = ưu tiên cao.
  SHA-256 fixture: `802b838d092b0ed305a9a45f58952a1e4d0938e5c2c038fd08a54016cf0d2457`.
  Đây là nhãn kịch bản do người triển khai định nghĩa **trước khi chạy**, không
  phải đánh giá độc lập, người dùng thật hoặc hành vi đã đo. Không tune trọng số
  theo các nhãn sau khi xem kết quả.
- So sánh chính Ranker thật: Knowledge (điểm theo tín hiệu suy luận từ hồ sơ
  được cung cấp), Content (cosine metadata), Hybrid (cosine .30, weakness .25,
  goal .20, history .15, due .10; chuẩn hóa lại các feature có bằng chứng).
  Ba phương pháp dùng cùng tập eligible, không thay bộ lọc.
- Precision@3 = số item grade ≥2 trong Top-3 chia 3 (kể cả khi pool nhỏ hơn 3).
  Recall@3 = số item phù hợp trả về chia tổng item grade ≥2 trong pool.
  NDCG@3 dùng gain 2^grade−1 và chiết khấu log vị trí, chuẩn hóa theo thứ tự lý
  tưởng. Hồ sơ không có item eligible không được tính 0/0 hay gán điểm hoàn hảo.
  Báo trung bình macro trên 8 hồ sơ có candidate.
- Mỗi method chạy lại khi đảo thứ tự toàn bộ catalog để kiểm tính xác định. Probe
  TypeScript so Top-K IDs với report Python trên đầy đủ 27 cặp profile/method
  (9×3), không gọi endpoint hoặc provider.

## Kết quả lần chạy thực tế

Python 3.12.16, scikit-learn 1.8.0. Kết quả lấy trực tiếp từ
[report JSON có hash đầu vào/engine](../offline_recommendation/results/scenario_benchmark.synthetic.json).

| Phương pháp | Precision@3 | Recall@3 | NDCG@3 | Hồ sơ có gợi ý | Vi phạm eligible | Lệch khi đảo input |
|---|---:|---:|---:|---:|---:|---:|
| Knowledge | 54,17% | 79,17% | 0,7932 | 8/9 | 0 | 0 |
| Content/cosine | 58,33% | 87,50% | 0,8763 | 8/9 | 0 | 0 |
| Hybrid | 58,33% | 87,50% | 0,8846 | 8/9 | 0 | 0 |

| Nhóm | Số hồ sơ chấm | Knowledge NDCG@3 | Content NDCG@3 | Hybrid NDCG@3 |
|---|---:|---:|---:|---:|
| Cold-start | 4 | 0,5864 | 0,8373 | 0,8373 |
| Returning | 4 | 1,0000 | 0,9153 | 0,9318 |

Hybrid và Content cùng Precision/Recall trong dữ liệu kỹ thuật này. Hybrid nhỉnh
hơn về thứ tự (NDCG +0,00824 so với Content, +0,09138 so với Knowledge), nhưng
Knowledge tốt hơn trên nhóm returning. Không kết luận Hybrid tối ưu ở mọi nhóm,
không chuyển thành tỷ lệ hài lòng/hiệu quả học tập. Tập nhỏ chỉ có vocabulary và
grammar, goal tags chồng lấn; không đại diện đầy đủ 4 kỹ năng, CEFR/IELTS thực
hoặc lượt sử dụng. Số liệu latency ở benchmark cũ là một thí nghiệm khác, không
trộn với số này. Có 0 người học thật tham gia.

## Chạy lại

Từ repo root, môi trường Python có requirements của `offline_recommendation`:

```sh
python -B -m offline_recommendation.scenario_benchmark --output /tmp/studydeck-rec-scenarios.json
python -B -m unittest offline_recommendation.test_engine offline_recommendation.test_scenario_benchmark -v
node tool/verify_recommendation_scenario_parity.mjs
```

Node 24+ hỗ trợ import TS thuần; probe không tạo server. Report không có dữ liệu
cá nhân. Regression test kiểm oracle thiếu/thừa/không hợp lệ bị từ chối, provenance
không được giả danh nhãn độc lập, công thức bằng tay, rỗng không đo, và tái lập
ranking/metrics đã lưu. Lần chạy 23/12: **33/33 Python tests** và **27/27 cặp
TypeScript/Python Top-K** đạt. Không phải kiểm tích hợp endpoint thật.

## Đường tích hợp nhỏ khi metadata đủ điều kiện

1. Chuẩn bị manifest học liệu được chủ sở hữu/curator xác nhận theo ID và
   revision/payload hash; chỉ đưa các bài có route hiện hữu, duration/prerequisite
   đã xác minh, quyền sử dụng, trạng thái approved, access hiện tại. Không tự
   chuyển level tự khai/IELTS thành CEFR đã đo và không gán thời lượng mặc định.
2. Dùng nguồn mục tiêu/thời gian hiện tại sau #86; adapter trusted chỉ truyền
   tín hiệu thực đã có provenance cho Ranker. Unknown khác 0; không suy
   preference thành weakness. Khi chưa biết level, giữ giới hạn A1 theo spec.
3. Giữ ưu tiên Học tiếp và Ôn đến hạn trước. Khi không có hai hành động đó, xếp
   hạng các bài thật đã qua contract; ánh xạ output về route hiện có theo ID.
   Nếu không có eligible item, dùng rule/manual hiện hữu một cách minh bạch,
   không tạo bài giả. Không bật endpoint/config trong PR này.
4. Đánh giá theo cùng eligible pool, dùng reviewer độc lập và nhãn 0–3, sau đó
   thu impression/click/completed với consent, stable exposure ID và version.
   Chỉ quyết định chuyển người học thật sang Hybrid sau khi kiểm isolation,
   quyền truy cập, mapping ID, fallback và kết quả phân nhóm. Không coi số liệu
   giả lập ở trên là bằng chứng người dùng thật.
