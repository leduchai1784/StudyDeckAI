# Cam 15 Test 3 client — exact pending contract

Refs #12 / #149. No live SQL or release operation; the existing server must
first be reviewed, explicitly approved, and grant the learner eligibility.
An absent/denied RPC, wrong release, section/question/config/option drift, or
changed account leaves only the catalog preview. No fallback to cam-15-4 or
the generic assessment service. The existing cam-15-4 client, score receipt
repository and local history contract are unchanged.

The new client calls only the four dedicated `*_reading_cam15_3_exam*` RPCs,
checks the exact candidate release SHA on public DTO, submit and review, and
checks attempt ID and server score bounds. Public DTO shape is answer-free.
The public catalog and code/label banks are pinned independently by
SHA-256 of UTF-8 compact JSON with recursively sorted object keys (array
order retained), derived from the source projection and explicit public
options in the pending #149 fixture. No answer bank is embedded.

- Public catalog projection: `1360ef85647a3d11a9bc792fcb5f225452f4a0744218e8685bda2b5d8f261e05`
- Public option banks: `3acb560e532409eae331048748a775749cf49c26a17897d83a1bd4c49b9e9aea`
- Release SHA: `ea9225f33a979ef3d10cb7c2533ca95ec81b7d08a03e2ec5190543ce35624f4c`

Heading codes i–x and each shared bank A–F/A–I are displayed with their
labels; selections send only exact option codes. Frozen attempt answers
remain fixed on retry, and an invalid receipt cannot create a score display.
Review checks the exact release and submitted answers; Roman/letter labels
are shown alongside values. No IELTS band or progress from viewing. New
cam-15-3 scores are shown only from the accepted dedicated server response,
with separate device-local history under Cá nhân → Đọc · Cambridge 15 Test 3.
The account-scoped key `reading-cam-15-3-pending-receipts:v1` stores the
validated result, frozen answered count and first acknowledged UTC time
(“Nhận kết quả”). No answers, progress, band or cam-15-4 data are written.
Back does not cancel saving an acknowledgement received within 20 seconds
while the same account lease remains valid. A local retry only writes the
same receipt. A timeout before acknowledgement cannot guarantee recovery.

Run `flutter test --no-pub test/features/reading_cam15_three_test.dart`.
The test derives answer-free catalog and option fixture from the existing
repo source (no new content or private key bank added); simulated response
scores and explanations are explicitly fixtures, not Cambridge correctness
verification, real accounts, or Cloud readiness. 320/390dp covers selecting
Roman and shared-bank choices, blank warning, result/review, and no legacy
receipt. Separate tests reject absent RPC, source/section/bank/receipt drift,
wrong account and retry conflicts. Existing v1 target fixtures still run.

Live enable remains blocked on owner permission to grade, independent
language/answer review, exact catalog parity, deployment/ACL review, and
authorized authenticated limited-audience Web/Android smoke. #149 pending
SQL is not applied by this change. AAA owns integration and release.

The 29 December private q6 citation amendment preserves the original source,
all answer IDs, option banks and the live answer-free catalog fingerprint.
Only the private explanation changed. This client accepts the new exact
release SHA only; the superseded candidate (`23aac363225eab66015b11fa0470843c1a9c8eec7b29472a276650090832d90a`)
is explicitly rejected. The read-only 19:16 VN check found no existing
cam-15-3 private release, so there is no prior release/receipt migration.
See [the pending amendment record](READING_CAM15_3_PENDING.md). No live
stage, activation, deployment or source-data write occurred.

The 30 December q34 evidence correction preserves all keys and public fingerprints, but repins the private map and rejects the earlier q6-only release (`49ee770d77c9e1325d4bdf6f4e8de670ebba6be742d4aad47236d8df130b0be8`). The source and all-signed-in approval remain separate; this patch does not enable any learner.
