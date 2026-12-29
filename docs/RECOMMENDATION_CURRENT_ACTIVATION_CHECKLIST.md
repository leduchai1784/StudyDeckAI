# REC-01 — nghiệm thu live và lộ trình bật Hybrid đúng chứng cứ

29/12/2026 | đối chiếu main `2627e7b1b0e07fc57746052ba3302b1f2bc5a8aa`. **Không bật Hybrid, không thay dữ liệu/quyền/secret, không tạo endpoint trong đợt kiểm tra này.**

## 1. Kết quả hiện tại và khoảng trống

- AAA kiểm tra giao diện Web hiện hành: **Tìm bài gợi ý → CEFR A1 (lý do chưa làm bài đầu vào) → bộ 40 từ → lật thẻ Young → quay lại được**. Đây là nghiệm thu điều hướng/học liệu và quy tắc cold-start, không phải nghiệm thu Hybrid.
- `RecommendationService.suggest` ưu tiên không chen vào học tiếp/ôn đến hạn, xét kết quả gần đây theo đúng nguồn, sau đó đề xuất bằng `EntryCheckRecommender`, `CefrStarterResolver`, `IeltsStarterResolver` và catalog hiện hành. UI nói đúng: “Xếp hạng do AI chưa khả dụng”.
- Engine `supabase/functions/_shared/recommendation.ts` đã có Knowledge, Content, Hybrid; trọng số Hybrid .30 nội dung/.25 yếu điểm/.20 mục tiêu/.15 lịch sử/.10 đến hạn, chuẩn hóa lại phần có chứng cứ. `recommendation_evidence.ts` kiểm metadata duyệt, revision, quyền theo request trước scorer. `supabase/functions/recommendation/` chỉ có hai file test, chưa có endpoint phục vụ thực, adapter snapshot có thẩm quyền hoặc registry curator được kiểm chứng.
- Theo kết quả **kiểm kê live read-only của AAA ngày 29/12**, 10/10 course còn trạng thái review pending, 894 word riêng lẻ approved; chưa có đơn vị thỏa đầy đủ phê duyệt course + lesson + word. Không suy ra các luồng tham khảo/thực hành được cấp phép hiện tại phải tắt; cũng không đồng nhất khả năng mở bài hoặc phê duyệt word với phê duyệt ranking toàn đơn vị. Audit 23/12 của sáu namespace cũ là phạm vi khác: 94 đơn vị, 0 đủ metadata bằng chứng, 31 duration khai báo 120–672 phút, 63 thiếu duration dương, 0 explicit prerequisites. Không gọi số cũ là kết quả DB hôm nay.
- Chạy lại Node v24.24.0 trên sáu file nguồn/fixture tải đúng Git blob SHA từ main trên: `node --test tool/recommendation_evidence_test.mjs`: **8/8 đạt**. `node tool/audit_recommendation_evidence.mjs` trên snapshot lưu trong repo: 94 evaluated, 0 admitted, 94 blocked; không đọc DB live/người học. Positive fixture đã chứng minh gate → Ranker vẫn chặn thiếu prerequisite, vượt time budget, cold-start sai level; không cần viết lại scorer. Đây là kiểm thử kỹ thuật, không phải hiệu quả học tập.

**Quyết định:** giữ nút gợi ý theo quy tắc đang hoạt động. Không truyền raw catalog flags vào ranker, không dùng dữ liệu synthetic làm kết quả live, không gọi đây là “AI ranking”.

## 2. Chọn đúng đơn vị có thể chứng minh trước

| Thứ tự | Nguồn/điểm vào có sẵn | Chứng cứ cần tiếp theo |
|---|---|---|
| 1 | CEFR A1 hiện mở từ `combined-cefr-A1`, `/ielts-topic` | Xác định danh sách 1–2 source summary thực tế, UUID course/lesson, revision/payload hash, exact word IDs/hash và thứ tự. A1 live 40 từ khác deck A1 gốc 30 từ trong snapshot; không chấm một UUID cũ rồi mở bộ ghép 40 từ. Tạo contract composite có phê duyệt và định danh/revision ổn định, hoặc adapter mở đúng source UUID (không đổi tiến độ/id hiện tại). Duyệt nội dung, quyền, level, duration và prereq cho chính đơn vị được mở. |
| 2 | Grammar Nouns `grm_02_nouns`, phần `grm-nouns_sub_1` … `sub_6` có 49/54/45/49/43/100 câu theo manifest | Chọn tối thiểu 2 phần phù hợp cùng learner goal. Dùng `GrammarNounsAssessmentService.checkSection` / RPC `get_grammar_nouns_section` đọc-only dưới đúng tài khoản QA để so public projection, fingerprint, release và audience. Nouns có contract chấm điểm chính xác không tự chứng minh curator/level/prereq/ranking rights. Gate REC-01 hiện chưa nhận ID subsection ngoài UUID lesson; nếu muốn đề xuất phần độc lập cần contract ID nguồn thật, revision, mapping và phê duyệt độc lập; không chế UUID. |
| 3 | IELTS `IeltsStarterResolver` / `/ielts-topic`: exact topic summary có collection/courseId/lessonId | Chọn 2 topic hiện có với chính xác source/word set được duyệt đầy đủ, không preview. Xác minh quyền, CEFR thật (không lấy IELTS band làm level), duration/prereqs và mapping exact route. |
| Sau | Reading server-exact, Current Dictation, các nguồn khác | Giữ logic review hiện tại. Chỉ bổ sung namespace/candidate type sau khi contract nguồn và quyền độc lập được nghiệm thu; không đưa nội dung authored archive đã bỏ khỏi app vào pool. |

Không cố có Top-K khi chỉ một item đủ điều kiện; một item duy nhất là đề xuất hợp lệ theo quy tắc chứ chưa có so sánh thứ hạng.

## 3. Hồ sơ curator cho **mỗi** candidate (chưa nhập DB)

Registry trusted/server-side tương lai cần bind toàn bộ evidence với `content_id`, `content_type`, `source_payload_sha256` và nguồn canonical; `VerifiedField<T> = {status: "verified", value: T, reference: string}` theo module hiện có. Không lấy metadata từ body do client gửi. Trước khi ghi verified cần lưu tham chiếu quyết định có người chịu trách nhiệm, thời điểm/version và nguồn kiểm, không raw answer key hay dữ liệu cá nhân.

| Trường | Cách xác minh cụ thể |
|---|---|
| Identity/inventory | UUID nguồn hiện có, namespace, source id, SHA-256 nội dung thực canonical, release state và source review status; kiểm cùng ID/hash giữa inventory, curator và access; composite/subtopic phải có contract riêng trước. |
| `review_status`, `rights_verified`, `expert_approved` | Owner xác nhận phạm vi quyền dùng trong Recommendation; người đánh giá chuyên môn duyệt toàn bộ unit và level/metadata. Pending/unknown không tự đổi; approval word/score-release không thay toàn bộ quyết định. |
| `usable`, `app_ready` | QA mở đúng unit từ catalog và route thật trên exact revision, kiểm có nội dung, không preview bị khóa, kết quả/Back phù hợp, không dùng fixture để kết luận live. |
| `level` A1…C2; `skills/topics/goals` | Người duyệt định nghĩa/mapping tags có version từ mục tiêu học thật. Không suy title, độ khó IELTS hoặc số câu thành CEFR. Unknown giữ null/không cung cấp feature. |
| `minutes` | Thống nhất định nghĩa hoàn thành unit trước rồi đo theo mục 4. Chỉ ghi positive duration khi có phương pháp và review; không bịa từ số từ/câu hoặc quỹ học ngày. |
| `prerequisites` | Chuyên gia liệt kê các ID nền tảng đã chứng minh cùng contract mapping; kiểm tồn tại, không self-reference/lặp/cycle. Mảng rỗng phải được xác nhận rõ “không cần bài trước”, thiếu field là unknown. Không tự dùng thứ tự catalog. |
| `duplicate_group` | Chỉ nhóm trùng được curator nhận diện đúng identity; không gom bằng tiêu đề. |
| `RequestAccessEvidence` | Server xác minh RLS/audience cho đúng authenticated request, identity/hash và revision hiện tại, không persist như flag chung. Tại click revalidate source và owner/session generation; drift/refusal → không mở và trở về catalog. |

## 4. Thời lượng hoàn thành khác quỹ học ngày

Mục tiêu 5/10/15/30 phút là **thời gian hoạt động học thực trong ngày**, không bắt buộc mỗi bài dài đủ 30 phút. `StudyTimeLedger.today` đo tổng thời gian ngày; không có thời lượng hoàn thành từng unit. `GrammarTimeboxService` và `VocabularyPracticeTimeboxService` hiện là đường phân bổ quỹ phút/tiếp tục, không dự đoán thời gian làm xong.

- Nếu cần strict REC-01 `minutes`: chốt unit/version và điều kiện kết thúc (ví dụ hoàn thành tất cả mục bắt buộc/check thật), ghi thời gian monotonic active của **chính unit** từ lúc vào tới lúc hoàn thành, cộng phiên resume, loại idle/background/loading/score-only và thời gian ngoài unit. Không lấy hiệu hai tổng ledger theo ngày khi có hoạt động khác. Chỉ test với QA consented, không tự gửi raw learner telemetry. Đề xuất pilot tối thiểu 5 lần hoàn thành độc lập trên mỗi unit; ghi số lần hoàn thành vs bỏ dở, median/P95 và method/version, expert kiểm trước khi dùng ước lượng. Đây là protocol đề xuất, chưa có số đo mới; 5 mẫu chỉ để đánh giá feasibility, không phải bằng chứng hiệu quả học.
- Nếu muốn Hybrid **timebox**: phải tạo hợp đồng/policy riêng được duyệt (không gọi strict `rank(...max_minutes)` rồi bỏ duration gate). Quỹ phút là actual remaining daily allowance, `estimated_completion_minutes` có thể null; chỉ nhận exact eligible source đã kiểm quyền/curator/level/prereq, có thể pause/resume hoặc luyện đoạn ngắn và giữ progress, không hứa hoàn thành. `GrammarTimeboxService.revalidateResume` cung cấp proof draft + public projection + server exact access cho **resume**; `choose` hiện chỉ chọn candidate public exercise/đọc draft, không phải authority cho ranking. `VocabularyPracticeTimeboxService.revalidate` giữ exact checkpoint, map word IDs và hash. Dùng các proof này sau khi có curator approval, không nới ACL chấm điểm hoặc miễn các field khác. Nếu chưa đủ evidence thì giữ timebox quy tắc hiện có; không tạo feature/score bằng cách giả duration.

## 5. Từ profile thật đến shadow ranking không phá app

1. Giữ học tiếp/ôn đến hạn trước. Đọc profile đúng owner hiện tại: `RoadmapPreferencesService` cho goal/skills, `StudyTimeLedger` cho quỹ còn lại; mapping goal/version rõ ràng, không suy weakness từ priority hay đổi survey thành trình độ đã hiệu chuẩn.
2. `Profile.level` unknown → cold-start A1 theo ranker hiện có. `weaknesses` chỉ từ kết quả có provenance và phép hiệu chuẩn trên kỹ năng/đơn vị tương ứng, không lấy score khác loại thành điểm yếu; `completed/in_progress/due_at` chỉ từ receipt/checkpoint/SRS gắn đúng canonical candidate/current revision. Thiếu feature thì omitted/null, không gán 0; không coi data hỏng là chưa học.
3. Trusted server load exact catalog, curator proof, fresh request access → `prepareRecommendationCandidates` → eligible `rank` trên cùng pool cho Knowledge/Content/Hybrid. Zero eligible, <2 comparable candidate, stale lease, missing evidence hoặc no scoring evidence → giữ deterministic UI/fallback, không hiển thị score giả. Trước render/click đối chiếu route identity + membership/source hash và fresh owner; không dùng kết quả rank cấp quyền truy cập.
4. Shadow/offline lần đầu: chọn cùng 2+ đơn vị thật nếu đã được phép; profile synthetic để test contract **gắn nhãn**. Tách nhãn relevance 0–3 do reviewer độc lập lập trước output, frozen candidate pool/query/reference labels; so Precision@3/NDCG@3, coverage, vi phạm eligibility=0, stable input-order, latency P50/P95. Nếu pool nhỏ ghi rõ denominator; không biến technical benchmark thành kết quả người học thật. Chỉ chạy live shadow với consent/privacy và không persist raw data khi chưa được duyệt.
5. Khi đúng source/metadata/runtime adapter, riêng auth/consent, atomic revocation và route guards qua kiểm thử thì mới đề xuất endpoint default-off, kiểm signed-in QA/denied/revoked, fresh one-item/multi-item/no-item/failure, không provider LLM bắt buộc. Cần chốt owner approval trước release/DB changes. Rollback = tắt endpoint/UI capability, quay về `RecommendationService` deterministic, không xóa receipt.

## 6. Handoff quyết định trước lần triển khai tiếp

- Catalog owner/curator: chọn **một nhóm 2+ unit** cụ thể (ưu tiên CEFR A1 composite contract hoặc 2 Nouns subsection cùng goal), xác nhận quyền và review từng unit.
- QA: đo completion duration theo protocol; nếu không thích strict duration, xin duyệt policy timebox riêng, không đi vòng strict gate.
- Backend: xác minh UUID/revision/mapping, registry proof/per-request access, không đưa raw flags từ client/deck title; chưa tạo endpoint.
- AAA: test lại live cold-start/rule, duyệt shadow & release chỉ sau khi các mục trên có bằng chứng. Không cần người dùng gửi key/password hoặc dữ liệu học cá nhân.

Nguồn mã/tài liệu: [RECOMMENDATION_EVIDENCE_GATE.md](RECOMMENDATION_EVIDENCE_GATE.md), [RECOMMENDATION_LIVE_METADATA_AUDIT.md](RECOMMENDATION_LIVE_METADATA_AUDIT.md), [RECOMMENDATION_SCENARIO_BENCHMARK.md](RECOMMENDATION_SCENARIO_BENCHMARK.md), [ranker](../supabase/functions/_shared/recommendation.ts), [evidence adapter](../supabase/functions/_shared/recommendation_evidence.ts), [test](../tool/recommendation_evidence_test.mjs).
