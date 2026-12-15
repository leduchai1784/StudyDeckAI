# REC-01 — Hybrid Recommendation MVP offline

Ngày 2026-12-15. **IMPLEMENTED / LOCAL_VERIFIED** cho engine Python độc lập.
Owner cho phép thử nghiệm REC-01 / Phase 10 song song để phục vụ tốt nghiệp;
không đổi thứ tự nghiệm thu chính thức, không đánh dấu Phase 10 DONE.

## Audit và phạm vi dữ liệu

Đã đọc AGENTS, PROJECT_CONTEXT, CURRENT_STATE, ROADMAP, TASKS,
RECOMMENDATION_DATA_READINESS và EXPANDED_VOCABULARY_IMPORT; đọc state của Builder,
Reviewer và quy tắc phối hợp. PROJECT_CONTEXT có bảng phase lịch sử khác roadmap;
giữ REC-01 thuộc Phase 10 theo ROADMAP hiện hành và chỉ thị owner mới nhất.

| Thành phần kiểm tra | Bằng chứng và giới hạn |
|---|---|
| Recommendation | `lib/services/recommendation_service.dart`: class rỗng; giữ nguyên. Engine mới ở `offline_recommendation/engine.py::Ranker` |
| Learning | `lib/services/learning_service.dart::logActivity` lấy owner từ lease/session, chặn correctness client; tìm trong lib chưa thấy call site ngoài khai báo. Không có export sự kiện thật cho thí nghiệm |
| Learner profile | `lib/models/user_profile.dart` chủ yếu thông tin tài khoản; không phải mastery. `LearnerOnboarding` có responses/study_minutes/preferred_skills và kiểm tra owner/consent |
| Learning goals | `lib/features/onboarding/domain/onboarding_questions.dart`, `practice_priority.dart`, `survey_service.dart`: survey/priority tự khai; cần mapping có version trước tích hợp, không đổi target IELTS sang CEFR |
| Placement | `ai_assessment_screen.dart::AiAssessmentScreen` hiển thị unavailable; tên thư mục placement_test không chứng minh có assessment đã validated |
| Progress | `roadmap_progress_service.dart` lưu completed IDs theo UserScopedStorage; `flashcard_progress_service.dart` lưu deck/card/quiz/study stats cục bộ. Chưa có tập đa người dùng với provenance để train/evaluate |
| SRS | `FlashcardProgressService` có lastReviewedAt/nextReviewDue và lịch theo mức nhớ; không coi đó là FSRS/SM-2 đã nghiệm thu. Adapter yêu cầu timestamp có timezone và mapping card → deck đã kiểm chứng |
| Catalog | `cloud_learning_catalog.dart` đọc các namespace, có preview pending; preview không đồng nghĩa eligible. Đọc assets thực và snapshot import cục bộ, không truy vấn Cloud mới |

Snapshot `scratch/expanded-vocab/cli-import/after-1797321607.json` có 95 lesson,
trong đó 94 lesson thuộc 6 namespace Vocabulary/Grammar mục tiêu, bỏ seed khác scope.
`fixtures/inventory.json` giữ hash snapshot, payload hash và mapping UUID Cloud →
source_id; không sao chép learner aggregates hoặc toàn bộ snapshot vào artifact.

| Nhóm | Đơn vị deck/lesson |
|---|---:|
| CEFR gốc | 6 |
| IELTS legacy | 15 |
| IELTS open | 19 |
| Grammar | 31 |
| Expanded topic | 19 |
| Expanded CEFR | 4 |

23 nhóm expanded chứa đúng **15.099 từ**, giữ `pending_review`. IELTS open có
380 word pending, không lấy source_cefr_estimate làm trình độ đã duyệt. Assets
gốc có 180 CEFR + 300 IELTS legacy + 380 IELTS open words, không coi word là lesson.
31 grammar lesson có 168 subtopic với 168 ID duy nhất; cả 168 thiếu durationMinutes
riêng. Lesson duration 120–672 phút, vượt budget hồ sơ thử nghiệm. Chưa đủ bằng
chứng subtopic độc lập/prerequisite/level; không tự tách, cấp ID hoặc đưa chúng vào
candidate set. Không đếm hai lần questions cấp lesson và subtopic.

Chưa tìm thấy báo cáo Vocabulary Data Cleaning mới riêng trong các tài liệu/kho
expanded đã kiểm tra ở phiên này. Checkpoint normalization/import có sẵn không
phải duyệt ngôn ngữ; không suy rằng dữ liệu đã sạch hoặc đã được chuyên gia duyệt.
350 curriculum outlines DRAFT trong worktree dataset không được nhập candidate.
Các import Reading/Listening/Writing/Speaking mới được ghi trong CURRENT_STATE
nhưng ngoài MVP Vocabulary/Grammar này; không trộn count snapshot cũ với Cloud hiện tại.

## Hợp đồng candidate và eligibility

`Candidate` là metadata của deck/lesson/subtopic, không chứa toàn bộ vocabulary
hoặc đáp án bài tập. `content_id` là ID hiện có, không tạo lại; với export snapshot
dùng `lessons.id`, source payload ID được lưu riêng trong inventory. Cặp
`content_type,content_id` định danh item. Các field boolean phải là boolean thật.

Luồng: lấy metadata inventory → khử trùng identity → kiểm tra eligibility → encoding
và features → scoring → sort → khử nhóm trùng đã curate → Top-K. Toàn bộ ba phương
pháp dùng cùng hàm `Ranker.candidates`, không nới bộ lọc cho một thuật toán.

Điều kiện bắt buộc: loại deck/lesson/subtopic được hỗ trợ; review_status=approved;
rights_verified=true; usable=true; app_ready=true; expert_approved=true;
access_allowed=true do trusted adapter xác nhận; CEFR xác định; thời lượng dương xác định;
prerequisites có danh sách explicit (rỗng nghĩa là đã xác nhận không cần);
đã hoàn thành prerequisites; không vượt budget nếu hồ sơ có budget; cách level
người học tối đa một bậc CEFR. Người chưa biết level chỉ được A1. Completed item
chỉ trở lại khi có SRS timestamp đến hạn. Subtopic cần independent_unit=true.
Synthetic content bị loại mặc định; chỉ chạy bằng cờ `--allow-synthetic` rõ ràng.

Adapter snapshot bảo toàn pending và không suy expert approval từ release `ready`
hoặc `owner_authorized_demo`. Cờ rights/usable mặc định false vì chưa có registry
duyệt riêng cho recommendation; đây là **thiếu bằng chứng trong adapter**, không
phủ nhận quyền upload/demo owner đã cấp. Vì vậy hiện **0 item thực eligible**.
Không được đổi flag chỉ để có số liệu; cần curator rà soát metadata và evidence
trên từng item, gắn với payload hash trước khi xuất catalog đủ điều kiện.

ID giống nhau và payload khác nhau làm request lỗi; bản sao giống hệt giữ một.
`duplicate_group` chỉ nhận nhóm tương đương đã được curator xác nhận; không nhóm
theo title hoặc mặt chữ để tránh gộp sai nghĩa. Sorting theo score giảm dần rồi
type, ID tăng dần; không random, không dùng Gemini. K=0/empty trả [];
không thêm fallback bài giả. Đây là recommendation theo phiên, không tự chia lesson
dài thành daily plan hoặc sửa progress.

## Định nghĩa đặc trưng và ba phương pháp

Không train mô hình từ hành vi. `DictVectorizer` tạo one-hot CEFR category và
multi-hot skills/topics/goals. Tên miền token tách riêng để tránh collision.
Vector hồ sơ dùng level tự khai và preferences, vector item dùng metadata thực.
Fit vocabulary trên query + eligible candidates, giữ cả token query chưa có trong
catalog để không tăng cosine giả. Cosine của vector nhị phân không âm nằm trong
[0,1]; query rỗng cho feature missing. Không giả định IELTS là một CEFR level.

| Feature [0,1] | Công thức / missing |
|---|---|
| ContentSimilarity | Cosine(query,item); missing nếu hồ sơ không có token |
| Weakness | Max weakness được cung cấp cho skill item; missing nếu không quan sát skill liên quan. Các weak_skills synthetic nguồn chỉ được biểu diễn self-report=1, không phải điểm assessment |
| GoalMatching | Số goal chung / số goal duy nhất trong hồ sơ; missing nếu một bên không có goal |
| LearningHistory | Giá trị in_progress[content_id] được adapter có provenance cung cấp; observed map rỗng hoặc item vắng =0; map None =missing. Chưa suy diễn mastery hoặc thời gian học |
| ReviewUrgency | Future=0; due: min(1, 0.5 + overdue_days/14), bão hòa sau 7 ngày; map observed không có item=0, map None=missing |

Knowledge-based baseline dùng Weakness/GoalMatching/LearningHistory/ReviewUrgency,
với trọng số tương đối từ cấu hình, sau các rule eligibility. Content-based chỉ
dùng cosine. Hybrid dùng cấu hình `weights.v1.json`, version `rec-offline-v1.0.0`:

`Score = .30 ContentSimilarity + .25 Weakness + .20 GoalMatching + .15 LearningHistory + .10 ReviewUrgency`.

Với phương pháp m và tập feature quan sát A, effective_weight(f)=w(f)/sum(w(A)).
Missing feature có value=null, effective_weight=0, contribution=0. Giá trị thực
đo bằng 0 vẫn tham gia mẫu số; không được coi như missing. Nếu A rỗng, score=0 và
`NO_SCORING_EVIDENCE`, trả eligible items theo thứ tự identity. Điểm giữa những
item có độ đầy đủ metadata khác nhau không phải xác suất relevance được calibrated.
Weights là lựa chọn khởi tạo có version, chưa train, tune hoặc chứng minh tối ưu.

Cold start không có completed/in-progress/due history đã map: dùng profile nếu
có, thêm reason COLD_START. Không có level thì giới hạn A1; không đủ metadata
catalog thì trả [] thay vì tự tạo lịch sử/mục tiêu. Unknown profile time không
được tự coi là 15 phút; duration item vẫn bắt buộc phải biết.

`data.py::onboarding_profile` có mapping version `onboarding-four-question.v1`
theo đúng goal/priority/time labels hiện tại. International certificate map thành
exam, không tự suy thành IELTS. Bốn mô tả level tự khai không được đổi sang CEFR;
priority là preference, không phải measured weakness. Time conflict/legacy60 phút
bị từ chối để review; không chèn history hoặc owner lấy từ request-body user_id.
Đây là adapter offline trên export đã được caller cấp quyền, chưa nối Supabase/app.

## Output và chạy local

`Ranker.rank` trả content_id, content_type, recommendation_score, score_breakdown
(value/effective_weight/contribution cho đủ 5 feature), reason_codes, explanation,
algorithm_version, generated_at UTC và estimated_minutes. Explanation là template
chỉ bật theo contribution dương hoặc cold-start/fallback thực; không có LLM.
Xem `results/example.synthetic.json` — output fixture, không phải gợi ý production.

Chạy từ root bằng Python 3.11 với Scikit-learn theo requirements:

```powershell
python -B -X utf8 -m unittest offline_recommendation.test_engine offline_recommendation.test_readiness -v
python -B -X utf8 -m offline_recommendation --catalog offline_recommendation/fixtures/catalog.synthetic.json --profiles offline_recommendation/fixtures/profiles.synthetic.json --profile-id profile.synthetic.new-learner --allow-synthetic --now 2026-12-15T12:00:00+00:00 --output scratch/rec-example.json
```

## Kế hoạch tích hợp, chưa thực hiện

Readiness/normalization và đề xuất logical units đã có code/output riêng trong
[RECOMMENDATION_READINESS_MVP.md](RECOMMENDATION_READINESS_MVP.md); hợp đồng event,
audit call sites và kế hoạch handoff trong
[RECOMMENDATION_EVENT_CONTRACT.md](RECOMMENDATION_EVENT_CONTRACT.md).

1. Content owner hoàn thiện registry approved/rights/CEFR/duration/prerequisite
   gắn với UUID và payload hash; review 168 subtopic trước mọi tách đơn vị. Giữ
   pending bị loại; policy demo/preview khác recommendation phải được ghi rõ.
2. Sau nghiệm thu identity/consent/RLS, export profile giả danh từ session server,
   không lấy request-body user_id. Map survey codes có version, giữ self-report
   khác assessment. `users`/`learner_onboarding` là các thực thể đang có, không
   tự tạo bảng learner_profiles mới.
3. Sau nghiệm thu progress/events/SRS: adapter đọc records user-scoped, map ID
   thật, timezone, dedup events và freshness. Unknown khác observed-zero. Không
   dùng quiz correctness client hoặc fake behavioral data.
4. Port hàm eligibility/tokens/scoring/tie-break sang TypeScript Edge Function,
   dùng golden fixtures Python để so parity cosine/score/reasons. Cache sparse
   item vectors theo catalog version; chỉ fetch candidate metadata đủ điều kiện,
   không rank 15.099 từ mỗi request. Python hiện rebuild vector cho catalog nhỏ;
   chưa có benchmark tải production/cache.
5. Endpoint authenticated, bounded K/rate limit, server-derived owner, RLS và
   cross-user tests; pin versions. Chưa deploy, không sửa migrations hoặc quyền.
6. Flutter `RecommendationService` gọi endpoint khi các dependency được nghiệm
   thu; typed output/loading/empty/error/retry, offline unavailable rõ ràng. Ghi
   impression/version/candidate context theo consent; test account switch. Không
   bật production AI Gateway hay sửa Home/Auth/UI trong REC-01 offline.

## Đoạn mô tả dùng trong báo cáo tốt nghiệp

Nghiên cứu xây dựng nguyên mẫu Recommendation offline gồm baseline dựa trên tri
thức, lọc dựa trên nội dung và mô hình lai bằng tổng điểm có trọng số. Hệ thống
lọc điều kiện học liệu trước, mã hóa metadata phân loại và đa nhãn thành vector,
tính cosine similarity với hồ sơ, sau đó kết hợp tín hiệu nhu cầu, mục tiêu,
lịch sử và ôn tập khi có bằng chứng. Trọng số khởi tạo được lưu theo phiên bản
và chuẩn hóa lại trên các đặc trưng quan sát được. Mỗi kết quả có phân rã điểm
và lý do truy nguyên được. Nguyên mẫu đã kiểm thử kỹ thuật bằng dữ liệu synthetic;
chưa có relevance labels được chuyên gia độc lập rà soát hoặc dữ liệu hành vi
thật đủ điều kiện, nên chưa kết luận hiệu quả recommendation hay cải thiện học tập.
