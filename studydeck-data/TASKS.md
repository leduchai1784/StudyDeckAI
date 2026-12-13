# Task log · cập nhật 13/12/2026

| ID | Phase | Công việc | Trạng thái | Phụ thuộc | Deliverable / kiểm tra | Commit / blocker |
|---|---|---|---|---|---|---|
| T0.1 | 0 | Xác minh branch và khôi phục Phase 1/2 | DONE | ZIP 1–2 | baseline counts + checksum | `c378b5a` |
| T0.2 | 0 | Công bố nhóm tệp baseline đủ quyền | DONE | T0.1 | 3 commit, đối chiếu ref và tree | `c378b5a` |
| P3.1 | 3 | Đối chiếu migration và model | DONE | snapshot `42a49ee` | DATABASE_MAPPING.md/csv | Không đọc DB đang chạy |
| P3.2 | 3 | JSON Schema và contract | DONE | P3.1 | schemas/, dictionary, contract + refs | Tra log nhánh |
| P3.3 | 3 | Fixtures và validator | DONE | P3.2 | validators/, tests/, reports | Kiểm thử offline; tra log nhánh |
| P3.5 | 3.5 | Review hợp đồng và staging | NEEDS_REVIEW | Hải/Codex xem handover | Checklist tích hợp | Không tự động thực hiện |
| P4 | 4 | Pilot | TODO | P3.5 và phê duyệt | chưa tạo | Không bắt đầu |

## Phase 4 done / follow-ups not authorized
- [x] Validate pinned orphan baseline, preserve IDs/graph, fix required RAG semantics and test.
- [x] Keep both Agent tools segregated as proposal, validate 8 cases and document 2 deferred scenarios.
- [x] Complete controlled offline authoring and handback with manifests.
- [ ] Codex and curriculum reviewer accept technical/content revisions; review rights and produce actual audio.
- [ ] Separate owner decision on Phase 4.5. Do not start staging, importer, deployment or Phase 5.
