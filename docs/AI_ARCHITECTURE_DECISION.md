# Quyết định kiến trúc AI — chờ owner phê duyệt

Ngày kiểm tra nguồn: **13/12/2026**. Active **Phase 2**, chưa DONE. Đây là đề xuất kiến trúc cho các phase sau, không phải triển khai hay bằng chứng AI đang hoạt động.

**Khuyến nghị B: Supabase Edge Functions là AI Gateway production duy nhất**, dùng TypeScript/Deno, Supabase Auth/Postgres/Storage hiện có và Gemini API. Không host thêm Python backend. Giữ nguyên FastAPI và tests như tài sản kiểm chứng bảo mật local/lịch sử; không vận hành hai gateway production. Không train LLM/deep learning, không cần LangChain/microservices/Redis riêng cho MVP.

## Bằng chứng hiện trạng

Đã đối chiếu AGENTS/root PROJECT_CONTEXT, SECURITY, PHASE2_COMPLETION_REPORT, `backend/gateway.py`, tests/manifests/README, Flutter `AiGateway`, Supabase integration và migrations. Context là yêu cầu đích, không phải tính năng đã xác minh.

- `backend/gateway.py:create_app/Verifier`: FastAPI **diagnostic-only**, không provider adapter, chưa có dịch vụ deploy. Readiness unavailable; không phải AI API hoàn chỉnh. Dependencies Python đã pin, không chạy trực tiếp trong Deno.
- 61 ca kiểm thử local đã báo PASS, có RSA/ES256 ký thật tại local nhưng JWKS transport/provider probes giả lập; **chưa xác minh JWT thực do Supabase cấp**. Không chạy lại tests trong audit tài liệu này.
- `docs/phase2_jwks_probe.json`: public JWKS project hiện tại HTTP 200, khóa EC/ES256; đây chỉ là metadata, không phải user-token acceptance. `tool/verify_gateway_identity.py` là công cụ kiểm tra read-only đã có.
- `lib/features/ai_tutor/services/ai_gateway.dart`: production `AiGateway.disabled`, timeout 30s, test transport riêng, kiểm tra đổi account, thành công yêu cầu envelope `output`. Diagnostic Python trả `status`, **không tương thích trực tiếp** contract AI thành công Flutter.
- Initial migration có `document_chunks.embedding extensions.vector(1536)` và owner RLS; không đồng nghĩa có approved knowledge corpus, retrieval RPC/index, embedding pipeline hay RAG. Ba migration onboarding/integrity/catalog vẫn là tài sản phải review theo Phase 3, không tự apply.
- Rotation khóa LLM lộ trước đây: **OWNER_CONFIRMED**, không phải provider independently verified. Giữ nguyên attestation này.

## So sánh lựa chọn

| Tiêu chí | A — FastAPI host online | B — Edge Functions production duy nhất |
|---|---|---|
| Tận dụng source | Giữ nguyên phần lớn Python verifier/schema/middleware; vẫn phải viết adapter, DB quota, deployment | Viết boundary TS mới; tái dùng đặc tả/ca kiểm thử, không copy Python |
| Vận hành | Thêm hosting, TLS/domain/config/logs/process/update; phụ thuộc nhà host chưa chọn | Cùng project Supabase đang dùng; ít đầu mối vận hành hơn |
| Chi phí | Provider + Supabase + hosting chưa định giá; free host có thể sleep/giới hạn | Provider + quota Supabase; không thêm server subscription, không bảo đảm miễn phí |
| Nặng CPU/media | Linh hoạt hơn nếu mua tài nguyên/worker, chưa có hiện tại | Hợp orchestration I/O, không hợp OCR/transcode/model inference local |
| Auth/security | Boundary local tốt, vẫn thiếu token thực và vận hành online | SDK Auth/RLS thuận tiện, vẫn phải port/test đầy đủ và xác thực user ở handler |
| Quota/idempotency | Map hiện tại chỉ một process, không đủ production | Map mỗi isolate cũng không đủ; dùng giao dịch Postgres atomic |
| RAG/recommend/agent nhỏ | Khả thi, không cần Python nếu chỉ gọi API/SQL | Khả thi cùng API/SQL; tiết kiệm công bảo trì lâu dài |
| Phù hợp đồ án | Chọn nếu có nhu cầu Python/native worker thật, chưa thấy nhu cầu bắt buộc | **Ưu tiên** vì ít hạ tầng, một sinh viên/nhóm nhỏ, dữ liệu vừa phải |

Chọn B không phải “Edge miễn phí nên mọi AI miễn phí”. Lợi ích là giảm dịch vụ phải quản lý. Nếu sau này profiling chứng minh CPU/media vượt giới hạn, owner quyết định một worker offline/batch riêng; không dựng backend thứ hai dự phòng ngay bây giờ.

## Tài nguyên và giá đã tra cứu

Các số sau là giá công bố, không phải quota tài khoản đã nghiệm thu; USD, chưa thuế. Kiểm tra lại trước triển khai.

| Phạm vi | Giới hạn hiện hành và hệ quả |
|---|---|
| Edge runtime | RAM 256 MB; CPU 2s **mỗi worker**, không gồm async I/O; Free walltime 150s, paid 400s; request idle 150s. Bundle CLI 20 MB, server-side 5 MB; Free tối đa 100 functions. Không coi walltime là thời gian CPU được phép. [Limits](https://supabase.com/docs/guides/functions/limits) |
| Invocation | Free 500.000 lượt/tháng; paid vượt quota $2/triệu, trang Free không cung cấp overage. Không coi giới hạn Free là cơ chế tính tiền tự mở rộng. [Pricing functions](https://supabase.com/docs/guides/functions/pricing) |
| Supabase Free | DB 500 MB, Storage 1 GB, egress 5 GB và cached egress 5 GB, 50.000 MAU; project có thể pause sau một tuần không hoạt động. “Unlimited API requests” không bỏ quota Edge/DB/egress. [Pricing](https://supabase.com/pricing) |
| Media Storage | Free global upload tối đa 50 MB/file; bucket có thể thấp hơn. Đây **không phải** HTTP body limit của Edge. [Storage limits](https://supabase.com/docs/guides/storage/uploads/file-limits) |
| Gemini ví dụ giá | Trang giá còn liệt kê `gemini-2.5-flash-lite`: paid text/image/video input $0,10/triệu token, audio $0,30, output $0,40; `gemini-embedding-001` input $0,15/triệu token. Standard free được liệt kê cho các mục này; model cuối phải kiểm tra availability/deprecation/account. [Gemini pricing](https://ai.google.dev/gemini-api/docs/pricing) |

Ví dụ thuần text theo giá trên: 1.000 lượt, mỗi lượt 2.000 input + 500 output token ≈ **$0,40**, chưa embeddings, audio, thinking phát sinh, tool/search, retry, lưu trữ/egress; không phải báo giá hay quyền chi tiền. Free tier có điều kiện xử lý dữ liệu khác paid; không gửi dữ liệu cá nhân nhạy cảm trước khi review consent/terms. [Giá và chính sách free/paid](https://ai.google.dev/gemini-api/docs/pricing).

Gemini quota là RPM/TPM/RPD theo project/model/tier/account, không theo mỗi API key; nguồn chính thức yêu cầu xem **active limits trong AI Studio**, không cam kết capacity. Không điền một con số RPM “free” nhớ từ trước, không bảo đảm zero cost. Owner kiểm tra model, region, billing state và quota thực, đặt budget rồi mới cho phép request. [Rate limits](https://ai.google.dev/gemini-api/docs/rate-limits).

Trang Edge limits được kiểm tra không công bố một numeric request-body/response-stream cap chung: không lấy bundle 20 MB làm upload cap. Gateway tự áp body/header/token/output cap; media đi private Storage, gateway nhận object ID đã kiểm owner. Streaming cần kiểm proxy/client cancellation, tổng byte, deadline và budget; gửi chunk không làm mất walltime. MVP nên JSON hữu hạn dưới 30s vì Flutter hiện chưa có streaming transport.

## Ranh giới bảo mật phải giữ khi port

Auth handler nhận **user access JWT**, không coi publishable key là user. Theo tài liệu hiện hành `withSupabase({auth:'user'})` cung cấp client theo caller RLS; `getClaims` có thể xác minh asymmetric signature qua JWKS. Pin phiên bản SDK và kiểm đúng issuer `https://sxrbxlsuuqidjrpgzxwb.supabase.co/auth/v1`, audience, exp/iat/nbf hữu hạn, role/nonanonymous, UUID sub, algorithm allowlist ES256/RS256; tuyệt đối không tin `jku`/body user_id. Cache outage vẫn 503, token sai 401. [Auth patterns](https://supabase.com/docs/guides/functions/auth), [getClaims](https://supabase.com/docs/reference/javascript/auth-getclaims).

**Không chỉ dựa `verify_jwt` platform**: tài liệu hiện hành mô tả hỗ trợ asymmetric nhưng compatibility còn chấp nhận API key; handler vẫn phải xác minh user/authorize. Giữ platform check cho user endpoint theo SDK/CLI thực tế; không tắt để “sửa 401”. JWT signature hợp lệ không chứng minh consent hay session chưa bị revoke; thao tác quan trọng cần kiểm authorization/consent/session phù hợp. [Auth headers/platform check](https://supabase.com/docs/guides/functions/auth-headers).

Quota production dùng Postgres trên **cùng project**: transaction reserve user/project allowance + idempotency unique `(subject, operation, key)` + payload hash + trạng thái pending/completed/uncertain, settle usage theo token thực. Giới hạn token/output/media/tool/lượt/ngày; atomic check-and-reserve trước provider. Timeout không tự refund nếu charge chưa rõ; không hứa exactly-once upstream khi provider không hỗ trợ. Duplicate không tạo charge mới; log chỉ request ID/mã lỗi/thời lượng. Nếu cần privileged ledger RPC, quyền tối thiểu và scope server; không mở arbitrary SQL/service-role cho Flutter.

Đây là **thiết kế, chưa có schema/RPC/triển khai**. Không bật paid operation trước durable atomic budget/idempotency được chấp thuận. Zero retries mặc định; sau này chỉ retry tác vụ an toàn có deadline và budget. Quota memory hiện tại không thể đưa nguyên sang production, dù chọn A hay B.

## Ba AI trọng tâm khả thi ở phase sau

| Chức năng | MVP khả thi không train model | Điều kiện trước khi triển khai |
|---|---|---|
| Recommendation | Lọc approved/eligible; rules cold-start + content-based cosine/metadata/TF-IDF; dùng level, mục tiêu, thời gian, lịch sử thật, SRS. Không cần LLM cho ranking | Learning data đúng owner và đủ metadata; baseline/version; Precision@K/NDCG/coverage trên nhãn thật |
| RAG Tutor | Gemini Embedding API → pgvector top-k có scope → Gemini trả câu trả lời kèm nguồn; từ chối khi thiếu evidence | Nội dung có license/approval, chunks/version/source; retrieval RPC/RLS; chống injection và kiểm citation |
| Learning Agent | Gemini Function Calling đề xuất typed tools; server whitelist/validate/authorize thực thi, trả observation; giới hạn ví dụ 3 vòng/5 tool calls và tổng deadline/budget | Tools đọc dữ liệu thật trước; mutation quan trọng cần user confirm, audit/idempotency; không unrestricted SQL/URL hay “model tự có quyền” |

Function Calling là cơ chế model sinh đề nghị gọi hàm, không tự tạo authorization hay database tools cho đồ án. JS/REST đủ cho vòng điều phối nhỏ, không cần huấn luyện/agent framework riêng. [Gemini Function Calling](https://ai.google.dev/gemini-api/docs/function-calling).

**Embedding:** `gemini-embedding-001` text vẫn được tài liệu hỗ trợ, mặc định 3072, chọn output 1536 để khớp cột hiện có; giới hạn text input 2048 token nên chunk phải nhỏ hơn sau tokenization. Model mới `gemini-embedding-2` đa phương thức không bắt buộc cho MVP. Dùng cùng model/version/dimension/task type cho corpus/query; embedding-001 reduced dimensions cần normalization phù hợp; không trộn vector cũ không rõ model. Lưu provenance trước re-embed, không overwrite mù. [Embeddings](https://ai.google.dev/gemini-api/docs/embeddings).

1536 chiều tương thích index vector HNSW giới hạn thông thường 2000; 3072 không nhét được cột vector(1536), và index vector cần phương án halfvec hoặc giảm chiều tùy extension/version. Chọn 1536 tránh thay schema chiều vội; xác minh pgvector thực trước index. Corpus nhỏ có thể exact scan trước, đo latency rồi thêm index. 10.000 × 1536 × 4 bytes ≈ 61 MB vector thô, chưa text/index/row overhead trong DB Free 500 MB. [HNSW/vector limits](https://supabase.com/docs/guides/ai/vector-indexes/hnsw-indexes).

Ingestion không chạy toàn corpus trong request chat: xử lý chunk nhỏ, checkpoint/job id/dedup/retry budget; parser/OCR/transcode nặng chạy batch local được phê duyệt, không thành Python web backend. `waitUntil` vẫn bị giới hạn runtime, không phải durable queue/unlimited background. Khi cần queue dùng Postgres jobs/Queues trên cùng nền tảng sau review, không tự thêm Redis/Cloud project. [Background tasks](https://supabase.com/docs/guides/functions/background-tasks).

SRS: giữ SM-2 đang có trong `FlashcardService`, kiểm tính đúng và history ở Phase 8. Nếu chọn FSRS, dùng thư viện có sẵn như MIT `ts-fsrs`, pin/test và migration có version; không tự viết model/optimizer, không thay thuật toán đang chạy trong Phase 2. [ts-fsrs](https://github.com/open-spaced-repetition/ts-fsrs).

Writing khả thi bằng Gemini text + rubric/schema/evidence, nhưng chỉ feedback/ước lượng, không IELTS score chính thức. Speaking cần audio thật, consent, MIME/duration/size validation, transcript và chấm có kiểm chứng; không suy pronunciation từ transcript đơn thuần. Gemini nhận audio; inline tổng request tối đa 20 MB, file lớn hơn dùng Files API; không coi đó là cap gateway. Không đưa base64 lớn qua chat endpoint; audio ngắn/private Storage/server upload có scope. Độ chính xác pronunciation hoặc realtime cần đánh giá/API chuyên biệt sau, không hứa sẵn có. [Audio API](https://ai.google.dev/gemini-api/docs/audio).

## Giữ nguyên, port và ước lượng

Giữ **nguyên** backend Python/manifests/61 tests, Flutter fail-closed/error/parser/account-switch tests, migrations và docs lịch sử; scripts Python admin/offline vẫn được dùng đúng quyền. Không xóa FastAPI. Giữ các invariant bằng đặc tả tests: signed token, forged owner, malformed/oversized input, safe logs, JWKS outage, duplicate concurrent, timeout/rate. Tests pytest không chạy trong Deno: phải tạo ca tương đương TS/Deno và chạy độc lập, không đổi nhãn 61 tests thành “Edge PASS”. Provider mock vẫn chỉ chứng minh boundary.

Ước lượng **giờ kỹ thuật tập trung**, một người biết Dart/Python và TS cơ bản, quyền Dashboard/token sẵn, không tính thời gian chờ owner/OAuth/debug cloud; không phải deadline cam kết:

| Gói công việc tương đương | A | B |
|---|---:|---:|
| Boundary/auth/tests diagnostic + chuẩn bị host/runtime | 8–16h (tận dụng Python) | 16–28h (port + học Deno + tests) |
| Durable quota/idempotency/budget + concurrency/security tests | 16–28h | 16–28h |
| Một provider adapter allowlist + output contract + integration | 8–16h | 8–16h |
| Release/config/logging/manual smoke, khi được duyệt | 8–16h | 4–8h |
| Tổng cơ sở gateway production nhỏ, **không gồm tính năng AI** | **40–76h** | **44–80h** |

B không được hứa viết nhanh hơn tức thì; port có chi phí thật, bù lại giảm hosting lâu dài. Phạm vi Phase 2 diagnostic-only nếu owner duyệt B chỉ gồm dòng boundary, không tự làm ledger DB/provider/release. Sau prerequisites nội dung/data: recommendation MVP 16–32h; RAG nhỏ 24–48h; agent 24–48h; chưa gồm thu thập/license/evaluation dataset, Writing/Speaking/UI/device. Các ước lượng do người audit đưa ra, không phải số liệu vendor.

Mandatory manual dependencies: owner duyệt B và phạm vi; chốt AI Studio model/quota/data policy/budget; cấp secret qua Dashboard, không chat/repo; cung cấp authorized session local để kiểm ES256 JWT thật; duyệt migration/backup/RLS/ledger ở phase tương ứng; duyệt deployment trên **duy nhất sxrbxlsuuqidjrpgzxwb** khi sẵn sàng. Local Docker hiện chưa khả dụng: Deno unit tests vẫn thiết kế được, full Edge local/deployed acceptance chưa có; không lấy mock làm live PASS.

Phiên này chỉ tạo báo cáo này; không sửa application/backend/dependency/config/migration, không deploy/provider request/cost/commit/push. Nguồn official được mở trực tiếp ngày trên; Gemini docs một số URL chuyển sang `aistudio.google.com/docs`, dùng nội dung redirect hiện hành. Phase 2 vẫn active/PARTIAL. **Dừng chờ owner phê duyệt kiến trúc B; chưa bắt đầu port hay phase tiếp theo.**
