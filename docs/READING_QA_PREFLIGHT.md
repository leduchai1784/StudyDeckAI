# Reading QA preview

This draft does not import question data, configure Supabase or ship a public route.
The default application still opens the ordinary Reading catalog at `/reading`.
The four ordered SQL drafts are parked under `tool/reading_scoring_drafts/` with
`.sql.pending` suffixes, **outside** Supabase migration discovery. Only the
in-memory PGlite fixture runner reads them. Merging this draft cannot discover
these files as Supabase migrations and is not approval to move them.

- Review and apply the full SQL dependency stack in order only with explicit backend approval.
  Do not activate an old or unverified test. A new authorized test needs its durable
  QA marker before approval, confirmed private keys and explicit consented test-account membership.
- Build the actual app with `--dart-define=STUDYDECK_READING_QA=true` only on the
  isolated QA host. The normal Vercel build is unchanged and never passes this define.
  The QA path is `/#/reading/qa` after normal login and setup; it is not linked in navigation.
  URL parameters cannot select an exam, identity, or opt in.
- On the real QA host verify exact build revision and allowed OAuth callback, then
  verify the same link shows no tests for an authenticated nonmember.
  With an approved test member, select an item, answer one question and leave one blank;
  submit and verify server-only score and focused review. No generated band score.
- Remove the membership or disable scoring to stop subsequent list, fetch, submit,
  replay and result/review access. Keep the QA marker; never undo it to hide the test.
  Rebuild without the define to remove the QA route, not to revoke server permission.

SQL and Flutter CI use synthetic fixtures. They are not evidence of a live login or deployment.
