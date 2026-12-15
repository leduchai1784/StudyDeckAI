# Vocabulary Data Cleaning & Quality Assurance

## Phase B — làm sạch thực tế, 2026-12-15

**LOCAL_VERIFIED candidate/patch; linguistic validation PARTIAL; chưa expert
approval/production eligibility. Không cập nhật Supabase, không Phase 6 DONE.**
Phần Audit bên dưới được giữ làm lịch sử before. Những câu “0 changes/chưa đọc
Cloud/chưa sinh SQL” ở phần lịch sử không mô tả kết quả Phase B hiện tại.

### Những nội dung thực sự đã sửa

Pipeline `tool/vocabulary_cleaning.py` tái sử dụng extract/fields/inspect,
duplicate detection và hashing từ `tool/vocabulary_quality.py`. Kết quả cuối:
**`scratch/vocabulary-quality/phase-b-20261215-v4/`**. Không sửa assets, dataset
nguồn hoặc app. Candidate local có **19 bản ghi được cải thiện**:

- **16 IELTS Legacy** được bổ sung definition EN, IPA UK, POS và example EN,
  đồng bộ projection/payload. Gồm14 từ: opportunity, soil, policy, mental,
  prevent, fitness, demand, stress, recycle, laboratory, climate, crop,
  responsibility, volunteer. Hai membership fitness/responsibility cùng được
  giữ; không gộp UUID.
- **3 volunteer** ở IELTS Open, expanded CEFR và expanded topic được sửa ví dụ
  dùng động từ sang câu danh từ có sẵn trong nguồn:
  `A volunteer helped us carry the boxes upstairs.` Definition/POS chọn nghĩa
  người tình nguyện. Ví dụ trước dùng `students to volunteer` là động từ.
- **3 example_vi cũ đặt rỗng**, vì dịch câu EN đã thay; giữ bản dịch cũ trong
  provenance/before-image, không sinh bản dịch mới. Hai source_example_index có
  sẵn đổi1→0. Các ví dụ everyday/IELTS khác vẫn là ví dụ entry-level của nguồn,
  không tự coi đúng cho mọi sense.
- **67 cải thiện field logic**:16 definition +16 IPA +16 POS +19 example.
  Manifest có **142 field patches**:118 field nội dung ở projection/payload,
  3 vô hiệu hóa bản dịch cũ,2 source-example mapping,19 cleaning_provenance.
  SQL tác động **19 vocabulary rows +11 lesson rows**.
- **0 nghĩa VI mới**: không tìm được record thiếu VI có donor đáp ứng điều kiện
  cùng source-sense/POS đã xác minh. Không dịch mới/hạ tiêu chuẩn để giảm missing.

### Bằng chứng và giới hạn enrichment

Nguồn EN/IPA/POS/example là snapshot Word Atlas đã có sẵn
`tool/content_sources/word_atlas.json`, SHA256
`c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5`.
Giữ attribution `Word Atlas contributors — CC BY 4.0`, license notice local ở
`tool/content_sources/README.md` / `WORD_ATLAS_LICENSE.md`, source hash,
entry/sense/example index và thông báo nguồn dùng AI, chưa proofread từng entry.
Không crawl, gọi API, Gemini hoặc provider mới.

`ALIGNMENTS` là danh sách đối chiếu nghĩa/POS cụ thể: meaning VI hiện hữu phải
khớp anchor; có donor cùng nghĩa gắn source-sense/POS; definition/POS donor khớp
snapshot pinned; từng example được đọc đối chiếu với nghĩa/POS được chọn.
EN/IPA copy nguyên văn. `sense_alignment_decisions.json` và provenance từng
field lưu rationale và UUID donor. Đây là **source-backed candidate do agent
đối chiếu**, không phải xác nhận của reviewer/người bản ngữ/chuyên gia.
Không đổi source ID, sense ID, UUID, topic membership hoặc các approval flags.

Không copy bằng mặt chữ. Donor xung đột bị giữ cho review; không truyền IPA/ví dụ
entry-level cho mọi sense. Produce có IPA nhiều POS và các trường hợp chưa rõ
nghĩa/POS vẫn nằm ở queue. 284 Legacy còn lại chưa được bổ sung bốn trường thiếu.

### Before / after

| Chỉ tiêu | Before audit / Cloud mới | After candidate |
|---|---:|---:|
| Records |15.960|15.960|
| Thiếu nghĩa VI |14.385|14.385|
| Thiếu IPA chính / mọi biến thể |2.565|2.549|
| Thiếu definition EN |2.566|2.550|
| Thiếu example EN |2.565|2.549|
| IELTS Legacy thiếu POS |300|284|
| Record cải thiện |0|19|
| Xóa / merge / tự duyệt |0|0|

Missing chồng lấn; không cộng thành số record lỗi duy nhất.

### Xác minh nhóm ưu tiên và560 từ đủ trường chính

`priority_membership.json` định danh từng UUID/lesson/original ID. P0 theo
namespace; P1 phải có **join_status=enriched_word_atlas**, không tính nhầm101
`word_only_pos_diff` là đã enrichment.

| Nhóm | Records thực | Đủ6 field before→after | Đề cử kỹ thuật before→after | Cải thiện |
|---|---:|---:|---:|---:|
| P0: CEFR180 + Open380 + Legacy300 |860|560→576|535→551|17|
| P1: expanded CEFR đã enriched |5.536|334→334|181→181|1|
| P2: phần còn lại, gồm seed |9.564|380→380|355→356|1|

Đã kiểm toàn180 CEFR +380 Open về completeness, POS nhận diện được,
projection/payload, literal-headword triage, IPA nhiều POS và source agreement.
**380/380 Open khớp term/definition/POS với source-sense pinned**. **180 CEFR gốc
chưa có dictionary provenance tương đương**; không tự gán Word Atlas hoặc tuyên
bố đã xác minh ngôn ngữ bằng dictionary. Trong560 từ:23 có literal-headword
triage,2 có IPA nhiều POS/cách đọc; không kết luận cả25 sai.
Xem `p0.complete_560_checks.json` và `source_field_checks.json`.

Queue300 Legacy có field thật và gợi ý source-sense:290 có donor cùng term đã
xác minh identity trong catalog,10 chưa có; chỉ16 đủ bằng chứng alignment cụ thể
ở lần này. Trùng term không cấp quyền copy284 trường hợp còn lại.

### Canonical mapping và duplicate resolution

`original_duplicate_resolution.json` bao phủ đúng **2.923 nhóm trùng6 field và
4.938 nhóm trùng mặt chữ** của audit before. `canonical_mapping.json` giữ đủ
15.960 UUID, lesson/original/source-sense identity và topic/deck membership.
Canonical ID là UUID hiện hữu được chọn ổn định; không thay ID/progress.

- **10.892 canonical groups**, gồm **4.717 nhóm nhiều record**, ánh xạ **5.068
  lần xuất hiện thêm** theo bằng chứng nghĩa/POS local.
- 2.904/2.923 nhóm6-field có một canonical; **19 vẫn tách** vì source-sense
  mapping khác nhau dù sáu field giống. Sáu field không bao quát provenance.
- 3.670/4.938 nhóm mặt chữ có một canonical;1.268 còn nhiều canonical/unknown.
- Phân loại chồng lấn:948 nhóm khác POS;823 source-distinct senses;135 nhóm
  definition khác cùng POS cần phân biệt nghĩa/xung đột;614 khác CEFR gốc;
  258 còn unknown POS. Không tự chọn definition/CEFR thắng cuộc.
- Giữ UK/US IPA và6 spelling-variant links có tip nguồn: colour/color,
  centre/center, theatre/theater, travelling/traveling, organise/organize,
  cheque/check. Spelling links không tự merge nghĩa.

Tất cả mapping có `curator_confirmed_for_recommendation=false`. Chưa bật
duplicate suppression trong Recommendation hoặc ghi canonical lên Cloud.
Khác topic/level không làm mất membership; không xóa record trùng.

### Cờ nghi vấn và eligibility MVP

Volunteer được sửa bằng đối chiếu sentence/POS cụ thể. Giữ source quality_flags
để bảo toàn lịch sử; resolution mới ở source_field_checks/provenance. Các cờ
about adverb, nonprimary sense, broad POS, literal-headword và CEFR estimate còn
lại chuyển review. Không đổi nhãn CEFR-J/Atlas để ép hết cảnh báo. Câu có trong
nguồn không tự chứng minh dùng đúng nghĩa/POS.

`content_eligibility.proposed.json` đối chiếu hợp đồng
`offline_recommendation/engine.py::Candidate/eligibility`. Đây là **policy đề
xuất**, chưa sửa app/engine hoặc tuyên bố peer đã nhận/chấp thuận.

| Lớp | Điều kiện / xử lý |
|---|---|
| Word bắt buộc cho đề cử kỹ thuật | UUID/binding thật, term, VI, EN definition, POS xác định, IPA, example; projection/payload nhất quán |
| Tùy chọn | Audio, VI example, collocations, synonyms/antonyms, word family, IPA biến thể thứ hai |
| Hard filter kỹ thuật | Thiếu field; unknown POS; projection conflict; source POS/sense/CEFR nghiêm trọng chưa giải quyết; example cần triage; IPA nhiều POS chưa rõ |
| Missing handling | Giữ null/rỗng, chuyển review; không sinh dữ liệu/lấy EN giả làm VI; unknown time/level/prerequisite không coi là match |
| Approval | Patch nội dung, linguistic review và rights/access/release là quyết định riêng; không tự mở pending/expert_approved |
| Recommendation runtime | Vẫn cần approved review/app_ready/expert_approved/rights_verified/access_allowed/usable, independent unit, duration/prerequisites/level hợp lệ |

**1.088 word UUID candidates /535 canonical sense groups**, trong đó551 UUID
thuộc P0, được đưa vào danh sách rà soát. Đây là lượng word có thể cân nhắc dùng
sau khi duyệt ngôn ngữ, quyền/phạm vi phát hành và các gate liên quan; không phải
1.088 lesson đã sẵn sàng. `mvp.owner_review.csv` có nội dung thật;
`mvp.lesson_review_packages.json` nhóm theo lesson hiện hữu, tách selected/
withheld và giữ duration/prerequisites chưa biết. Không tự tạo approved units.

**Production-eligible được xác nhận hiện tại:0 word và0 Recommendation units.**
Ngoài expert approval còn cần đơn vị học độc lập, thời lượng/prerequisite được
chấp thuận và điều kiện online identity/progress. Owner có thể duyệt subset P0
trước; không cần chờ toàn15.960 hoàn thiện.

### Cloud comparison và patch cụ thể

Đã đọc project hiện hữu bằng Supabase CLI đã cấp quyền, transaction **READ ONLY**,
chỉ courses/lessons/vocabulary. Receipt:
`scratch/vocabulary-quality/cloud-catalog-20261215.json`.
Cloud mới: **10 courses /267 lessons /15.960 vocabulary**. So sánh explicit
bindings: **0 vocabulary UUID thêm/mất,0 record khác audit candidate**; các
lesson kỹ năng mới ngoài vocabulary giữ nguyên. Không đọc learner records.

Patch cần duyệt SHA256:
`893558f603f241edb074f6c1484ea798748567d313073f4ffbe85d523ac064d1`.

| Artifact trong run v4 | Nội dung |
|---|---|
| before.catalog-only.json / cleaned.candidate.json | Before và candidate thực sau19 record cải thiện |
| proposed_changes.json / rollback.changes.json |142 field patches với absent≠null, before/after/evidence |
| update_manifest.json | Whole-row before/after, changed columns:19 vocabulary +11 lessons |
| forward.sql / rollback.sql | SQL chuẩn bị, chưa chạy Cloud; cần approval đúng patch hash |
| cloud_comparison.json | Hash/identity comparison Cloud mới với audit |
| canonical_mapping.json / original_duplicate_resolution.json | Canonical sidecar và coverage cả hai loại nhóm audit |
| legacy_300_review.json / review_queue.json |300 Legacy kèm donor suggestions; triage đủ15.960 |
| mvp.owner_review.csv / mvp.lesson_review_packages.json | Nội dung thật để owner chọn phạm vi phát hành |
| summary.json / sql_test_results.json | Hash artifacts, số thực, dry-run và SQL local |

Forward/rollback dùng transaction, khóa hai bảng catalog, guard whole-row
before-images toàn batch **trước UPDATE**, exact after-image và row-count checks.
Lesson JSON sửa theo explicit binding, giữ source/sense/membership và provenance
từng field. Rollback chỉ khi current==expected-after; khôi phục byte string JSON
gốc, không đè concurrent edits. Approval GUC không đặt sẵn trong SQL. Patch không
DDL/DELETE/TRUNCATE, sửa RLS hoặc learner tables.

Trước apply tương lai cần owner duyệt **đúng142 patches/hash**, refresh/preflight
và kiểm mọi before-image lại; có drift thì dừng/tạo patch mới. Snapshot vừa đọc
không thay cho kiểm tra tại thời điểm apply. Phiên này không xin/tự suy approval.

### Kiểm chứng và giới hạn

```powershell
python -B -X utf8 -m unittest discover -s tool -p test_vocabulary*.py
python -B -X utf8 tool/vocabulary_cleaning.py --cloud-snapshot scratch/vocabulary-quality/cloud-catalog-20261215.json --output scratch/vocabulary-quality/phase-b-20261215-v4
node tool/test_vocabulary_cleaning_sql.mjs scratch/vocabulary-quality/phase-b-20261215-v4
```

**22 Python tests PASS** (9 audit hiện có +13 Phase B). Full-data forward replay,
exact inverse rollback, idempotency, snapshot extraction roundtrip đồng bộ
projection/payload **PASS**; guard bảo toàn identity/topic/source/review metadata.
Hồi quy Recommendation hiện hữu **40 tests PASS**:
`python -B -X utf8 -m unittest offline_recommendation.test_engine offline_recommendation.test_readiness`.
AST2, Node syntax, hash toàn input/artifacts/code và scoped diff check PASS.

**8 nhóm SQL regression PASS** trên disposable PGlite PostgreSQL, nạp toàn bộ
before-images thật của rows bị tác động trong catalog-column fixtures: thiếu
approval bị chặn; actual forward khớp mọi after-image; apply lần hai bị chặn;
rollback exact; concurrent lesson edit bị chặn; concurrent vocabulary edit bị
chặn; rollback từ chối concurrent edit; trigger thay ngoài dự kiến gây rollback
toàn transaction. Progress sentinel giữ nguyên. Đây không phải live Cloud
RLS/grant/trigger verification hoặc diễn tập recovery production.

Run v1/v3 và run v2 chưa hoàn tất được giữ làm lịch sử; **v4 là kết quả cuối**.
V2 gặp lỗi CSV thiếu cột term, đã sửa và chạy lại pipeline trên directory mới.
Không sửa Dart nên không chạy Flutter analyze/build/device cho thay đổi này.
Shared CURRENT_STATE/TASKS/CHANGELOG vẫn do Builder giữ quyền ghi; handoff riêng
được ghi trong RECOMMENDATION_STATUS. Chưa có independent expert/peer acceptance.

---

## Audit Phase A — lịch sử trước Phase B

Ngày 2026-12-15. **Audit tự động đầy đủ: LOCAL_VERIFIED. QA ngôn ngữ/làm sạch
ngữ nghĩa: PARTIAL, cần người rà soát. Chưa cập nhật Supabase.**

## Kiểm tra tiến độ trước khi tiếp tục

Ở đầu phiên chưa tìm thấy cleaned dataset hoặc file báo cáo này trong các path
docs/tool/vocab scratch đã kiểm tra. Phần Recommendation trước đó chỉ kiểm tra
metadata, không phải hoàn tất Vocabulary Cleaning. Không dùng số liệu metadata
để tuyên bố đã QA ngôn ngữ đủ15.960 bản ghi.

Phiên này đã triển khai `tool/vocabulary_quality.py`, chạy audit đủ15.960 record,
tạo cleaned candidate local, before/after, review queues, duplicate groups,
dry-run manifest và inverse changes cho rollback. Script không có network, SQL,
apply mode hoặc auto-approval. Không sửa datasets gốc hay app/service của peer.

## Nguồn và giới hạn thời điểm

Đọc snapshot catalog đã lưu sau import:
`scratch/expanded-vocab/cli-import/after-1797321607.json`.
SHA256 `dca7e5810975fb03734476b14164fa7a7d2b20f78c5a3c69b2f2f0185c488956`.
Nguồn có15.960 vocabulary,95 lessons; chưa truy vấn Cloud mới trong phiên QA.
Không tuyên bố số liệu phản ánh mọi chỉnh sửa Cloud sau thời điểm snapshot.
Checkpoint import Cloud trước đó ở [EXPANDED_VOCABULARY_IMPORT.md](EXPANDED_VOCABULARY_IMPORT.md).

Join vocabulary UUID với lesson JSON bằng `vocabulary_bindings`, giữ original_id;
không fuzzy-match theo mặt chữ. Có15.959 record map payload và1 seed có record
relational nhưng không có payload định nghĩa. Audit toàn bộ15.960, không bỏ seed.
Chỉ xuất catalog, không sao chép learner aggregates từ snapshot vào cleaned dataset.

## Kết quả before/after

Missing nghĩa là null/không phải chuỗi/chuỗi trắng ở trường được kiểm tra.
Nghĩa tiếng Việt=`vocabulary.meaning`, IPA=`pronunciation`, ví dụ EN=`example`;
định nghĩa EN lấy `payload.description` vì bảng vocabulary không có cột definition.
Record seed không có payload được tính thiếu definition và ghi rõ unavailable.
Các nhóm missing chồng lấn, không cộng thành số bản ghi lỗi duy nhất.

| Chỉ tiêu | Before | After candidate |
|---|---:|---:|
| Tổng records | 15.960 | 15.960 |
| Thiếu term | 0 | 0 |
| Thiếu nghĩa tiếng Việt | 14.385 | 14.385 |
| Thiếu IPA chính | 2.565 | 2.565 |
| Không có cả IPA chính/UK/US/transcription | 2.565 | 2.565 |
| Thiếu định nghĩa tiếng Anh | 2.566 | 2.566 |
| Thiếu ví dụ tiếng Anh | 2.565 | 2.565 |
| Record có sửa đổi tự động an toàn | — | 0 |
| Record xóa/gộp/tự phê duyệt | — | 0 |

| Nguồn | Records | Thiếu nghĩa VI | Thiếu IPA | Thiếu definition EN | Thiếu example EN |
|---|---:|---:|---:|---:|---:|
| Seed | 1 | 0 | 0 | 1 | 0 |
| CEFR gốc | 180 | 0 | 0 | 0 | 0 |
| IELTS legacy | 300 | 0 | 300 | 300 | 300 |
| IELTS open | 380 | 0 | 0 | 0 | 0 |
| Expanded topic | 7.298 | 6.918 | 0 | 0 | 0 |
| Expanded CEFR | 7.801 | 7.467 | 2.265 | 2.265 | 2.265 |

Candidate giữ nguyên nội dung vì quy tắc sửa tự động hiện chỉ trim whitespace
đầu/cuối các field văn bản, và dữ liệu thực đã không cần sửa theo quy tắc này.
Không tự dịch14.385 nghĩa còn thiếu, lấy definition làm meaning VI, sinh IPA/ví dụ,
hoặc xóa record để số missing giảm. Đây là candidate bảo toàn dữ liệu đã qua
kiểm tra kỹ thuật, **chưa phải corpus sạch đã được chuyên gia duyệt**.

## Trùng lặp

Chuẩn hóa cho detection bằng Unicode NFC, trim/collapse whitespace, casefold;
không thay term gốc. Kết quả:

| Mức so sánh | Nhóm trùng | Records trong nhóm | Lần xuất hiện thêm so với1/nhóm |
|---|---:|---:|---:|
| Mặt chữ term chuẩn hóa | 4.938 | 11.470 | 6.532 |
| Cùng6 trường nội dung chuẩn hóa | 2.923 | 6.079 | 3.156 |

Sáu trường là term, meaning VI, IPA chính, definition EN, example EN, POS.
Đây không phải so sánh toàn bộ payload, audio, collocations, nguồn hoặc sense.
Trùng mặt chữ có thể là khác nghĩa/từ loại, lặp giữa topic/CEFR, hoặc ôn tập có
chủ đích. Chưa coi6.532 hoặc3.156 là số record được phép xóa. UUID trùng trong
snapshot bị script chặn; lần chạy đầy đủ không gặp lỗi đó. Giữ toàn bộ identity,
lesson membership và progress mapping; curate duplicate_group ở lớp recommendation
có thể là lựa chọn sau review, không merge record Cloud mặc định.

## Bao nhiêu record sai hoặc cần kiểm duyệt?

- **15.479 pending**:15.099 expanded +380 IELTS open.
- **481 chưa ghi nhận review_status**:480 từ CEFR/IELTS legacy và1 seed.
- Vì vậy **15.960 cần xác minh phê duyệt chuyên môn** theo policy Recommendation
  chặt hiện tại. Không có nghĩa15.960 từ sai, và không phủ nhận quyền demo/import
  mà owner đã cấp.
- **14.736 manual change candidates** có thiếu field, lệch projection, nghi vấn
  ví dụ hoặc source flag liên quan lỗi; danh sách cần rà soát, không phải14.736
  kết luận bắt buộc thay nội dung.
- **Số sai ngữ nghĩa được chuyên gia xác nhận: chưa xác định (`null`)**.

Một số cờ đáng ưu tiên (đếm unique record có cờ, có thể chồng lấn):

| Cờ / nghi vấn | Records |
|---|---:|
| Ví dụ không chứa literal term theo heuristic mới | 1.352 |
| Source báo example_contains_headword=false khi có ví dụ | 1.333 |
| source flag example_headword_not_exact | 1.427 |
| source flag possible_example_pos_mismatch | 276 |
| Ước tính CEFR Word Atlas khác nhãn CEFR-J | 2.752 |
| Source flag nhiều POS/senses cần review ví dụ | 2.029 |
| Source flag known_about_adverb_examples_use_preposition | 1 |

Không tự sửa các cờ trên: inflection/multiword variant có thể làm literal check
false positive; khác nhãn CEFR không tự chứng minh nguồn nào sai. Cờ known_about
là chẩn đoán đã ghi trong source, chưa phải kết quả chuyên gia rà soát mới phiên này.
`summary.issue_counts` đếm unique records/cờ; `source_flag_counts` đếm occurrences,
có thể lớn hơn số records (một record có nhiều flag cùng code ở nhiều field).

## Artifact local và dry-run

Run chính thức của phiên: `scratch/vocabulary-quality/run-20261215-v2/`.
Run v1 được giữ để bảo toàn evidence; v2 có thêm manual candidates và pin hash code.
Các file dữ liệu lớn nằm trong scratch bị Git ignore, không đưa vào assets/Git.

| File | Nội dung |
|---|---|
| summary.json | Before/after, hash nguồn/code/artifacts, dry-run, giới hạn |
| before.catalog-only.json |15.960 before-images, UUID/lesson/original IDs/projection/payload |
| cleaned.candidate.json |15.960 records sau pipeline local, chưa duyệt ngữ nghĩa |
| proposed_changes.json | Patch tự động theo field; hiện `[]` |
| rollback.changes.json | Inverse patch; hiện `[]` |
| manual_change_candidates.json |14.736 records có lý do rà soát/sửa thủ công |
| duplicate_groups.json | Nhóm trùng với danh sách UUID, không có deletion |
| review_queue.json / .csv | Toàn15.960 records và các reason codes để reviewer xử lý |

`before_dataset_sha256` và `after_dataset_sha256` cùng:
`0337301df330bb5d939bc587490543d93d5ee82b7c32aa2d20bfe2c3ca5c397b`.

Dry-run forward replay **PASS**, reverse replay khôi phục chính xác **PASS**,
UUID/order/lesson/original IDs giữ nguyên. Với corpus thực0 changes, rollback là
no-op; positive trim/rollback và stale-before-image rejection được kiểm bằng
fixture kỹ thuật riêng. Không tuyên bố đã diễn tập phục hồi Cloud.

Lệnh đã chạy từ root:

```powershell
python -B -X utf8 tool/test_vocabulary_quality.py
python -B -X utf8 tool/vocabulary_quality.py --snapshot scratch/expanded-vocab/cli-import/after-1797321607.json --output scratch/vocabulary-quality/run-20261215-v2
```

**9 tests PASS**. Script từ chối overwrite output run đã tồn tại; lần tái chạy
cần directory mới. Không cần Flutter analyze/build vì không sửa Dart/app/dependencies.

## Phương án thay đổi và rollback trước khi xin duyệt Cloud

Hiện **0 patch nội dung tự động cần áp dụng**, nên không có lý do upload candidate
60MB để ghi lại nội dung không đổi. Giữ Cloud nguyên trạng.

Khi có reviewer: điền quyết định trên các UUID trong manual queue/duplicate groups,
ghi source/evidence/reviewer thực, before→after theo từng field và lý do. Không
dùng LLM tự sinh dữ liệu thiếu trong phạm vi hiện tại. Có thể ưu tiên corpus nhỏ
CEFR gốc180 từ và IELTS open380 từ đầy đủ field để reviewer xem nội dung trước;
đầy đủ cấu trúc không đồng nghĩa đã approved.

Trước mọi Cloud apply tương lai cần owner duyệt **đúng patch cụ thể**, rồi:

1. Lấy snapshot catalog mới và so before-image/hash trên từng UUID/lesson. Chặn
   mọi concurrent edit; không dùng snapshot lịch sử làm precondition Cloud hiện tại.
2. Patch phải cập nhật đồng bộ relational projection và word trong lesson payload
   qua explicit binding, giữ nguyên UUID/original_id/parent và mọi field ngoài scope.
   Không sửa review/app_ready/expert flags trừ khi có approval riêng theo item.
3. Chạy dry-run/replay/idempotency và inverse trên bản local mới. Mutation cần
   transaction nhỏ, identity guards, expected-after hash và receipts từng batch.
4. Rollback chỉ khôi phục before-image nếu current==expected-after, chặn ghi đè
   chỉnh sửa mới của người khác; rollback payload lồng nhau phải guard cả lesson.
   Không DELETE/TRUNCATE/reset, không đổi RLS hay learner history.
5. Sau apply được duyệt, verify exact changes/old data/learner aggregate invariants.
   Chưa thực hiện các bước Cloud này trong phiên, không có SQL apply được sinh.

## Recommendation readiness và blockers

**Hiện0 học liệu đủ bằng chứng cho official AI Recommendation theo policy chặt**:
không có registry xác nhận expert approval, app_ready, access/rights/usable và
metadata sư phạm tương ứng.15.099 expanded luôn pending.480 từ legacy và seed
không tự biến thành approved khi không có review_status. Unit gợi ý là deck/lesson,
không coi một từ đủ field là deck đủ eligibility.

Blockers còn lại: thiếu14.385 nghĩa VI; thiếu IPA/definition/example như bảng;
duplicate/sense/POS/example/CEFR cần người duyệt; chưa có reviewer được chỉ định;
chưa có duration/prerequisite/independent-unit approval cho Recommendation;
snapshot chưa refresh live; identity/RLS/progress/event pipeline chưa nghiệm thu
cho online. Engine offline/synthetic vẫn hoạt động riêng, không bị chặn bởi QA.

Handoff cho content/cleaning owner: review queues + hashes + candidate này là
đầu vào thực; cập nhật metadata verified chỉ kèm evidence. Đây là bàn giao bằng
tài liệu, chưa tuyên bố peer đã nhận. CURRENT_STATE/TASKS/CHANGELOG shared giữ
writer của peer theo coordination; cập nhật REC riêng ở RECOMMENDATION_STATUS.
**Không tự đánh dấu CONTENT-01/REC-01 hoặc Phase10 DONE.**
