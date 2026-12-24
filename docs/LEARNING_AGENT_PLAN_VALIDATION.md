# Learning Agent: validated daily-plan draft prerequisite

## App now, versus Agent

The existing route is Profile → Lộ trình & học liệu → Xem gợi ý hôm nay.
`MaterialRoadmapScreen` reads the current scoped learner preferences and material
progress, offers a five-minute due-review timebox, then prefers a real unfinished
Grammar checkpoint or uses published Grammar duration estimates. The screen
shows an unsaved suggestion and the learner taps an individual activity.
If suggested minutes remain after due review and Grammar sessions/lessons, a
separate optional practice timebox can use a currently playable unfinished
CEFR/IELTS vocabulary checkpoint matching the selected skills. It is a
suggested allocation, not an estimate of completion or countdown. The scoped
adapter requires a saved bound topic, a stable saved word, exact current
membership and incomplete card history; it reuses the existing publication
gate and revalidates the same checkpoint/content on tap. No learner progress
is written by proposing it. Actual study time remains tracked separately.
Unknown, pending, revoked, changed or ambiguous checkpoints are not promoted
into suggestions. If these earlier allocations leave minutes and Reading is
explicitly selected, the optional review can reuse the existing Cam15 Test 4
exact resolver: latest retained original result in 14 days with at least two
answered-but-not-correct responses, never blank-only or legacy unknown counts.
This reuses one three-second deadline across receipt, current public catalog
and ready RPC. It revalidates the same retained result, public view and current
learner on tap and opens only the existing detail/preview; the learner chooses
whether to start the forty-question exam afterward. The proposed minutes are
neither a completion estimate nor a submission deadline. Preview choices are
not graded or saved. Other skills without verified evidence remain unfilled.
A local unfinished draft is only a resume hint. If the Grammar completion
ledger is missing, ambiguous or reports a read error, neither the checkpoint
nor new lessons are proposed; the real due-card timebox remains available.
Retry loads fresh scoped completion evidence before considering either.
A saved empty priority list means no skill restriction; only an unset field
may fall back to the historical goal when no effective skill priority exists. The
goal remains unchanged when the learner clears or edits priorities.

`StudyPlanService` remains a deterministic, read-only rule planner. It is neither
an LLM planner nor a saved schedule. The existing UI now shares a deterministic
draft validator with the proposed future model path.

## Implemented boundary

- The trusted caller supplies its current eligible catalog, preferred skills,
  completed IDs, due-card count and one of the supported 5/10/15/30 minute
  budgets. The proposed plan supplies an ordered list of lesson IDs only.
- The validator materializes every ID from the trusted catalog; LLM-provided
  titles, durations, scores or user identities are never accepted. Unknown,
  completed, wrong-skill, invalid-duration and conflicting catalog identities
  are unavailable. Exact duplicate catalog rows may be deduplicated;
  conflicting rows are excluded rather than choosing a convenient estimate.
- Duplicate proposed IDs, more than 30 new lessons, reversed published order
  and totals exceeding the remaining budget are rejected with a typed reason.
  No partial repair is hidden from the caller. The returned draft is immutable.
  The existing rule planner goes through the same code; it can leave unused
  time rather than invent a shorter lesson. Review remains a timebox, not a
  fabricated estimate of time to finish all cards.
- Validation is pure and performs no writes, provider calls, mastery estimates
  or calendar operations. The app still labels suggestions as unsaved.

## Before a real Learning Agent

Do not wire an LLM to client preferences, raw keys or Supabase mutation RPCs.
The runtime needs the verified session-scoped tools and current consent
described in [Agent tool compatibility](dataset-integration/AGENT_TOOL_COMPATIBILITY.md),
including trusted assessment/mastery evidence and bounded eligible lesson
search. Missing evidence must be unknown, not zero or an invented score.

A backend planner can later pass only candidate IDs to an equivalent
server-side validation boundary. Its result is a proposal, not authorization:
revalidate against fresh owner/catalog evidence and a current version when the
learner acts. A durable create/update needs an explicit confirmation binding
the owner, exact proposal hash, scope and expiry, plus owner-bound idempotency
and expected-version concurrency control. No such execution or confirmation
runtime is supplied by this patch.

## Evaluation

The focused service fixtures exercise valid drafts, forged or ambiguous IDs,
wrong skill, completed work, duplicate and reversed order, bounded payload,
fresh due-review budget and empty plans. The widget fixture uses the actual
Roadmap suggestion entry and checks that contradictory durations cannot make a
new lesson appear. These tests establish constraint handling only. They are
not a Gemini/DeepSeek comparison, user learning outcomes or a working Agent.

When an Agent exists, compare it against the same deterministic rule planner
on identical frozen learner snapshots and eligible catalog versions; report
constraint violations, valid candidate rate, correct abstention and explicit
confirmation/write outcomes separately from latency and human learning results.
