# StudyDeck AI · dữ liệu cũ
Bản lưu để đối chiếu, không phải bản phát hành. Mốc gốc: [main tại `a52a987`](https://github.com/leduchai1784/StudyDeckAI/blob/a52a9878f1ea8a5bb15bbf3e391ff6da11279737/README.md). Cây hiện tại chỉ chứa dữ liệu/tài liệu lưu trữ; không phải app chạy được. Nhánh giữ quan hệ lịch sử với commit gốc để truy xuất nguồn. Không merge vào `main` hoặc `dataset`.

## Nội dung lưu
- `data-old/legacy/vocabulary/`: 380 thẻ từ vựng Word Atlas đã dùng trong 19 chủ đề của app. Giữ nguyên từng ID, thứ tự và trạng thái `pending`.
- `data-old/legacy/practice/`: mẫu ngữ pháp và đọc do nhóm StudyDeck biên soạn với hỗ trợ AI, đang chờ duyệt. Tệp `.dart.txt` là ảnh chụp dữ liệu gốc, không phải mã chạy trên nhánh. Đáp án trong các mẫu này là đáp án **luyện tập**, không đưa vào payload công khai của app hoặc RAG.
- `data-old/sources/word-atlas/`: bản nguồn văn bản được app ghim, 7.298 mục, cùng giấy phép và ghi công. Đây không phải 7.298 thẻ đang có trong app.
- [INVENTORY.csv](data-old/INVENTORY.csv): vị trí tệp gốc và quyết định lưu/không sao chép. [MANIFEST.json](data-old/MANIFEST.json): SHA-256 theo byte cho các tệp lưu.

**Ghi công:** [Word Atlas contributors](https://github.com/designfuchen/word-atlas) — [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) trong phạm vi quyền của nguồn. Bản nguồn không sửa byte so với snapshot trong app. Bộ 380 thẻ là bản chọn lọc, bổ sung ID và dịch Việt có hỗ trợ AI của StudyDeck; xem [provenance](data-old/sources/word-atlas/STUDYDECK_PROVENANCE.md).

Các tệp có nội dung The IELTS Dictionary/Cambridge hoặc chưa xác minh quyền chỉ được kiểm kê, không sao chép nội dung sang cây này. Kiểm kê không phải chứng nhận bản quyền. Không xuất dữ liệu người dùng, tiến độ, flashcard cá nhân, seed SQL hoặc dữ liệu Supabase. Không đổi app, IDs hay nhánh dataset mới.
