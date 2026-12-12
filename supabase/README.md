# Supabase

Project đích là `sxrbxlsuuqidjrpgzxwb`. `config.toml` dùng tên `studydeckai` cho môi trường CLI local.

Khi bật GitHub Integration trong Supabase Dashboard, chọn repo `leduchai1784/StudyDeckAI` và đặt **Working directory** là `.` vì `supabase/` nằm ở gốc repo. Tích hợp đọc cấu hình và migration đã được đưa lên GitHub. [Tài liệu Supabase GitHub Integration](https://supabase.com/docs/guides/deployment/branching/github-integration)

Đặt migration đã kiểm tra trong `migrations/`. Các file SQL cũ vẫn nằm ở gốc repo để đối chiếu. Giữ chúng ngoài luồng migration vì một số file lệch schema và `supabase_seed_data.sql` cấp quyền rộng rồi tắt RLS.

Xem [thứ tự dựng bảng cho project mới](../KE_HOACH_BANG_SUPABASE_MOI.md) để biết nhóm nào đã được app sử dụng.

## Schema và dữ liệu mẫu

Migration [studydeck_initial_schema.sql](migrations/20261212044447_studydeck_initial_schema.sql) dành cho database mới. Migration tạo 32 bảng nghiệp vụ và bật RLS cho tất cả bảng.

| Nhóm | Bảng |
| --- | --- |
| Hồ sơ và khóa học | `users`, `courses`, `lessons`, `vocabulary`, `eduwords` |
| Flashcard và quiz | `decks`, `flashcards`, `quizzes`, `questions`, `quiz_results`, `quiz_answers` |
| Listening, Dictation và IPA | `listening_tests`, `listening_sections`, `listening_questions`, `listening_results`, `dictation_exercises`, `dictation_sentences`, `dictation_submissions`, `ipa_categories`, `ipa_questions` |
| Reading, Speaking và Writing | `reading_tests`, `reading_passages`, `reading_questions`, `reading_results`, `speaking_topics`, `speaking_questions`, `speaking_practice_records`, `writing_submissions` |
| Tài liệu và cá nhân hóa | `documents`, `document_chunks`, `learning_logs`, `recommendations` |

`public.users.id` tham chiếu `auth.users.id`. Bảng tiến độ tham chiếu hồ sơ và học liệu tương ứng. `learning_logs.reference_id` có thể trỏ đến nhiều loại đối tượng và được diễn giải theo `activity_type`.

Học liệu công khai dành cho luyện tập có sẵn đáp án và lời giải. Các bản ghi cá nhân chỉ hiển thị cho chủ sở hữu. Điểm quiz, kết quả chấm Writing/Speaking, đoạn tài liệu và đề xuất do server ghi. Điểm tự báo cáo ở Reading, Listening và Dictation dùng để theo dõi luyện tập, không dùng làm điểm đánh giá có xác thực.

Khi nối chức năng tải tài liệu, `documents.file_path` là đường dẫn đối tượng bắt đầu bằng UUID của chủ sở hữu. Cần cấu hình bucket riêng tư và policy Storage trước khi cho app tải file hoặc cho worker RAG đọc file.

Sau khi CLI đăng nhập, kiểm tra đúng project đích và xem trước migration từ gốc repo:

```powershell
npx.cmd --yes supabase db push --remote=sxrbxlsuuqidjrpgzxwb --skip-vault --dry-run
```

Áp dụng migration trước, sau đó nạp [seed học liệu](seed.sql) bằng quyền quản trị. Để tạo tiến độ mẫu, đăng ký tài khoản thử qua Supabase Auth và thay UUID ở dòng `demo_user` trong [seed tài khoản thử](seed_demo_account.sql) trước khi chạy. Seed có thể chạy lại và giữ các bản ghi đã có. Tài liệu RAG mẫu minh họa cấu trúc dữ liệu. File PDF và embedding cần được cấp từ pipeline thực tế.
