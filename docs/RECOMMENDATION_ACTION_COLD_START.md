# Recommendation: MVP cold-start action ranking v2

Follow-up to source-bound reference action v1. This is an in-app route rank,
not the strict REC-01 curated candidate registry. Missing full-source progress
does not block a currently verified playable route. No content or scoring
permission is granted by the ranker.

Candidates: canonical first eligible CEFR and IELTS vocabulary starters,
plus existing exact current Speaking Forecast and Writing Task 2 reference
actions. The vocabulary resolvers expose an ephemeral SHA over the validated
current summary and canonical payload only after their existing access and
playability checks. No artificial level jump (e.g. A1→A2 from a sampled quiz).
Grammar theory is deliberately outside this slice until a current-source
typed eligibility/specific section contract is available.

Explicit nonempty selected skill tokens remain a hard filter. For an empty
filter ("all skills"), choose from bounded playable actions with known goal
affinity only; do not invent a skill vector. If neither a mapped goal nor
explicit supported choice exists, ordinary rule/manual fallback remains.
Unmappable career/personal goals are not guessed. The actual app goal policy
maps IELTS goal to IELTS-source practice and foundation/everyday communication
to the existing CEFR starter affinity (IELTS vocabulary is an alternative
with lower affinity). Other Speaking/Writing goal relations are unknown.

Weights: .30 explicit skill cosine, .20 known goal affinity, .15 exact
confirmation gap only for explicit preference and known current evidence.
Omit unknown; renormalize available weights. Verified full current reference
completion still excludes the target. Unknown coverage remains null and is
not an unseen-zero or proficiency estimate. For all-skills mapped-goal mode,
rank on goal affinity alone. Two or more valid actions required to call
Hybrid, single action source-bound rule. With no positive confirmation
evidence, display preference/goal-based cold-start label, not an adaptive
learning claim. When actual source-bound positive confirmations inform a
rank, state confirmation progress without implying a score.

Hard resume/SRS due, exact weak-review and exact entry-check-match precedence
unchanged. Fresh canonical source, owner, goal/skills, priority and current
candidate identity rechecked on tap; stale same-ID source cannot open.
No new DB, provider, source fallback or score write. Tests verify two canonical
playable starters with missing progress, goal-only and explicit skill modes,
unmapped goal fallback, source drift/retry and owner change, Home/AI 320/390,
and existing exact reference completion tests.
