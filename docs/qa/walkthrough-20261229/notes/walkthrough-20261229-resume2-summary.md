> Historical source note. Read the [consolidated report](../../../UX_WALKTHROUGH_REPORT_20261229.md) for final conclusions. This copy is redacted; original screenshots/checkpoints may remain local.

# Tiếp tục walkthrough Android — kết quả mới

Phạm vi owner: tiếp tục review trải nghiệm, không sửa app. Main e9d55a2, emulator-5554. Native Windows Computer Use vẫn lỗi pipe; dùng ADB/script walkthrough hiện có. Mỗi artifact `walkthrough-20261229-resume2-*` có PNG/XML. Không chạy build/test suite trong lượt này.

| Nhánh | Kết quả native | Giới hạn |
|---|---|---|
| IELTS | Tải19chủđề; Education20từ; picker7mode; Quiz20câu, mẫu câu1 chọn đúng/nộp cófeedback/Back về thẻ và catalog | PARTIAL: chưa full20 hoặc mọi mode trên IELTS |
| Listening search | zzzzux raempty; Xóa từ khóa trảcatalog | Back từ bài về catalog tự mở lại keyboard, lặp hiện tượng focus |
| Listening Part3 | Cam15Test1 BirthOrder, câu21dropdownA–H, chọnA tăng1/10và1/40; settings0.75/1/1.25/1.5x | Nhãn Chỉ xem nhưng cho chọn, vấn đề rõ nghĩa; không kết luận scorer |
| Listening exit | 1/40 → Đóng khôngconfirm → mởlại/Part3 còn0/40vàcâu21trống | FAIL native bảo vệ đáp án chưa lưu; bằng chứng mới cho phát hiện trước |
| Reading preview | Test1 đủ3passage; Part3questions; review0/24đãtrảlời+16câuchỉxem, Không chấm điểm hoặc lưu tiến độ; Về danh sách đúng | Không coi preview là bài chấm |
| Reading readiness | Test3 Retry1lần vẫn Kiểm tra lại chấm điểm | BLOCKED bài này; không suy rộng toànmodule |
| Reading bài thật | Test4 Part2passage/TRUE-FALSE-NOT GIVEN vàPart3câu27/nhómđápán/passage; Back đúngcatalog | Không chọn/nộp Reading mới |
| Dictation filters | 220bài; Thửthách+A2=0, Xóa bộ lọc trả220; IELTS=8; sortBandgiảmdần đúng thứ tự các khoảng trong IELTS | Mẫu, chưa mọi tổhợp/220bài |
| Dictation sort | Tấtcả+Bandgiảmdần đưaA2lênđầutrướcBand7.5–8.5 | P2 ngữ nghĩa: `_compareBands` chỉ parse nhãn Band, nhãnkhác=infinity, đảochiều đưaA2lênđầu; không quyA2thànhIELTSband |
| Dictation settings | Atthestation: UK/USmenu/hintđầuchữ+nghĩa; thoátlượttrống giữkếtquảcũ1/1 | Khôngphát/nộplượtmới; category/sortđãtrảmặcđịnh |
| IPA | All43=12nguyên+31phụ; pairb–pdetail/voicemenu/historycũ5/10/result/back | KhôngattemptIPA mới/phát/mic; trảfilterAll |

## Bộ thẻ thử theo quyền owner vừa cấp

Owner xác nhận: **Cho tạo bộ thẻ thử 2 từ và giữ lại**. Tạo qua UI bộ `UX Review Test 20261229`, thêm `apple / qua tao`, `water / nuoc` (nghĩa không dấu do đường nhập ADB). Bộ mặc định vẫn0từ.

- Khi1từ: Quizdisabled kèm nhãn cần2từcónghĩakhácnhau. Sau2từ: Quizenabled,0/2xácnhận.
- Học → lậtwaterđúngnuoc → Đãnhớcả2 → modal2đãthuộc/0cầnôn/100% → Hoàntất → detail2/2vàlist100%đúng2thẻ.
- Quiz2câu: applechọnquataođúng, watercốýchọnquataosai → result50/100,1/2đúng,1sai. Ôn câu sai hiển thịwater/Bạnchọnquatao/Đápánnuoc.
- Quayvềbộthẻgiữ2/2; chạmwatermởsheetđúngnghĩa.
- Settings→Help→Lịch sử Quiz cóbộthử1/2. Chi tiết50.0/100vàghi rõchỉlưutổngkết,chưalưutừngcâu; khôngphảiIELTS/đánhgiátrìnhđộchínhthức. Khônggọigiớihạncóthôngbáonàylàmấtdữliệubấtngờ.
- Bộthử2từvàquizđượcgiữtheoowner. Khôngsửa/xóabộmặcđịnh. Chưakiểmpersistencekill/restart/thiếtbịkhácriêngchobộmới. Kếtquảthửkhôngđánhgiánănglựcowner.

## Trạng thái bàn giao

App cuối **Home**, keyboardđóng; `resume2-finish-home.png/.xml`. Cácnhánhưu tiênthiếutừcheckpointtrướcđãđượclấymẫu; riêngdeckđãchạycreate/add/learn/quiz/result/wrongreview/history/detail.

Toànreviewvẫn **PARTIAL**. Freshlogin/reauth/survey/accountswitch/notificationpermissions/scheduling,mọilesson/dataset,TalKBack/âmhọc/multidevicevànhánhbịreadiness/AI/micgatechưakiểm. P1entryresultlock/roadmapCEFRNavigatorassert/Readingunsavedlossvẫnchưasửa. Khôngmởphasehoặctựchuyểnsangfix.

Khôngtrackedsource/docsedit, Cloudadmin, build, provider/micmới, logout/sessionclear, Gitindex/commit/push. StatusgiữCSVdeletion+SRTuntrackedcósẵn; scratch/coordinationignored. Native/checkslotreleased. KhôngclaimtestsuitePASS.
