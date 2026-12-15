# StudyDeck AI — UI redesign brief

Ngày: 2026-12-14. Trạng thái: **đặc tả tham chiếu; lát giao diện Flutter đầu tiên IMPLEMENTED / LOCAL_VERIFIED, chưa nghiệm thu toàn ứng dụng**.

Chủ dự án sau đó yêu cầu bỏ bước vẽ riêng và chỉnh trực tiếp vào app. Đã chuyển sang triển khai Flutter, không yêu cầu duyệt mockup để tiếp tục công việc này. Figma mới có file/tokens/styles, chưa dựng screens. Phạm vi và kết quả thực tế: [DIRECT_UI_UPDATE.md](DIRECT_UI_UPDATE.md). Các phần dưới là mục tiêu tham chiếu, không phải toàn bộ tính năng đã triển khai.

## Phạm vi chủ dự án yêu cầu

Kết hợp Figma và MagicPath để chỉnh giao diện ứng dụng Flutter theo brief Modern Adaptive Learning. Giữ logo, dữ liệu và các thay đổi navigation hiện có. Tái sử dụng repositories, routes, auth/session/consent và progress services. Không coi danh sách chức năng mục tiêu là bằng chứng các engine đã hoạt động. Không mở thêm phase nghiệp vụ hoặc triển khai Cloud.

Chia thành các lát UI có thể kiểm thử: Design System + bốn tab → Welcome/khảo sát/auth → catalog/chi tiết/học thẻ → bốn kỹ năng và công cụ AI. Hoàn tất kiểm thử và nghiệm thu từng lát trước khi mở rộng; vẫn dùng roadmap 0–15 và UI-01/QA-01 hiện có, không tạo phase/task trùng.

## Hướng thiết kế

Người dùng mục tiêu: người Việt học tiếng Anh IELTS/CEFR A1–C2. Trang chủ trả lời “Hôm nay học gì?”. Điểm nhận diện: thẻ “Phiên học hôm nay” với thời lượng, thứ tự hoạt động và một CTA rõ ràng; chỉ dựng các bước khi có kế hoạch thật, nếu chưa có thì dẫn đến học liệu theo mục tiêu. Các màn còn lại dùng bố cục yên tĩnh, tiêu đề rõ, pastel phân biệt kỹ năng, không dùng quá nhiều card hoặc số liệu trang trí.

Không sao chép thương hiệu/assets/CSS của The IELTS Dictionary. Không cần ảnh stock; ưu tiên logo gốc, icon thống nhất và biểu đồ có dữ liệu thật. Không tạo “điểm IELTS” từ mục tiêu hoặc phần trăm hoàn thành.

### Tokens theo yêu cầu mới

| Role | Light |
|---|---|
| Primary / primary dark / primary tint | #5145E5 / #3730A3 / #EEEBFF |
| Background / surface / text / secondary text | #F8F9FC / #FFFFFF / #191936 / #6B7280 |
| Vocabulary / grammar | #10B981 / #F59E0B |
| Listening / reading | #3B82F6 / #8B5CF6 |
| Writing / speaking / AI | #F97316 / #EC4899 / #6366F1 |

Màu module là accent; không mặc định dùng chữ trắng trên mọi accent vì cần kiểm tra contrast. Dùng chữ tối trên pastel, không dùng màu làm tín hiệu trạng thái duy nhất. Primary hiện tại trong `lib/app/theme.dart` là #4F46E5; brief mới chỉ định #5145E5. Khi triển khai cần đổi centralized tokens/aliases nhất quán, không rải literal hoặc đổi màu logo asset.

Font: Be Vietnam Pro đã bundle; giữ font này cho display/body để tiếng Việt đồng nhất. IPA giữ fallback hiện có. Tiêu đề 24–32, section 20, body 16, caption 12–14; không thu nhỏ chữ để ép card. Spacing 4/8/12/16/20/24/32. Card radius 16–20, nút 52–56 cao, vùng chạm tối thiểu 48. Bề ngang đọc tối đa 640, nội dung rộng tối đa 960, giữ breakpoints có sẵn. Màn nhỏ ưu tiên một cột và cuộn; sibling cards cùng hàng theo chiều cao nội dung lớn nhất.

Dark đề xuất: nền #101223, surface #1A1D32, chữ #F3F2FF, chữ phụ #B5B9CE, primary #B4ADFF. Cần kiểm tra contrast thực tế và refactor các hardcoded light colors trước khi tuyên bố dark mode hoạt động. Tôn trọng system theme, SafeArea, keyboard và text scale 100–200%; giảm motion theo thiết lập accessibility.

## Bốn tab chính

| Tab | Nội dung theo thứ tự | Khi thiếu dữ liệu |
|---|---|---|
| Trang chủ | Chào người học, mục tiêu; phiên học hôm nay; tiếp tục học; thẻ đến hạn; đề xuất có lý do | Không có kế hoạch: “Chọn nội dung để bắt đầu”; không tự dựng task, streak hoặc đề xuất AI |
| Học tập | Search + bộ lọc; IELTS; CEFR A1–C2; ngữ pháp; bốn kỹ năng; IPA; bộ thẻ cá nhân/yêu thích | Empty có gợi ý bỏ bộ lọc; module chưa làm ghi chưa khả dụng, không dẫn đến module khác tên |
| AI | Tutor; đề xuất bài; kế hoạch học; công cụ Writing/Speaking/Grammar/Flashcard/Quiz/Report | Khả dụng từng tính năng theo backend thực; không ngụ ý mọi nút gọi AI đã hoạt động |
| Cá nhân | Tài khoản; mục tiêu và trình độ đã xác minh; tiến độ; lịch sử; lỗi sai; thư viện; cài đặt | Phân biệt chưa đánh giá với mục tiêu IELTS; không vẽ chart hoặc thành tích khi không có dữ liệu |

Bottom Navigation giữ bốn tab và trạng thái mỗi tab. Chi tiết dùng cùng route/repository dù mở từ Home hay Learning. Back về nguồn mở; không tạo danh sách CEFR/IELTS song song. “Từ vựng yêu thích” cần đích thật hoặc thể hiện rõ chỉ là số lượng. “Phát âm” phải khớp màn IPA/pronunciation; không gắn nhãn IPA cho dictation.

## Luồng entry và học tập

- New: Welcome → khảo sát mục tiêu/trình độ tự đánh giá/thời gian → kiểm tra đầu vào **nếu đã triển khai** → kết quả thật → tóm tắt mục tiêu/lộ trình **nếu đã có engine** → Google → consent/profile sync → Home. Không dựng band hoặc kế hoạch để lấp khoảng trống chức năng.
- Returning: Welcome → Google → tải profile/consent → Home hoặc tiếp tục setup. Phiên hợp lệ đi qua guard hiện có, không đăng nhập lại tùy tiện.
- Hủy auth/restart: giữ draft, không overwrite hồ sơ server. Lỗi profile dùng retry, không coi là tài khoản mới.
- Learning → category → chi tiết → học/bài tập → kết quả thật → quay lại đúng category. Flashcard giữ vị trí tiếp tục/SRS hiện có.
- Agent → đọc dữ liệu → đề xuất thay đổi → hiển thị ảnh hưởng → xác nhận/hủy → chỉ lưu khi xác nhận và backend hỗ trợ. Hiển thị lỗi/retry nếu lưu thất bại, không báo thành công trước readback.

## Components và states cần có

Tái sử dụng theme/AppDimensions/AppSpace, MobileScaffold, LearningPage/Grid, Shared buttons, survey layout và error widgets hiện tại trước khi tạo component mới. Thiết kế các biến thể: lesson card, session card, skill tile, filter chip, stats row, source citation, AI unavailable card, agent proposal, skeleton và empty/error panel.

Loading giữ bố cục bằng skeleton; empty có CTA liên quan; error nói rõ thao tác lỗi và thử lại; offline giữ input/draft, nói rõ cần mạng; success chỉ hiện sau thao tác thật thành công. Chặn gửi trùng; cancel/retry giữ nội dung. Nguồn học liệu và trạng thái bản dịch được truy cập bằng nút rõ ràng. AI feedback ghi “Nhận xét tham khảo”, không phải IELTS chính thức.

## Tiêu chí kiểm chứng trước nghiệm thu

- Không đổi service contract, user scope, consent, SRS hoặc Cloud để làm UI trông hoàn chỉnh.
- Kiểm tra diff, format Dart đổi, analyze không lỗi; xử lý/ghi riêng lint kế thừa.
- Cập nhật test Welcome/entry/login theo semantics hiện tại; không bỏ assertion để đạt PASS. Test đầy đủ route entry, nhánh learning, Back, tab state, loading/error/empty, keyboard và scale.
- Ma trận tối thiểu 320×568, 390×844, 412×915 và tablet 800×1280; text 1.0/1.3/1.5/2.0; light/dark. Không coi test finder là kiểm tra screenshot/layout đã qua.
- Build APK từ đúng revision; smoke bốn tab, CEFR/IELTS/grammar, thẻ, entry, offline/retry trong môi trường được phép. Backend/OAuth/native audio ghi riêng thực chạy hoặc chưa chạy.
- Owner review trước khi chuyển lát tiếp theo; không commit/push/deploy tự động.

## Kết nối công cụ và bàn giao

Figma: **đã cài và kết nối**, xác minh qua plugin và whoami. Đã tạo [StudyDeck AI — Modern Adaptive Learning](https://www.figma.com/design/J2WVRYehGG85jz3XiUE3Mj), có palette Light/Dark tách thành hai collection vì Starter giới hạn một mode, 37 variables và 5 text styles Be Vietnam Pro. Chưa dựng màn hình; dừng thiết kế riêng sau chỉ thị chỉnh trực tiếp Flutter. Không yêu cầu nâng cấp gói trả phí.

MagicPath: đã xác minh quyền OWNER trên dự án `483118874334732288` (StudyDeck AI - Mobile App), gửi lệnh mở canvas. Component `483123011969486848` có một revision được canvas tham chiếu nhưng backend không có revision hoàn tất để edit (`CODE_SESSION_BASE_NOT_READY`). Recovery trả `CODE_SESSION_NOT_FOUND`, không còn phiên code sống. Không xóa hoặc tự thay thế component pending. Cần khôi phục/xử lý component trong MagicPath hoặc owner chỉ định tạo một bản mới riêng; chưa sinh/chỉnh thiết kế remote thành công.

MagicPath tạo prototype React/TypeScript, không tự chuyển sang Flutter hay đồng bộ hai chiều với Figma. Chỉ dùng handoff thiết kế đã kiểm tra: tokens, bố cục, trạng thái, assets có quyền dùng và interaction map; triển khai bằng widgets Flutter hiện có. Không tải secret, profile người dùng hoặc source private ngoài phạm vi cần thiết lên dịch vụ thiết kế.
