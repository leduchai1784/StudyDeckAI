# Recommendation: Hybrid existing review actions v1

Status: draft implementation, not deployment or new content approval.
Strict `rec-offline-v1.0.0` Python/TypeScript and recommendation evidence
registry are unchanged. Historical 94-unit snapshot admitted 0 units; the
current parent/lesson reference metadata and word approvals likewise do not
establish all strict curator/access/duration/CEFR/prerequisite requirements.
Do not feed raw word flags, today's minutes, or unreviewed material into that
contract.

## Scope

Home and AI suggestion use their same existing saved goal/skill settings,
hard resume and SRS due precedence, current owner and bounded read-only review
resolver. No new survey, prompts, scores, completion records, history writes,
provider or network beyond the existing catalog/assessment read endpoints.
Eligible review actions are the existing typed current Reading and Dictation
launches and current canonical CEFR/IELTS vocabulary routes. Grammar exact
review remains a rule until a stable destination section identity is available;
never repurpose a numeric index as a stable authorization. Current vocabulary
practice receipts do not bind an attempt to the exact word membership: their
review eligibility uses the existing route/receipt policy, but their historical
miss ratio is **not** used in Hybrid scoring. A present-day topic fingerprint
only verifies current display/tap identity; it does not certify the old score.

A result is labelled "Hybrid theo dữ liệu học hiện có" only if two or more
eligible actions were actually validated and ranked with at least one exact
miss signal and an explicit preference signal. Otherwise retain deterministic
recency-based review or existing rule fallback. Unknown, expired, malformed,
foreign, source drift, withdrawn access and unsupported routes do not become
new eligible actions. One shared deadline bounds all source checks. The
transient owner-bound tap callback rereads latest receipt, current source and
rank winner; if anything changed, the learner needs to look again. It does
not start or submit an attempt. AI's existing tap lookup reruns the same rule.

## Deterministic weights

Reuse the corresponding REC-01 weights, with the action contract explicitly
omitting history/urgency from the score because current resume and due are
higher priority. Renormalize by available feature weights, never fill unknown
with zero or invent completion time.

- 0.30 cosine: a route's actual skill versus saved multi-selected skill tokens.
- 0.25 missed fraction: exact retained Reading `(answered - correct)/answered`,
  Dictation `(checked - exact)/checked`; no unanswered question counts as a
  miss and no conversion into mastery or IELTS band. Unbound vocab score omitted.
- 0.20 current goal policy affinity: explicitly saved goal and existing
  app starting-point policy / actual IELTS source type. Unlabelled source
  relationship unavailable; not a pedagogical level assertion.
- 0.15 learning history and 0.10 SRS urgency are omitted in this slice.
  Actual continuation/deck membership and due schedule have priority before
  Hybrid; completion and changed latest practice suppress old missed reviews.

For feature values v and weights w, score = sum(w*v)/sum(available w).
Deterministic ties: recent verified receipt, existing type priority, stable
candidate ID. Do not represent this score as an estimated learner level or
compare practice percentages as proficiency.

## Evidence and test plan

The current app catalog includes combined CEFR A1 (not the separate original
30-word release), exact Reading cam-15-4, and current Dictation snapshots.
Technical fixture tests use these existing route identities and exact receipt
and source validators, not a fabricated production registry. Examples use
controlled test receipts, not real learners or outcomes: with Reading 0/20
answered (20 blank not counted) its miss fraction is 1.0; a later 18/20
answered moves its miss fraction to 0.1. A current vocabulary action has
unknown miss weight without attempt-bound membership. Verify preference-based
ranking changes accordingly, rule fallback after denial, stale source identity,
different account and old callbacks fail closed, and no new score/storage
write. The 29 Dec QA walkthrough's Reading 1/40 with only one answered is not
a missed-review candidate; don't count its 39 blanks or identify learner ability.

Required: Home owner/route fixtures, Grammar/source existing scope, Reading
exact release/receipt tests, new ranker and Home tap rejection tests, full
Flutter analyze/test/Web build. No claim of quality uplift, provider evaluation,
real-user outcome or scope-complete REC-01. Future expansion to exact stable
Grammar, ranked first lessons/actual completion progression, live consented QA,
and independent relevance labels is separate.
