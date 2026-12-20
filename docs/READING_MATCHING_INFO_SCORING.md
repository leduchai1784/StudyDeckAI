# Reading: single-section Matching Information (staged draft)

This extension requires the parked YNNG SQL draft, originally reviewed in #41. Both files are kept out of the deployable migration directory; see [Reading QA preflight](READING_QA_PREFLIGHT.md). The private, per-exam
`matching_info_enabled` flag is off for every existing or new row by default,
independent of `enabled` and `ynng_enabled`. No exam, answer key, cloud setting,
or learner record is changed by this branch.

An approved exam must supply nonempty, reviewed plain-text question prompts,
public passage content whose section labels agree with the choices, and
`block_config.options` as the distinct, ordered uppercase labels A through its
last label (2–26 choices). The existing quiz receives these labels in its
public DTO and submits one choice per item. The private reviewed key must be
a single offered label; exact scoring uses the existing case/space
normalization, attempt ownership, and review checks. Reusing the same section
for multiple items is allowed. Multi-label answers, arbitrary option aliases,
and inferring choices from editor metadata are not supported. Editors must
confirm the section text and labels match the key before approving the exam,
and advance its scoring content version before changing approved content.
No IELTS Band is calculated.

## Existing legacy data is not ready for activation

At branch base `2d63581` the existing source contains 82 Matching Information
question rows. None supply canonical `_blockConfig.options` as used by the
server quiz, 54 supply a nonempty `question_text`, and 54 carry top-level
`sectionOptions` (these get projected under nested metadata). Thirteen
answer fields are blank; 17 others do not represent a single A–Z letter after
trim/uppercase. These are metadata counts, not verification of any answer or
of permission to publish an exam. No source content or answers are copied here.
No migration parses legacy HTML or decides which of those rows to activate.
The Cloud Reading preview remains unchanged and may still show these rows
without interactive choices; this capability concerns the server-assessment
quiz, not that separate preview route.

A release needs independently authorized/reviewed content, check of the real
quiz entrypoint and result in Flutter with a real authenticated test learner,
then explicit per-exam activation. Use the PostgreSQL WASM CI test to verify
synthetic behavior, not as evidence of Supabase or Web integration.
