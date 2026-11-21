# 📘 TÀI LIỆU HƯỚNG DẪN SỬ DỤNG HỆ THỐNG STUDYDECK AI

**Phiên bản:** 2.0.0 (Cập nhật tháng 10/2026)  
**Đề tài:** StudyDeck AI – Nền tảng học tiếng Anh cá nhân hóa ứng dụng AI Recommendation, RAG và AI Learning Agent  
**Sinh viên thực hiện:** Lê Đức Hải | **MSSV:** 2224801030325 | **Lớp:** D22KTPM01  
**Cán bộ hướng dẫn:** ThS. Trần Hữu Duật  
**Quy mô đặc tả:** Toàn bộ **57 màn hình giao diện** hiện hành của dự án.  

---

## CHƯƠNG 1: KHỞI ĐỘNG, KHẢO SÁT & ĐÁNH GIÁ TRÌNH ĐỘ (ONBOARDING & PLACEMENT TEST)

### 1.1 Màn hình Giới thiệu & Khởi động (OnboardingScreen)
- **Đường dẫn Route:** `/onboarding`
- **Mục đích:** Người dùng mới tải và mở ứng dụng lần đầu tiên.
- **Tính năng & Thành phần trên màn hình:**
  * Hiển thị slide giới thiệu sinh động về 4 tính năng vượt trội: Gia sư AI Tutor thời gian thực, Luyện thi 4 kỹ năng IELTS chuẩn hóa, Flashcard thông minh SM-2 và Hỏi đáp tài liệu cá nhân RAG.
  * Kiểm tra phiên đăng nhập đã lưu trong máy: nếu đã đăng nhập trước đó sẽ tự động chuyển vào Trang chủ, nếu là người mới sẽ hiển thị nút "Bắt đầu ngay" để vào chuỗi khảo sát thiết lập lộ trình.
- **Hướng dẫn thao tác:** Người dùng vuốt ngang để xem các thẻ giới thiệu tính năng, sau đó nhấn nút "Bắt đầu hành trình" để chuyển sang bước khảo sát.

### 1.2 Màn hình Khảo sát Mục tiêu học tập (SurveyGoalScreen)
- **Đường dẫn Route:** `/survey-goal (Bước 1/4)`
- **Mục đích:** Thiết lập định hướng học tập cá nhân hóa.
- **Tính năng & Thành phần trên màn hình:**
  * Cung cấp danh mục các mục tiêu học tập phổ biến: Tiếng Anh Giao tiếp đời sống, Luyện thi chứng chỉ TOEIC (650+), Chinh phục IELTS Academic (6.5+ / 7.5+), Tiếng Anh Du học & Công việc chuyên nghiệp.
  * Thanh tiến trình (Progress Header) hiển thị bước 1/4 trực quan kèm nút quay lại.
- **Hướng dẫn thao tác:** Chạm chọn 1 mục tiêu mong muốn đạt được (thẻ được chọn sẽ sáng viền màu Indigo thương hiệu), sau đó nhấn "Tiếp tục".

### 1.3 Màn hình Khảo sát Trình độ tự nhận (SurveyCurrentLevelScreen)
- **Đường dẫn Route:** `/survey-level (Bước 2/4)`
- **Mục đích:** Ghi nhận nhận định ban đầu của học viên về năng lực bản thân.
- **Tính năng & Thành phần trên màn hình:**
  * Phân cấp 4 mức trình độ chuẩn CEFR: Mất gốc / Mới bắt đầu (A1), Cơ bản / Đã biết chút ít (A2), Trung cấp / Giao tiếp vừa phải (B1), Tự tin / Nâng cao (B2 trở lên).
  * Mỗi lựa chọn có mô tả chi tiết năng lực tương ứng giúp người học dễ dàng tự đối chiếu.
- **Hướng dẫn thao tác:** Chọn mức trình độ sát nhất với bản thân và nhấn "Tiếp tục".

### 1.4 Màn hình Khảo sát Thời gian cam kết (SurveyTimeScreen)
- **Đường dẫn Route:** `/survey-time (Bước 3/4)`
- **Mục đích:** Cấu hình mục tiêu học tập hàng ngày (Daily Goal).
- **Tính năng & Thành phần trên màn hình:**
  * Các gói thời lượng cam kết: 15 phút/ngày (Nhẹ nhàng, duy trì phản xạ), 30 phút/ngày (Tiêu chuẩn, tiến bộ đều đặn), 60 phút/ngày (Tăng tốc, bứt phá cấp tốc).
  * Dữ liệu này được lưu để hệ thống tính toán nhắc nhở học tập và hiển thị tiến trình trên Trang chủ.
- **Hướng dẫn thao tác:** Chọn thời lượng phù hợp với quỹ thời gian rảnh mỗi ngày và nhấn "Tiếp tục".

### 1.5 Màn hình Khảo sát Kênh tiếp cận (SurveyReferralScreen)
- **Đường dẫn Route:** `/survey-referral (Bước 4/4)`
- **Mục đích:** Thu thập nguồn giới thiệu người dùng.
- **Tính năng & Thành phần trên màn hình:**
  * Các kênh lựa chọn: Mạng xã hội (Facebook, TikTok, Instagram), Bạn bè hoặc người thân giới thiệu, Trường đại học / Giảng viên, Tìm kiếm Google.
- **Hướng dẫn thao tác:** Chạm chọn nguồn bạn biết đến StudyDeck AI và nhấn "Hoàn thành khảo sát".

### 1.6 Màn hình Tổng kết Lộ trình học tập (SurveySummaryScreen)
- **Đường dẫn Route:** `/survey-summary`
- **Mục đích:** Xác nhận kế hoạch học tập được AI cá nhân hóa.
- **Tính năng & Thành phần trên màn hình:**
  * Hiển thị thẻ tổng hợp thông tin: Mục tiêu đã chọn, Trình độ hiện tại, Thời gian cam kết mỗi ngày.
  * AI tính toán và hiển thị thời gian dự kiến hoàn thành lộ trình (ví dụ: 90 ngày đạt IELTS 6.5).
  * Nút điều hướng sang bước lựa chọn nhánh xuất phát.
- **Hướng dẫn thao tác:** Xem lại bảng tóm tắt lộ trình cá nhân hóa, nhấn "Khám phá lộ trình ngay" để tiếp tục.

### 1.7 Màn hình Chọn điểm khởi đầu (SurveyStartingPointScreen)
- **Đường dẫn Route:** `/survey-start`
- **Mục đích:** Phân nhánh người học: Học từ căn bản hoặc Kiểm tra năng lực thích ứng.
- **Tính năng & Thành phần trên màn hình:**
  * Lựa chọn 1: "Học từ đầu (Level A1)" dành cho người mất gốc, muốn đi từ các bài học nền tảng.
  * Lựa chọn 2: "Làm bài kiểm tra (3 phút)" - Đánh giá năng lực thích ứng bằng AI để xếp lớp chuẩn xác.
- **Hướng dẫn thao tác:** Nhấn chọn "Học từ đầu" nếu bạn muốn bắt đầu ngay, hoặc chọn "Làm bài kiểm tra nhanh" để AI đo lường trình độ.

### 1.8 Màn hình Kiểm tra thích ứng đầu vào (AiAssessmentScreen)
- **Đường dẫn Route:** `/placement-test`
- **Mục đích:** Đánh giá năng lực CEFR thông qua thuật toán thích ứng CAT-lite (Rasch/IRT).
- **Tính năng & Thành phần trên màn hình:**
  * Ngân hàng câu hỏi đa dạng (Ngữ pháp, Từ vựng, Đọc hiểu) có gắn tham số độ khó.
  * Thuật toán CAT-lite tự động tăng độ khó nếu người học trả lời đúng và giảm độ khó nếu trả lời sai.
  * Cơ chế dừng sớm (Early-stopping): Khi chỉ số hội tụ năng lực đạt ngưỡng tin cậy (chỉ sau 15–20 câu, ~3 phút), bài test sẽ dừng và công bố ngay xếp hạng CEFR.
- **Hướng dẫn thao tác:** Đọc kỹ câu hỏi, chạm chọn 1 trong 4 đáp án. Không thể quay lại sửa câu trước. Sau khi hoàn thành, màn hình sẽ hiển thị chứng chỉ xếp lớp và đưa bạn vào Trang chủ.

---

## CHƯƠNG 2: PHÂN HỆ XÁC THỰC & QUẢN LÝ TÀI KHOẢN (AUTH & PROFILE)

### 2.1 Màn hình Đăng nhập (LoginScreen)
- **Đường dẫn Route:** `/login`
- **Mục đích:** Đăng nhập vào hệ thống học tập.
- **Tính năng & Thành phần trên màn hình:**
  * Hỗ trợ đăng nhập kép: Đăng nhập tài khoản hệ thống NKS (POST https://account.nks.vn/api/nks/user/login) và Supabase Auth.
  * Tính năng Quản lý đa tài khoản cục bộ: Lưu danh sách tối đa 3 tài khoản đã đăng nhập trong máy, cho phép chuyển đổi tài khoản 1 chạm không cần gõ lại mật khẩu.
  * Nút ẩn/hiện mật khẩu, liên kết "Quên mật khẩu" và "Đăng ký tài khoản mới".
- **Hướng dẫn thao tác:** Nhập email/tên đăng nhập và mật khẩu, nhấn "Đăng nhập". Nếu đã có tài khoản lưu sẵn, chạm vào avatar tài khoản tương ứng để đăng nhập nhanh.

### 2.2 Màn hình Đăng ký (RegisterScreen)
- **Đường dẫn Route:** `/register`
- **Mục đích:** Tạo tài khoản học viên mới.
- **Tính năng & Thành phần trên màn hình:**
  * Form nhập: Họ và tên, Email đăng ký, Mật khẩu và Xác nhận mật khẩu.
  * Kiểm tra định dạng email và độ mạnh của mật khẩu theo thời gian thực (tối thiểu 6 ký tự).
  * Tự động khởi tạo phiên học và chuyển hướng vào chuỗi khảo sát Onboarding sau khi tạo tài khoản thành công.
- **Hướng dẫn thao tác:** Điền đầy đủ các trường thông tin, tích chọn đồng ý điều khoản dịch vụ và nhấn "Tạo tài khoản".

### 2.3 Màn hình Hồ sơ cá nhân (ProfileScreen)
- **Đường dẫn Route:** `/profile (Tab 5 trong thanh điều hướng)`
- **Mục đích:** Trung tâm thông tin học viên và theo dõi thành tích.
- **Tính năng & Thành phần trên màn hình:**
  * Hiển thị Avatar, Họ tên học viên, Email, Cấp độ học tập (Level), Chuỗi ngày học liên tục (Streak) và Điểm kinh nghiệm tích lũy (XP).
  * Menu chức năng: Chỉnh sửa hồ sơ, Đổi mật khẩu, Xác thực định danh CCCD, Cài đặt ứng dụng, Danh sách bộ thẻ cá nhân, Trợ giúp & Hỗ trợ, Đăng xuất.
- **Hướng dẫn thao tác:** Truy cập tab "Hồ sơ" tại thanh điều hướng dưới cùng để xem toàn bộ thông tin cá nhân và quản lý tài khoản.

### 2.4 Màn hình Chỉnh sửa thông tin (EditProfileScreen)
- **Đường dẫn Route:** `/edit-profile`
- **Mục đích:** Cập nhật thông tin cá nhân học viên lên máy chủ.
- **Tính năng & Thành phần trên màn hình:**
  * Chỉnh sửa Họ tên, Số điện thoại liên lạc, Tiểu sử/Mục tiêu cá nhân.
  * Tích hợp NKS API (POST https://account.nks.vn/api/nks/user/updateInfo) đồng bộ trực tiếp lên hệ thống tài khoản doanh nghiệp.
- **Hướng dẫn thao tác:** Chỉnh sửa các trường dữ liệu mong muốn, nhấn nút "Lưu thay đổi". Ứng dụng sẽ thông báo cập nhật thành công.

### 2.5 Màn hình Đổi mật khẩu (ChangePasswordScreen)
- **Đường dẫn Route:** `/change-password`
- **Mục đích:** Bảo mật tài khoản định kỳ.
- **Tính năng & Thành phần trên màn hình:**
  * Form gồm 3 trường: Mật khẩu hiện tại, Mật khẩu mới và Nhập lại mật khẩu mới.
  * Tích hợp NKS API (POST https://account.nks.vn/api/nks/user/updatePass) kiểm tra tính hợp lệ của mật khẩu cũ trước khi cập nhật.
- **Hướng dẫn thao tác:** Nhập mật khẩu cũ và mật khẩu mới hai lần, nhấn "Cập nhật mật khẩu".

### 2.6 Màn hình Xác thực Căn cước công dân (UpdateCccdScreen)
- **Đường dẫn Route:** `/update-cccd`
- **Mục đích:** Xác thực định danh học viên theo quy chuẩn hệ thống NKS.
- **Tính năng & Thành phần trên màn hình:**
  * Khu vực tải lên ảnh mặt trước và mặt sau thẻ CCCD (tự động nén và mã hóa dạng Base64).
  * Nhập số định danh CCCD và ngày cấp thẻ.
  * Tích hợp NKS API (POST https://account.nks.vn/api/nks/user/updateCccd) bảo mật an toàn thông tin.
- **Hướng dẫn thao tác:** Bấm chụp hoặc chọn ảnh mặt trước và mặt sau của thẻ CCCD từ thư viện máy, điền số CCCD và bấm "Gửi xác thực".

### 2.7 Màn hình Cài đặt ứng dụng (SettingsScreen)
- **Đường dẫn Route:** `/settings`
- **Mục đích:** Tùy chỉnh trải nghiệm ứng dụng theo sở thích cá nhân.
- **Tính năng & Thành phần trên màn hình:**
  * Bật/tắt thông báo đẩy nhắc nhở lịch học hàng ngày.
  * Tùy chỉnh giọng đọc phát âm Text-to-Speech (Anh - Anh hoặc Anh - Mỹ).
  * Xem Điều khoản dịch vụ, Chính sách bảo mật (Nghị định 13/2023/NĐ-CP) và Nút Đăng xuất an toàn.
- **Hướng dẫn thao tác:** Bật/tắt các công tắc gạt theo nhu cầu sử dụng của bạn.

---

## CHƯƠNG 3: TRANG CHỦ DASHBOARD & QUẢN LÝ KHÓA HỌC (HOME & LEARNING)

### 3.1 Màn hình Trang chủ Dashboard (HomeScreen)
- **Đường dẫn Route:** `/ (Tab 1 trong thanh điều hướng)`
- **Mục đích:** Bảng điều khiển trung tâm mỗi ngày của học viên.
- **Tính năng & Thành phần trên màn hình:**
  * Header chào đón cá nhân hóa kèm ảnh đại diện và cấp độ người dùng.
  * Khối Bento 1: Bộ đếm chuỗi học tập (Streak counter) kèm biểu tượng ngọn lửa tiếp thêm động lực.
  * Khối Bento 2: Mục tiêu học tập hôm nay (Daily Goal) hiển thị tiến độ % thời gian học trong ngày.
  * Khối Bento 3: Thẻ cần ôn tập hôm nay (Spaced Repetition Due Cards) tính toán theo thuật toán SM-2.
  * Khối Bento 4: Lối tắt 4 kỹ năng chuyên sâu (Listening, Speaking, Reading, Writing) và Bộ từ vựng EduWord.
- **Hướng dẫn thao tác:** Mỗi ngày mở app, kiểm tra khối "Cần ôn hôm nay" và bấm "Ôn tập ngay" để không bị ngắt chuỗi Streak.

### 3.2 Màn hình Danh mục Khóa học (CourseListScreen)
- **Đường dẫn Route:** `/learning (Tab 2 trong thanh điều hướng)`
- **Mục đích:** Khám phá và tham gia các khóa học có cấu trúc.
- **Tính năng & Thành phần trên màn hình:**
  * Bộ lọc phân loại theo chủ đề: Tiếng Anh Giao tiếp, TOEIC 650+, IELTS Band 7.0+ Academic.
  * Hiển thị thông tin từng khóa học: Ảnh thumbnail, Tiêu đề, Cấp độ CEFR áp dụng, Tổng số bài học và % hoàn thành.
  * Dữ liệu đồng bộ trực tiếp từ Supabase và NKS EduCourse API.
- **Hướng dẫn thao tác:** Chạm vào khóa học bạn quan tâm để xem danh sách bài học và bắt đầu lộ trình học lý thuyết.

### 3.3 Màn hình Chi tiết Bài học Ngữ pháp (GrammarLessonDetailScreen)
- **Đường dẫn Route:** `/grammar/lesson`
- **Mục đích:** Học lý thuyết ngữ pháp và cấu trúc câu chuyên sâu.
- **Tính năng & Thành phần trên màn hình:**
  * Trình bày cấu trúc ngữ pháp khoa học: Khái niệm, Công thức tổng quát, Bảng chia thì, Lưu ý đặc biệt.
  * Các ví dụ minh họa song ngữ Anh - Việt sinh động có tô màu thành phần câu.
  * Phân tích các lỗi sai kinh điển người Việt hay mắc phải và mẹo ghi nhớ nhanh.
  * Phím tắt "Luyện Flashcard từ vựng bài này" và "Làm Quiz kiểm tra ngay" ở cuối bài.
- **Hướng dẫn thao tác:** Đọc kỹ lý thuyết bài học, bấm vào các từ vựng để nghe phát âm, sau đó nhấn "Làm bài kiểm tra" để củng cố kiến thức.

---

## CHƯƠNG 4: TRỢ LÝ SƯ PHẠM AI TUTOR & HỎI ĐÁP TÀI LIỆU RAG (AI & DOCUMENTS)

### 4.1 Màn hình Trò chuyện AI Tutor (AiTutorChatScreen)
- **Đường dẫn Route:** `/ai-tutor, /ai-tutor/chat (Tab 3 Trung tâm - Center Tab)`
- **Mục đích:** Tương tác 1-1 với giáo viên tiếng Anh ảo thông minh sử dụng Google Gemini LLM.
- **Tính năng & Thành phần trên màn hình:**
  * Chat thời gian thực: Giải thích ngữ pháp cặn kẽ, sửa lỗi câu văn, tìm từ đồng nghĩa theo ngữ cảnh, luyện hội thoại đàm thoại tự do.
  * Thanh gợi ý câu hỏi mẫu nhanh (Quick Prompts): "Chữa ngữ pháp câu này", "Đóng vai phỏng vấn xin việc", "Giải thích thì quá khứ hoàn thành"...
  * Định dạng Markdown phong phú: Hỗ trợ hiển thị bảng biểu, công thức câu, chữ đậm/nghiêng.
  * Tích hợp nút Text-to-Speech (TTS): Chạm vào icon loa cạnh mỗi tin nhắn để nghe AI phát âm tiếng Anh tự nhiên.
- **Hướng dẫn thao tác:** Gõ câu hỏi vào ô chat hoặc chọn 1 prompt nhanh. Khi AI trả lời câu tiếng Anh, bạn có thể bấm icon loa để luyện nghe giọng đọc chuẩn.

### 4.2 Màn hình Quản lý Tài liệu RAG (DocumentListScreen)
- **Đường dẫn Route:** `/documents`
- **Mục đích:** Xem và quản lý kho học liệu cá nhân người dùng tải lên.
- **Tính năng & Thành phần trên màn hình:**
  * Danh sách các tài liệu học tập cá nhân đã tải lên (giáo trình, đề thi PDF, tệp bài giảng DOCX).
  * Hiển thị trạng thái xử lý: Đang phân tích (Processing), Đã sẵn sàng (Ready) hoặc Thất bại (Failed).
  * Nút tải lên tài liệu mới và nút mở giao diện hỏi đáp tương ứng từng tài liệu.
- **Hướng dẫn thao tác:** Xem danh sách tài liệu, chạm vào tài liệu có trạng thái "Ready" để bắt đầu đặt câu hỏi trực tiếp trên tài liệu đó.

### 4.3 Màn hình Tải lên tài liệu (UploadDocumentScreen)
- **Đường dẫn Route:** `/documents/upload`
- **Mục đích:** Đưa tài liệu học tập của học viên vào hệ thống trí tuệ nhân tạo.
- **Tính năng & Thành phần trên màn hình:**
  * Bộ chọn tệp thông minh hỗ trợ định dạng PDF và DOCX (dung lượng tối đa 20MB).
  * Tải file lên Supabase Storage, tự động kích hoạt tiến trình trích xuất văn bản, chia đoạn (chunking) và vector hóa dữ liệu.
- **Hướng dẫn thao tác:** Nhấn nút "Chọn tài liệu từ máy", chọn file bài học hoặc sách tiếng Anh của bạn, sau đó nhấn "Bắt đầu tải lên".

### 4.4 Màn hình Hỏi đáp theo tài liệu (DocumentQnaScreen)
- **Đường dẫn Route:** `/documents/qna`
- **Mục đích:** Hỏi đáp ngữ nghĩa chuyên sâu (Semantic Search & RAG) dựa trên tài liệu cá nhân.
- **Tính năng & Thành phần trên màn hình:**
  * Giao diện chat chuyên dụng gắn liền với ngữ cảnh của 1 file tài liệu cụ thể.
  * AI Gemini truy xuất các đoạn văn bản liên quan nhất (Chunks) và trả lời bám sát 100% nội dung gốc.
  * Trích dẫn đoạn nguồn cụ thể giúp học viên dễ dàng đối chiếu, triệt tiêu hoàn toàn hiện tượng AI bịa đặt (hallucination).
- **Hướng dẫn thao tác:** Nhập câu hỏi liên quan đến tài liệu (ví dụ: "Tóm tắt ý chính của chương 2", "Giải thích từ vựng kỹ thuật ở trang 5"). AI sẽ trả lời kèm trích dẫn đoạn tương ứng.

---

## CHƯƠNG 5: BỘ THẺ FLASHCARD THÔNG MINH & AI QUIZ (FLASHCARD & QUIZ)

### 5.1 Màn hình Danh sách Bộ thẻ (DeckListScreen)
- **Đường dẫn Route:** `/flashcards (Tab 4 trong thanh điều hướng)`
- **Mục đích:** Khám phá và lựa chọn các bộ thẻ từ vựng để ôn tập.
- **Tính năng & Thành phần trên màn hình:**
  * Các bộ thẻ phân loại theo chuẩn khung tham chiếu Châu Âu CEFR: Bộ thẻ A1, A2, B1, B2, C1, C2 tích hợp từ kho dữ liệu NKS SCRMAI EduWord API.
  * Hiển thị số lượng thẻ trong bộ, số thẻ cần ôn hôm nay (Due) và thanh tiến độ ghi nhớ tổng quan.
  * Nút chuyển sang "Bộ thẻ cá nhân" và nút "+ Tạo thẻ mới".
- **Hướng dẫn thao tác:** Chọn một bộ thẻ phù hợp với trình độ hiện tại của bạn để xem danh sách từ và bấm ôn tập.

### 5.2 Màn hình Chi tiết Bộ thẻ (DeckDetailScreen)
- **Đường dẫn Route:** `/deck-detail`
- **Mục đích:** Xem tổng quan nội dung và chọn chế độ học thẻ.
- **Tính năng & Thành phần trên màn hình:**
  * Xem danh sách toàn bộ từ vựng trong bộ thẻ kèm từ loại, phiên âm IPA, nghĩa tiếng Việt và ví dụ minh họa.
  * Thống kê số thẻ: Mới (New), Đang học (Learning), Đến hạn ôn (Review) và Đã thuộc (Mastered).
  * 2 nút hành động chính: "Bắt đầu ôn tập (SM-2)" và "Luyện trắc nghiệm (Quiz)".
- **Hướng dẫn thao tác:** Nhấn "Bắt đầu ôn tập" để vào chế độ lật thẻ 3D, hoặc nhấn "Luyện trắc nghiệm" để kiểm tra nhanh độ nhớ.

### 5.3 Màn hình Ôn tập Flashcard 3D (FlashcardReviewScreen)
- **Đường dẫn Route:** `/flashcard-review`
- **Mục đích:** Học từ vựng qua thuật toán lặp lại ngắt quãng SuperMemo-2 (SM-2).
- **Tính năng & Thành phần trên màn hình:**
  * Thẻ 3D hai mặt mượt mà: Mặt trước hiển thị Từ vựng, Phiên âm, Nút phát âm audio; Chạm vào thẻ để lật sang mặt sau xem Nghĩa tiếng Việt, Từ loại và Câu ví dụ minh họa.
  * 4 nút tự đánh giá mức độ ghi nhớ: "Quên rồi / Again" (ôn lại ngay), "Khó / Hard" (ôn lại sau 1 ngày), "Tốt / Good" (giãn cách theo SM-2), "Dễ / Easy" (tăng nhanh chu kỳ ôn).
  * Thuật toán SM-2 tự động tính toán lại hệ số dễ (ease_factor), chu kỳ ngày (interval_days) và ngày ôn kế tiếp (next_review_at).
- **Hướng dẫn thao tác:** Nhìn từ ở mặt trước $\rightarrow$ cố gắng nhớ nghĩa $\rightarrow$ chạm vào thẻ để lật mặt sau đối chiếu $\rightarrow$ bấm 1 trong 4 nút đánh giá bên dưới tương ứng với độ nhớ của bạn.

### 5.4 Màn hình Tạo thẻ thủ công (CreateFlashcardScreen)
- **Đường dẫn Route:** `/create-flashcard`
- **Mục đích:** Thêm từ vựng mới vào kho lưu trữ cá nhân.
- **Tính năng & Thành phần trên màn hình:**
  * Form nhập liệu: Từ vựng, Từ loại (Danh từ, Động từ, Tính từ...), Phiên âm IPA, Định nghĩa tiếng Việt, Câu ví dụ tiếng Anh và dịch nghĩa ví dụ.
  * Lựa chọn lưu vào bộ thẻ có sẵn hoặc tạo bộ thẻ mới.
- **Hướng dẫn thao tác:** Điền thông tin từ vựng bạn muốn lưu lại khi đọc sách hoặc xem phim, sau đó nhấn "Lưu thẻ".

### 5.5 Màn hình Bộ thẻ cá nhân (PersonalDecksScreen)
- **Đường dẫn Route:** `/personal-decks`
- **Mục đích:** Quản lý toàn bộ thẻ từ vựng do chính học viên tự tạo.
- **Tính năng & Thành phần trên màn hình:**
  * Hiển thị danh sách các thẻ tự tạo, hỗ trợ tìm kiếm từ khóa nhanh, chỉnh sửa nội dung thẻ hoặc xóa thẻ không còn nhu cầu ôn tập.
- **Hướng dẫn thao tác:** Duyệt danh sách thẻ của bạn, có thể chạm vào icon cây bút để sửa nghĩa hoặc icon thùng rác để xóa thẻ.

### 5.6 Màn hình Trắc nghiệm bộ thẻ AI Quiz (DeckQuizScreen)
- **Đường dẫn Route:** `/deck-quiz`
- **Mục đích:** Kiểm tra phản xạ ghi nhớ từ vựng qua hình thức trắc nghiệm.
- **Tính năng & Thành phần trên màn hình:**
  * Hệ thống tự động trích xuất các từ trong bộ thẻ làm câu hỏi và tạo 4 đáp án gây nhiễu.
  * Hiển thị thanh tiến trình số câu hỏi, đồng hồ bấm giờ và âm thanh phản hồi đúng/sai ngay lập tức.
- **Hướng dẫn thao tác:** Đọc từ vựng hiển thị ở trên và chạm chọn 1 trong 4 đáp án dịch nghĩa bên dưới.

### 5.7 Màn hình Kết quả ôn tập (ReviewResultScreen)
- **Đường dẫn Route:** `/review-result`
- **Mục đích:** Tổng kết hiệu suất phiên học từ vựng.
- **Tính năng & Thành phần trên màn hình:**
  * Biểu đồ tròn trực quan thống kê số thẻ đã ôn: Số thẻ Mastered, Learning, Cần ôn lại.
  * Tỷ lệ trả lời chính xác (%) và thời gian hoàn thành phiên học.
  * Cộng điểm kinh nghiệm XP và cập nhật tiến độ giữ chuỗi Streak ngày.
- **Hướng dẫn thao tác:** Xem thành tích vừa đạt được, bấm "Ôn tiếp bộ thẻ khác" hoặc "Quay về Trang chủ".

---

## CHƯƠNG 6: PHÂN HỆ LUYỆN NGHE CHUYÊN SÂU (LISTENING HUB)

### 6.1 Màn hình Trung tâm Luyện nghe (ListeningHubScreen)
- **Đường dẫn Route:** `/listening, /skill/listening`
- **Mục đích:** Cổng truy cập vào toàn bộ các chế độ luyện nghe tiếng Anh.
- **Tính năng & Thành phần trên màn hình:**
  * 3 phân khu luyện nghe cốt lõi: Chép chính tả (Dictation), Luyện âm chuẩn quốc tế (IPA), và Đề thi nghe Cambridge IELTS.
  * Thống kê tổng số phút đã luyện nghe và điểm nghe trung bình.
- **Hướng dẫn thao tác:** Chọn 1 trong 3 chuyên mục luyện nghe bên dưới tùy theo mục tiêu học tập trong ngày.

### 6.2 Màn hình Thư viện Chép chính tả (DictationLibraryScreen)
- **Đường dẫn Route:** `/dictation`
- **Mục đích:** Chọn bài luyện chép chính tả theo chủ đề và trình độ.
- **Tính năng & Thành phần trên màn hình:**
  * Danh mục bài nghe phân cấp từ Cơ bản (A1–A2) đến Học thuật chuyên sâu (IELTS / TED Talks).
  * Hiển thị độ dài đoạn audio, số lượng từ cần chép và mức độ hoàn thành bài tập.
- **Hướng dẫn thao tác:** Chọn một bài nghe trong thư viện và nhấn "Bắt đầu luyện chép".

### 6.3 Màn hình Phòng luyện Chép chính tả (ListeningDictationScreen)
- **Đường dẫn Route:** `/dictation/practice`
- **Mục đích:** Luyện nghe chi tiết từng từ và gõ lại văn bản chính xác.
- **Tính năng & Thành phần trên màn hình:**
  * Audio Player chuyên dụng: Tự động lặp lại từng câu, tùy chỉnh tốc độ phát (0.75x, 1.0x, 1.25x), nút tua lùi 5 giây.
  * Ô nhập liệu văn bản có hỗ trợ phím tắt và nút "Kiểm tra đáp án".
  * Cơ chế so khớp từng từ (Word-by-word diff): Tô đỏ từ gõ sai/thiếu và tô xanh từ gõ chính xác.
- **Hướng dẫn thao tác:** Bấm nghe câu $\rightarrow$ gõ lại câu bạn nghe được vào ô trống $\rightarrow$ bấm "Kiểm tra" $\rightarrow$ xem đối chiếu lỗi sai để rút kinh nghiệm.

### 6.4 Màn hình Luyện phát âm chuẩn IPA (ListeningIpaScreen)
- **Đường dẫn Route:** `/listening/ipa`
- **Mục đích:** Chuẩn hóa nền tảng 44 âm quốc tế IPA.
- **Tính năng & Thành phần trên màn hình:**
  * Bảng phiên âm chuẩn quốc tế IPA chia thành 3 nhóm rõ ràng: Nguyên âm đơn (Monophthongs), Nguyên âm đôi (Diphthongs) và Phụ âm (Consonants).
  * Chạm vào bất kỳ âm nào để nghe phát âm chuẩn của người bản xứ và xem các từ ví dụ minh họa phổ biến.
- **Hướng dẫn thao tác:** Chạm vào ký tự phiên âm để nghe âm mẫu nhiều lần cho đến khi phân biệt rõ ràng.

### 6.5 Màn hình Danh sách Đề thi Cambridge Listening (CambridgeTestsListScreen)
- **Đường dẫn Route:** `/listening/cambridge`
- **Mục đích:** Luyện đề thi Cambridge IELTS Listening thực tế.
- **Tính năng & Thành phần trên màn hình:**
  * Danh sách trọn bộ các đề Listening từ Cambridge IELTS 15 đến 19.
  * Mỗi đề thi chuẩn gồm 4 Section với 40 câu hỏi trắc nghiệm, điền từ và hoàn thành biểu mẫu.
- **Hướng dẫn thao tác:** Chọn bộ đề Cambridge muốn thi thử và nhấn "Vào phòng thi".

### 6.6 Màn hình Phòng thi nghe Cambridge (ListeningTestScreen)
- **Đường dẫn Route:** `/listening/test`
- **Mục đích:** Trải nghiệm phòng thi nghe chuẩn hóa.
- **Tính năng & Thành phần trên màn hình:**
  * Phát audio bài thi liên tục, câu hỏi hiển thị dạng biểu mẫu hoặc trắc nghiệm song song.
  * Đồng hồ đếm ngược thời gian làm bài; tự động lưu câu trả lời ngay khi tích chọn.
- **Hướng dẫn thao tác:** Đeo tai nghe, tập trung nghe bài và điền đáp án. Khi hết giờ, bấm "Nộp bài" để chấm điểm.

### 6.7 Màn hình Kết quả thi nghe (ListeningResultScreen)
- **Đường dẫn Route:** `/listening/result`
- **Mục đích:** Xem điểm số và giải thích chi tiết đề thi nghe.
- **Tính năng & Thành phần trên màn hình:**
  * Quy đổi điểm thi ra Band điểm IELTS tương ứng (ví dụ: 30/40 câu đúng = Band 7.0 Listening).
  * Hiển thị toàn bộ Transcript bài nghe có đánh dấu highlight vị trí chứa thông tin đáp án.
- **Hướng dẫn thao tác:** Xem lại các câu làm sai và đọc phần Transcript giải thích để hiểu lý do bị lừa.

---

## CHƯƠNG 7: PHÂN HỆ LUYỆN NÓI CHUYÊN SÂU (SPEAKING HUB)

### 7.1 Màn hình Trung tâm Luyện nói (SpeakingHubScreen)
- **Đường dẫn Route:** `/speaking, /skill/speaking`
- **Mục đích:** Cổng điều hướng các phân hệ luyện kỹ năng Nói tiếng Anh.
- **Tính năng & Thành phần trên màn hình:**
  * 3 phân hệ luyện nói: IELTS Speaking Forecast (Dự đoán đề theo quý), Vòng quay Speaking Roulette (Phản xạ ngẫu nhiên), và Luyện nói nhại Shadowing.
  * Thống kê số lượt luyện nói và điểm phát âm trung bình do AI đánh giá.
- **Hướng dẫn thao tác:** Chọn hình thức luyện nói bạn mong muốn rèn luyện hôm nay.

### 7.2 Màn hình Bộ đề dự đoán Speaking Forecast (SpeakingForecastScreen)
- **Đường dẫn Route:** `/speaking/forecast`
- **Mục đích:** Cập nhật ngân hàng câu hỏi đề thi IELTS Speaking mới nhất.
- **Tính năng & Thành phần trên màn hình:**
  * Bộ đề Forecast được cập nhật liên tục theo quý (Quý 1, Quý 2, Quý 3 trong năm).
  * Phân chia thành 3 mục riêng biệt: Part 1 Chủ đề bắt buộc, Part 1 Chủ đề ngẫu nhiên, và Part 2 & 3 Chủ đề chuyên sâu.
- **Hướng dẫn thao tác:** Chọn phần thi bạn muốn luyện (Part 1, Part 2 hoặc Part 3).

### 7.3 Màn hình Speaking Part 1 Chủ đề bắt buộc (SpeakingPart1CompulsoryScreen)
- **Đường dẫn Route:** `/speaking/part1-compulsory`
- **Mục đích:** Luyện các chủ đề cốt lõi luôn xuất hiện trong kỳ thi.
- **Tính năng & Thành phần trên màn hình:**
  * Các chủ đề cố định: Work / Study (Công việc / Học tập), Hometown (Quê hương), Accommodation (Nơi ở).
  * Mỗi chủ đề đi kèm 4–6 câu hỏi kinh điển kèm dàn ý câu trả lời mẫu.
- **Hướng dẫn thao tác:** Chọn 1 chủ đề, bấm "Luyện tập" để vào phòng thu âm trả lời.

### 7.4 Màn hình Speaking Part 1 Danh sách chủ đề (SpeakingPart1TopicsScreen)
- **Đường dẫn Route:** `/speaking/part1-topics`
- **Mục đích:** Luyện các chủ đề xoay vòng Part 1.
- **Tính năng & Thành phần trên màn hình:**
  * Hơn 30 chủ đề quen thuộc: Âm nhạc, Thể thao, Thời tiết, Mạng xã hội, Nấu ăn, Du lịch...
  * Cung cấp từ vựng đắt giá (Collocations / Idioms) phù hợp cho từng chủ đề.
- **Hướng dẫn thao tác:** Tìm kiếm chủ đề bạn muốn luyện và nhấn vào thẻ để xem bộ câu hỏi.

### 7.5 Màn hình Speaking Part 2 & 3 Chuyên sâu (SpeakingPart23Screen)
- **Đường dẫn Route:** `/speaking/part2-3`
- **Mục đích:** Luyện nói độc thoại 2 phút (Part 2) và thảo luận phản biện (Part 3).
- **Tính năng & Thành phần trên màn hình:**
  * Part 2: Thẻ gợi ý Cue Card chuẩn với 4 câu hỏi định hướng, tích hợp đồng hồ bấm giờ 1 phút chuẩn bị và 2 phút nói.
  * Part 3: Các câu hỏi tư duy xã hội mở rộng phát triển từ chủ đề của Part 2.
- **Hướng dẫn thao tác:** Đọc đề bài Cue Card, nhấn "Bắt đầu 1 phút chuẩn bị", sau đó nhấn "Ghi âm" và trình bày bài nói trong 2 phút.

### 7.6 Màn hình Phòng luyện nói & AI Chấm phát âm (SpeakingPracticeScreen)
- **Đường dẫn Route:** `/speaking/practice`
- **Mục đích:** Ghi âm câu trả lời thực tế và nhận phản hồi chi tiết từ AI Gemini.
- **Tính năng & Thành phần trên màn hình:**
  * Hiển thị câu hỏi tiếng Anh, gợi ý từ vựng nên dùng và câu trả lời mẫu đạt Band 8.0+.
  * Bộ ghi âm tích hợp nút Thu âm / Dừng / Nghe lại giọng đọc của mình.
  * AI Gemini phân tích: Chấm điểm phát âm tổng thể (Pronunciation), Độ trôi chảy (Fluency), Từ vựng sử dụng và gợi ý cấu trúc nâng cấp band điểm.
- **Hướng dẫn thao tác:** Nhấn nút micro màu đỏ để bắt đầu ghi âm câu trả lời $\rightarrow$ Nhấn dừng $\rightarrow$ Nhấn "AI Chấm điểm" để xem bảng nhận xét chi tiết.

### 7.7 Màn hình Vòng quay Speaking Roulette (SpeakingRouletteScreen)
- **Đường dẫn Route:** `/speaking/roulette`
- **Mục đích:** Rèn luyện khả năng phản xạ nói tức thì không được chuẩn bị trước.
- **Tính năng & Thành phần trên màn hình:**
  * Vòng quay may mắn đồ họa đẹp mắt chứa các chủ đề bất ngờ.
  * Khi vòng quay dừng lại, hệ thống đếm ngược 5 giây và yêu cầu học viên nói liên tục trong 45 giây.
- **Hướng dẫn thao tác:** Chạm nút "Quay ngay" ở giữa vòng quay $\rightarrow$ Khi kim chỉ vào chủ đề nào, hãy lập tức phản xạ trả lời câu hỏi xuất hiện.

### 7.8 Màn hình Thư viện Luyện nói Shadowing (SpeakingShadowingLibraryScreen)
- **Đường dẫn Route:** `/speaking/shadowing`
- **Mục đích:** Lựa chọn bài nói nhại để cải thiện ngữ điệu và phát âm.
- **Tính năng & Thành phần trên màn hình:**
  * Thư viện các đoạn hội thoại và bài diễn thuyết ngắn (30–60 giây) từ người bản xứ Anh - Anh và Anh - Mỹ.
  * Phân cấp độ theo CEFR từ A2 đến C1 kèm chủ đề đa dạng.
- **Hướng dẫn thao tác:** Chọn một bài nói có ngữ điệu bạn yêu thích để bắt đầu luyện Shadowing.

### 7.9 Màn hình Phòng luyện Shadowing từng câu (SpeakingShadowingScreen)
- **Đường dẫn Route:** `/speaking/shadowing/practice`
- **Mục đích:** Luyện nói nhại theo từng câu với công nghệ so sánh âm thanh.
- **Tính năng & Thành phần trên màn hình:**
  * Hiển thị từng câu đơn kèm phiên âm IPA và bản dịch tiếng Việt.
  * Nghe câu mẫu của người bản ngữ $\rightarrow$ Học viên bấm ghi âm nhại lại chính xác ngữ điệu, nối âm và trọng âm câu.
  * AI so sánh độ tương đồng giọng đọc và đánh giá màu sắc trực quan (Xanh: chuẩn, Vàng: tạm được, Đỏ: sai âm).
- **Hướng dẫn thao tác:** Bấm nghe câu mẫu 2–3 lần $\rightarrow$ Nhấn giữ nút ghi âm và đọc nhại theo cùng tốc độ $\rightarrow$ Thả tay ra để AI phân tích độ tương đồng.

---

## CHƯƠNG 8: PHÂN HỆ LUYỆN ĐỌC CHUYÊN SÂU (READING HUB)

### 8.1 Màn hình Trung tâm Luyện đọc (ReadingHubScreen)
- **Đường dẫn Route:** `/reading, /skill/reading`
- **Mục đích:** Cổng truy cập vào các bài tập và đề thi Đọc hiểu tiếng Anh.
- **Tính năng & Thành phần trên màn hình:**
  * Danh mục đề thi Cambridge Reading, Luyện đọc bài ngắn theo chủ đề và Luyện mẹo các dạng câu hỏi (Skimming / Scanning).
  * Thống kê tốc độ đọc trung bình (Words per minute - WPM) và điểm số các bài đọc gần nhất.
- **Hướng dẫn thao tác:** Chọn bộ đề Cambridge Reading để bắt đầu làm bài thi thử.

### 8.2 Màn hình Danh sách Đề thi Cambridge Reading (CambridgeReadingTestsScreen)
- **Đường dẫn Route:** `/reading/cambridge`
- **Mục đích:** Chọn đề thi đọc học thuật theo từng cuốn Cambridge.
- **Tính năng & Thành phần trên màn hình:**
  * Tổng hợp đầy đủ đề Reading Passage 1, Passage 2, Passage 3 từ Cambridge IELTS 15 đến 19.
  * Hiển thị độ dài đoạn văn (700–900 từ), chủ đề khoa học/xã hội và thời gian tiêu chuẩn làm bài (20 phút/passage).
- **Hướng dẫn thao tác:** Chọn một bài đọc và nhấn "Bắt đầu làm bài".

### 8.3 Màn hình Phòng luyện đọc Cambridge Split-screen (ReadingPracticeScreen)
- **Đường dẫn Route:** `/reading/practice`
- **Mục đích:** Làm bài đọc hiểu trên giao diện tối ưu chuẩn thi trên máy tính.
- **Tính năng & Thành phần trên màn hình:**
  * Giao diện chia đôi màn hình (Split-screen): Cột bên trái hiển thị toàn bộ bài đọc (Passage View); Cột bên phải hiển thị danh sách câu hỏi; Hai bên cuộn độc lập mượt mà.
  * Ma trận nhảy nhanh câu hỏi (Matrix Jump Modal): Nút lưới câu hỏi phía dưới cho phép chuyển nhanh tới câu bất kỳ (1 đến 13 hoặc 1 đến 40) mà không cần cuộn tìm.
  * Hỗ trợ đầy đủ các dạng câu hỏi IELTS Reading: True/False/Not Given, Yes/No/Not Given, Matching Headings, Summary Completion, Multiple Choice.
  * Đồng hồ đếm ngược thời gian và nút nộp bài kiểm tra.
- **Hướng dẫn thao tác:** Đọc văn bản bên trái, chọn đáp án tương ứng bên phải. Muốn xem câu hỏi nào, bấm icon ma trận câu hỏi ở góc màn hình để nhảy tới câu đó. Hết giờ nhấn "Nộp bài".

### 8.4 Màn hình Kết quả & Giải thích chi tiết Reading (ReadingResultScreen)
- **Đường dẫn Route:** `/reading/result`
- **Mục đích:** Xem điểm thi và giải thích cặn kẽ từng câu hỏi.
- **Tính năng & Thành phần trên màn hình:**
  * Hiển thị số câu đúng/sai và Band điểm quy đổi (ví dụ: 35/40 = Band 8.0 Reading).
  * Thẻ giải thích chi tiết (Explanation Cards) cho từng câu: Trích dẫn chính xác đoạn văn chứa đáp án (Evidence), giải thích từ đồng nghĩa (Paraphrasing) và phân tích tại sao các lựa chọn khác sai.
- **Hướng dẫn thao tác:** Chạm vào các câu làm sai để mở thẻ giải thích, đọc đoạn trích dẫn để hiểu cách tác giả bẫy từ vựng.

---

## CHƯƠNG 9: PHÂN HỆ LUYỆN VIẾT CHUYÊN SÂU (WRITING HUB)

### 9.1 Màn hình Trung tâm Luyện viết (WritingHubScreen)
- **Đường dẫn Route:** `/writing, /skill/writing`
- **Mục đích:** Cổng truy cập vào các bài tập rèn luyện kỹ năng Viết.
- **Tính năng & Thành phần trên màn hình:**
  * 2 chuyên mục lớn: Luyện đề thi IELTS Writing (Task 1 & Task 2) và Chuyên mục Luyện dịch câu song ngữ Việt - Anh.
  * Thống kê số lượng bài luận đã nộp và biểu đồ tiến bộ điểm viết qua các tuần.
- **Hướng dẫn thao tác:** Chọn "Luyện đề IELTS Writing" nếu bạn muốn viết bài luận hoàn chỉnh, hoặc chọn "Luyện dịch câu" nếu muốn củng cố ngữ pháp câu ngắn.

### 9.2 Màn hình Danh sách Đề thi viết (WritingTestsListScreen)
- **Đường dẫn Route:** `/writing/tests`
- **Mục đích:** Khám phá ngân hàng đề thi IELTS Writing thực tế.
- **Tính năng & Thành phần trên màn hình:**
  * Task 1: Đầy đủ các dạng biểu đồ (Line graph, Bar chart, Pie chart, Table, Map, Process).
  * Task 2: Các dạng bài nghị luận xã hội kinh điển (Agree/Disagree, Discuss both views, Advantages/Disadvantages, Problem & Solution).
- **Hướng dẫn thao tác:** Chọn dạng bài bạn muốn luyện và bấm "Viết bài ngay".

### 9.3 Màn hình Phòng thi viết & AI Chấm bài (WritingPracticeScreen)
- **Đường dẫn Route:** `/writing/practice`
- **Mục đích:** Soạn thảo bài viết và nhận điểm số nhận xét chuẩn giám khảo từ AI Gemini.
- **Tính năng & Thành phần trên màn hình:**
  * Đề bài chi tiết kèm ảnh biểu đồ minh họa rõ nét (đối với Task 1).
  * Trình soạn thảo văn bản chuyên dụng: Bộ đếm số từ tự động theo thời gian thực (Cảnh báo khi chưa đủ 150 từ cho Task 1 hoặc 250 từ cho Task 2), đồng hồ đếm ngược làm bài (20 phút / 40 phút).
  * AI Writing Evaluator chấm điểm theo 4 tiêu chí chuẩn IELTS: Task Achievement/Response, Coherence & Cohesion, Lexical Resource, Grammatical Range & Accuracy.
  * Gạch chân các lỗi ngữ pháp/từ vựng trong bài và gợi ý câu viết lại nâng cấp lên Band 7.5+.
- **Hướng dẫn thao tác:** Soạn thảo bài luận vào ô trống $\rightarrow$ Theo dõi số lượng từ ở góc dưới $\rightarrow$ Nhấn "Nộp bài để AI Chấm điểm" $\rightarrow$ Đọc bảng điểm 4 tiêu chí và các câu gợi ý nâng cấp.

### 9.4 Màn hình Trung tâm Luyện dịch câu (WritingTranslationHubScreen)
- **Đường dẫn Route:** `/writing/translation`
- **Mục đích:** Củng cố tư duy chuyển đổi ngôn ngữ Việt sang Anh.
- **Tính năng & Thành phần trên màn hình:**
  * Giới thiệu phương pháp luyện dịch song ngữ theo cấu trúc ngữ pháp và cụm từ cố định (Collocations).
  * Thống kê tổng số câu đã dịch đúng và huy hiệu dịch thuật đã đạt được.
- **Hướng dẫn thao tác:** Nhấn "Bắt đầu luyện dịch" để xem danh sách các chủ đề ngữ pháp câu.

### 9.5 Màn hình Chủ đề Luyện dịch câu (WritingTranslationTopicsScreen)
- **Đường dẫn Route:** `/writing/translation/topics`
- **Mục đích:** Chọn chủ đề cấu trúc ngữ pháp cần rèn luyện.
- **Tính năng & Thành phần trên màn hình:**
  * Các chủ đề ngữ pháp then chốt: Mệnh đề quan hệ, Câu điều kiện nâng cao, Cấu trúc đảo ngữ (Inversion), Thể bị động đặc biệt, Cụm danh từ nâng cao (Noun phrases).
  * Mỗi chủ đề chứa 10–15 câu bài tập thực hành từ dễ đến khó.
- **Hướng dẫn thao tác:** Chọn một chủ đề ngữ pháp bạn còn yếu để tiến hành làm bài tập dịch.

### 9.6 Màn hình Chi tiết bài tập Luyện dịch (WritingTranslationScreen)
- **Đường dẫn Route:** `/writing/translation/detail`
- **Mục đích:** Xem danh sách câu hỏi trong một chủ đề luyện dịch.
- **Tính năng & Thành phần trên màn hình:**
  * Hiển thị danh sách các câu tiếng Việt cần dịch trong chủ đề kèm trạng thái đã hoàn thành hay chưa.
- **Hướng dẫn thao tác:** Chạm vào câu bạn muốn làm để mở giao diện phòng luyện dịch.

### 9.7 Màn hình Phòng luyện dịch câu (WritingTranslationPracticeScreen)
- **Đường dẫn Route:** `/writing/translation/practice`
- **Mục đích:** Gõ câu dịch tiếng Anh và so sánh với câu mẫu.
- **Tính năng & Thành phần trên màn hình:**
  * Hiển thị câu tiếng Việt gốc và các từ khóa gợi ý (Keywords) nên dùng.
  * Ô gõ văn bản tiếng Anh; Phím tắt xem gợi ý nếu gặp bế tắc.
  * Khi bấm "Kiểm tra", hệ thống so khớp đối chiếu câu dịch của bạn với 3 cách dịch chuẩn của người bản ngữ, phân tích ngữ pháp chi tiết.
- **Hướng dẫn thao tác:** Đọc câu tiếng Việt $\rightarrow$ Gõ câu tiếng Anh tương ứng $\rightarrow$ Bấm "Kiểm tra" $\rightarrow$ Đối chiếu với câu dịch mẫu để học thêm các cách diễn đạt tương đương.

---

## CHƯƠNG 10: PHÂN HỆ QUẢN TRỊ VIÊN (WEB ADMIN)

### 10.1 Màn hình Bảng điều khiển Quản trị (AdminDashboardScreen)
- **Đường dẫn Route:** `/admin/dashboard (Chỉ build riêng trong target main_admin.dart)`
- **Mục đích:** Dành riêng cho Quản trị viên (Administrator) vận hành hệ thống.
- **Tính năng & Thành phần trên màn hình:**
  * Thống kê tổng quan thời gian thực: Tổng số học viên đăng ký, Số lượng lượt học trong ngày, Số thẻ Flashcard đã tạo, Thống kê mức độ sử dụng AI Tutor.
  * Quản lý nội dung học tập: Quản lý danh mục khóa học, bài học, ngân hàng câu hỏi trắc nghiệm.
  * Kiểm duyệt nội dung do AI sinh (Flashcard, Quiz, bài đọc do AI tạo) trước khi xuất bản rộng rãi cho toàn thể học viên.
  * Theo dõi chi phí token AI và giám sát lỗi kết nối hệ thống.
- **Hướng dẫn thao tác:** Đăng nhập bằng tài khoản Administrator trên trình duyệt web máy tính để theo dõi số liệu và kiểm duyệt nội dung.

---

