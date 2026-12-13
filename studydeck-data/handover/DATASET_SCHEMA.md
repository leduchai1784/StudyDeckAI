# Dataset Schema Inventory

Các thư mục schema: common, governance, curriculum, vocabulary, grammar, activities, assessment, skills, recommendation, rag, agent, evaluation. Mỗi file có `$schema` Draft 2020-12, `$id` offline và giới hạn object bằng additionalProperties hoặc schema kiểu map cụ thể. Bản Phase 2 dùng profile tương thích riêng; Phase 3 field và payload authoring không được ghép ngược lên 350 outline. Danh sách schema và checksum chính xác trong `../DATASET_MANIFEST.json`; bảng trường truy vấn được nằm ở `DATA_DICTIONARY.csv`.

JSON Schema kiểm cấu trúc, type/enum, payload phân biệt, cardinality, format và provenance envelope; Python validator kiểm điều kiện liên tệp (ID/graph, answer, timeline, plan, license/review, split, checksum), đối chiếu baseline. Validation báo import-level compatibility nhưng không kết nối production hoặc tạo migration. Không tự động tạo tables từ schema.
