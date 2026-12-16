# IPA — luồng luyện nghe và tiến độ

## Sửa bộ đọc IPA sau phản hồi không có tiếng

Native quan sát được stuck “Đang phát…” ở câu1/10, chưa có đáp án; media volume
15/15 và giữ nguyên. Log Android cho thấy cả app, Android Settings và Google TTS
dừng ở “Setting up the connection to TTS engine…”. Không được tính engine
đã phát âm chỉ vì plugin nhận request. Đã mở kiểm tra English US có trong danh
sách giọng; restart riêng TTS không phục hồi kết nối, nên reboot emulator giữ
dữ liệu để phục hồi dịch vụ. Chưa thay dữ liệu Cloud/đáp án nào trong việc này.

Code: IPA dùng TtsService chung, bỏ FlutterTts instance riêng trên cùng channel;
initialization được dùng chung/giới hạn5s và không đánh dấu ready khi lỗi;
checked playback kiểm tiếng Anh, app-volume1/audiofocus, chờ kết thúc tối đa8s;
stop có giới hạn1s. UI bật nghe lại/báo lỗi sau timeout, không mở đáp án như thể
đã nghe thành công. Legacy speak giữ nonblocking completion mode để tránh
IPA để lại cấu hình await cho màn khác. Voice/rate setters không chờ vô hạn.

22 focused tests PASS (3TTS +3IPAflow +16navigation/settings), analyzer sạch26,3s,
debug APK build PASS29,4s/install-rSuccess. Bao gồm missing voice và native
future không hoàn tất, rồi retry; fixture hostWindows gửi text còn Android
gửi focusmap, assertion đã phân biệt đúng. Chưa khẳng định nghe được âm thật
chỉ từ mocked tests; native recovery check đang hoàn tất bên dưới.

## Cloud đã áp dụng theo owner duyệt — 2026-12-16

Owner trả lời “ok” cho đúng migration đã trình. MCP apply_migration SUCCESS,
Cloud ghi ledger `20261216092443 / ipa_practice_progress`. File local đã đổi tên
thành `supabase/migrations/20261216092443_ipa_practice_progress.sql` để khớp
ledger; nội dung/SHA256 vẫn chính xác
`41b051ed3c4aa277827f91dabda9cdf658494d499b71e9bc9bbec52f204bff46`.
Chỉ migration này được áp dụng, không chạy các pending packages khác.

Cloud checks PASS: table+RLS+owner/consent SELECT policy,3indexes (PK+2secondary),
authenticated SELECT/RPC allowed; anonymous SELECT/RPC denied; client table
INSERT/UPDATE/DELETE denied. Transaction kiểm auth thiếu consent/anonymous thực
sự gọi API và rollback, không ghi lịch sử/người dùng giả. Hash cột/grants của
các bảng cũ, toàn bộ IPA catalog và learner_onboarding trước/sau **khớp**.
Security advisor không được dùng để tuyên bố toàn project sạch; cảnh báo ngoài
IPA hiện có không được tự sửa trong batch này.

APK từ bản đã build32,4s cài `install -r` SUCCESS emulator-5554; ba IPA source
hash khớp manifest READY_FOR_REVIEW, giữ dữ liệu ứng dụng. Cloud APIs đã sẵn sàng;
real-user save/âm thanh native/chuyển hai thiết bị thật vẫn chưa được quan sát.
Các mục “chờ duyệt/Cloud BLOCKED” bên dưới là checkpoint lịch sử đã được tháo.

Owner yêu cầu2026-12-16: thiết kế và chỉnh toàn bộ luồng IPA đồng bộ app;
chọn Supabase đa thiết bị, phản hồi ngay và luyện lại câu sai.

## Phạm vi đã chốt

1. **Danh sách**: tất cả/nguyên âm/phụ âm; mỗi cặp hiện số câu thật,
   chưa học/đang học/đã hoàn thành; có lối tiếp tục bài dở.
2. **Chi tiết cặp âm**: ký hiệu IPA, ví dụ hai từ, hướng dẫn có sẵn,
   nguồn âm là giọng tổng hợp trên thiết bị; bắt đầu hoặc tiếp tục,
   lịch sử lượt gần đây của riêng tài khoản.
3. **Luyện tập**: nghe, chọn một trong hai từ; khóa lựa chọn sau khi trả lời,
   phản hồi đúng/sai ngay, nghe đối chiếu sau trả lời, tiếp tục/xem kết quả.
   Trước khi trả lời không phát nút nghe riêng từng đáp án để lộ âm đích.
4. **Kết quả**: số đúng/tổng câu và độ chính xác của lượt thật; đối chiếu câu
   sai, luyện lại câu sai thành lượt mới, làm lại cả bài hoặc về danh sách.
5. **Lưu**: mỗi câu và bước tiếp theo lưu vào vùng tài khoản trên máy trước,
   sau đó gửi Supabase. Thoát/mở lại giữ cả câu vừa trả lời và phản hồi.
   Mất mạng giữ pending, không ghi giả đã đồng bộ; cho thử lại.
   Hai thiết bị sửa cùng lượt phải giải quyết xung đột, không ghi đè âm thầm.

## Giao diện

Dùng primary/semantic colors, typography Be Vietnam Pro/IPA và các button,
card, page/layout đang có. Card cặp âm có ký hiệu lớn và trạng thái nhỏ;
màn luyện có tiến độ, thẻ nghe lớn, hai lựa chọn đủ vùng chạm, phản hồi không
chỉ dựa vào màu. Nội dung cuộn trên320px/chữ lớn, CTA trong safe-area.
Không thêm font/palette/dependency mới. Không tạo điểm IELTS hay nhận xét AI.

## Ranh giới dữ liệu

Cloud read-only:43categories/408questions đang pending/reference theo publication
gate20261216082653. Giữ nguyên trạng thái và phạm vi hiển thị đã công bố;
kết quả là **luyện nghe nội dung tham khảo**, không phải điểm thi, chứng nhận,
mastery hay điều kiện Recommendation/RAG. Không sửa nội dung/giấy phép.
Không dùng static mock bank trong production.

Cloud hiện chưa có RPC lưu IPA hay assessment ledger được triển khai. Chuẩn bị
migration độc lập cho lượt **luyện tập**, không triển khai ngầm bộ assessment
Phase3 đang chờ. Identity từ session, consent + RLS; server xác minh lựa chọn
theo câu hỏi hiện có, không nhận điểm do client gửi. CAS/idempotency bảo vệ
retry và nhiều thiết bị. Không ghi vào listening_results/learning_logs/band.

Migration phải được kiểm trong PostgreSQL dùng dữ liệu tổng hợp trước khi xin
owner áp dụng đúng file/hash lên sxrbxlsuuqidjrpgzxwb. Chưa có Cloud write.

## Bản đã triển khai cục bộ

- `ListeningIpaScreen`: catalog/chi tiết/luyện/phản hồi/kết quả/lịch sử; dùng
  theme, typography, card, button của app. Nghe trước khi chọn; lỗi âm thanh
  không tạo đáp án. TTS theo giọng/tốc độ cài đặt chung, có nhãn giọng tổng hợp.
- `IpaPracticeAttempt`: mỗi lượt có UUID, questionIds, targetWords snapshot,
  answers, cursor, startedAt/completedAt và parentId khi luyện câu sai.
- `IpaProgressService`: local UserScopedStorage, queue đồng bộ nền; khóa lease
  khi đổi session/account; không báo synced trước ack. Xung đột yêu cầu chọn
  bản tài khoản hoặc fork bản local thành lượt mới, không ghi đè.
- Cloud: bảng mới `ipa_practice_attempts`; private validated save + wrapper
  `save_ipa_practice_attempt`; read-only `get_ipa_practice_overview` trả lượt mới
  nhất của từng cặp, tránh cắt mất tiến độ cặp ít luyện. Lịch sử phân trang20.
  Chỉ authenticated+consent đọc dữ liệu của mình; client không ghi bảng trực tiếp.
  Server kiểm đáp án/target snapshot và tự đếm, CAS/idempotency, câu đã trả lời
  và kết quả hoàn thành không sửa được. Không cấp quyền công bố nội dung.

## Kiểm chứng thực tế

- Final3files: **14 Flutter tests PASS** (8domain/storage +3IPAflow +3Listening
  regression),4s. Full result `scratch/ipa-final-focused.log`.
- **24 actual-migration PostgreSQL checks PASS** trong PGlite dùng dữ liệu tổng
  hợp, không remote: auth/consent/RLS/direct-write denial/idempotency/CAS,
  khóa đáp án/kết quả, server counts, wrong-only retry, overview theo từng cặp
  và không thay trạng thái công bố nguồn. `node tool/test_ipa_practice_progress.mjs`.
- Sáu ảnh font app trong `scratch/ipa-{catalog,detail,practice,feedback,result,dark-large}.png`;
  đã xem catalog/practice/result và320px/chữ2×dark; snapshot là fixture cục bộ,
  không phải native/Cloud acceptance hay lịch sử học thật.
- Formatter/scoped diff check PASS; working-tree secret scan0.
- Final analyzer sạch4,8s; debug APK build PASS32,4s, chưa cài bản phụ thuộc
  Cloud chưa áp dụng. Giữ ứng dụng/session đang có trên emulator.
- Các lượt test lỗi trước final thuộc fixture thiếu request/async import và
  assertion nhãn filter cũ; không được tính PASS. Regression filtercount giữ lại.

## Migration cụ thể đang chờ owner áp dụng Cloud

File: `supabase/migrations/20261216110000_ipa_practice_progress.sql`.
SHA256: `41b051ed3c4aa277827f91dabda9cdf658494d499b71e9bc9bbec52f204bff46`.
Chỉ project `sxrbxlsuuqidjrpgzxwb`, không chạy các migration pending khác.
Thêm1table/2indexes/private schema+implementation/2publicRPCs và RLS; không
UPDATE/DELETE learner/catalog cũ, không provider/Edge deploy/reset/cost service.

Áp dụng chỉ sau owner duyệt đúng file/hash trên. Sau apply: kiểm ledger/table/
RLS/privileges/definitions chỉ đọc và test anonymous denial, rồi cập nhật APK.
Chưa có real-user save, native audio hay hai thiết bị thật. Hiện **IMPLEMENTED /
LOCAL_VERIFIED; Cloud integration BLOCKED bởi approval**, chưa phase DONE.

RLS tham chiếu: [Supabase row-level security](https://supabase.com/docs/guides/database/postgres/row-level-security).
