# Existing Reading exam: isolated release preflight

The first candidate is Cambridge 15 Test 4 (`cam-15-4`). Nothing here activates
a remote environment. The SQL stays outside automatic migrations, and the
40-question client must keep unverified exams view-only. The public six-question
StudyDeck practice and the separate QA screen are not changed.

1. Run `python tool/prepare_reading_full_exam.py` offline. It reports only the
   source fingerprint, counts and status. It must map 3 passages and all 40
   source keys. Do not add content, grant privileges or correct a key by guessing.
2. Verify exact production prerequisites using the authorized owner session:
   existing private schema, auth/consent RPC, expected input tables and catalog
   content. Run the separate read-only `reading_full_exam_preflight.sql` and compare
   its exact JSON with `--inventory-hashes` from the offline tool (no passage text or keys).
   The schema USAGE fields are informational: existing app-role USAGE on the
   shared private schema alone does not grant table data or function execution.
   Do not revoke USAGE on the shared schema or alter other features' grants.
   Use the [reviewed explicit-prefix policy](READING_PREFIX_POLICY.md) for the
   two source alternatives; do not infer unapproved bare stems.
   No service credentials or keys are needed in
   browser code, Git, CI, or this document.
3. After separate approval, apply only the pending Reading SQL. Its transaction
   explicitly revokes app-role access to the three new private tables and nine
   private functions; it verifies effective table and column grants, EXECUTE,
   RLS and the authenticated-only public RPC ACL before committing. Inherited
   grants that survive a direct revoke cause a rollback of the new release,
   without changing existing shared schema or group privileges. If that occurs,
   investigate the named object/role and review a narrow remediation separately;
   do not broadly revoke or retry with elevated bypasses. Generate
   `--write-private-sql` outside the checkout with restricted file mode after
   explicit confirmation of the reviewed prefix policy. Stage privately; the only
   result to retain in release evidence is the returned release SHA. The
   release remains disabled until the operator explicitly approves that same
   SHA. Before enabling for QA, add only the designated learner through the
   private SHA-bound audience setter. Public access remains separately off.
   Never store the generated file in Git or CI artifacts.
4. Confirm authenticated access, current consent, public DTO without answers
   or explanations, and exact catalog SHA. Use a designated learner to test
   wrong/correct/blank, permitted variants, result, and answer review. Confirm
   denial from another learner, guest, stale authentication and an unsupported
   exam. Public opening is a separate reviewed SHA-bound switch; don't use it
   for first smoke. Deactivate this exact SHA if the release needs rollback.

RPCs are authenticated-only and recheck consent on every call:
`get_reading_full_exam`, `begin_reading_full_exam`,
`submit_reading_full_exam`, and `get_reading_full_exam_review`.
The first RPC returns a compatible answer-free three-part DTO. Accepted
submission is idempotent, and review is post-submission and owner-only.
Question IDs are the original exact `testId_qN` set. Keys and the result ledger
stay private; the legacy Reading results/progress tables are not populated.
The preview still needs independent authenticated smoke before claiming
production release. Other exams and paired-selection grading are out of scope.

## Offline ACL regression evidence

The disposable PostgreSQL fixture covers a shared private schema with USAGE
for both app roles, default grants on newly created objects, and unrelated
existing function access. Only the four public learner RPCs remain executable
by authenticated; all private Reading objects deny effective app-role access
and retain RLS. Shared USAGE and the unrelated function grant are unchanged.
Separate inherited group table/function grant fixtures must cause the pending
migration to abort and roll back both its new tables and public RPCs. This
checks the actual migration, not a live project or an activation approval.
