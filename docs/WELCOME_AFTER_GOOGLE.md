# Welcome after Google sign-in — 2026-12-18

Owner request: Start opens Google sign-in. After successful authenticated
profile/consent checks, return to Welcome with a visible, accessible success
message. The next Start continues to the account's server-derived destination:
incomplete setup resumes survey; completed/skipped/verified learner goes Home.
Account age is not used to infer completion. Errors and required consent remain
blocking, rather than displaying false success.

The continuation gate is process-memory-only, scoped to the authenticated account
and armed by interactive Welcome login. It is cleared on explicit continuation
or sign-out. Restored sessions continue through the existing routing checks.
No extra OAuth request, profile write or survey save occurs on the second Start.
Final-save-only optional survey and no survey logout remain unchanged.

Final verification: five-file Flutter regression 158 PASS (30s), whole analyzer
clean (6.3s), real-migration local PostgreSQL 7 groups PASS, secret scan 0 findings,
format/diff checks PASS. Mock transport/platform test exercises new account,
configured account, cancellation/error/retry, account switching and restored
session routing. Initial test exposed a sheet left open after auth; explicitly
returning the sheet to Welcome corrected it before final regression.
No fresh native build/install or live Google acceptance in this task.
No migration/Cloud/deployment/phase acceptance.
Git checkpoint includes the earlier uncommitted Google-first optional survey and
session-only storage work, which this behavior depends on.
