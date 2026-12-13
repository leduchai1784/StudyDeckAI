# Content governance

Review_status and content readiness are separate. Dataset lifecycle retained: DRAFT/VALIDATED/NEEDS_REVIEW/APPROVED/REJECTED/ARCHIVED; OUTLINE_ONLY/CONTENT_DRAFT/CONTENT_VALIDATED/CONTENT_APPROVED/PUBLISHED. VALIDATED is technical success only. Existing SQL lower-case pending/approved/rejected cannot represent this lifecycle without an explicit projection and source metadata. [handover/CONTENT_LIFECYCLE.md:1](../../scratch/worktrees/dataset/studydeck-data/handover/CONTENT_LIFECYCLE.md#L1), [supabase/migrations/20261212161000_approved_catalog_access.sql:16](../../supabase/migrations/20261212161000_approved_catalog_access.sql#L16).

| Consumer | Required eligibility |
|---|---|
| Learning Hub | published approved active licensed complete body + eligible parent hierarchy; never outline as startable lesson |
| Today Learning / Recommendation | same plus goal/time/prerequisites, trusted completion and due review evidence |
| RAG | approved active rights-allowed shared source and chunks or caller-owned authorized private material; current version/citations; exclude keys/drafts/withdrawn |
| Agent | tools may use only eligible real content and scoped evidence; mutations confirmed, plans do not grant access |
| Assessment | approved immutable public question projection, private scorer/version/access gates, verified assets and trusted outcome ownership |

Publish requires authorized human review evidence bound to record+content version and rights. AI assistance is labelled, never auto-approved. Archived/withdrawn content blocked across search/cache/plan/retrieval while preserving user history. Parent approval must be explicit, not inferred from child approval. Retain baseline DRAFT outlines; later approved revision/overlay keyed by unchanged ID avoids rewriting Phase 2 history.

TID exclusion is enforced by new validator source/domain checks. Existing application still has legacy content from TID paths/comments and UI attribution: [lib/features/skills/listening/data/ipa_mock_data.dart:2](../../lib/features/skills/listening/data/ipa_mock_data.dart#L2), [lib/features/skills/listening/data/cambridge_20_mock_data.dart:1](../../lib/features/skills/listening/data/cambridge_20_mock_data.dart#L1), [lib/features/skills/speaking/screens/speaking_forecast_screen.dart:352](../../lib/features/skills/speaking/screens/speaking_forecast_screen.dart#L352). Grammar and other assets have incomplete provenance; pending Word Atlas examples are loaded by legacy app paths. Existing app is not proven quarantined by new SQL gates because repositories also load bundled JSON/Dart. No content rights inferred from accessibility or source registry alone.

Later controlled replacement: inventory each runtime source and license, freeze ID/sequence aliases; stop promoting unapproved legacy assets; create approved original pilot under existing stable lesson IDs; curator-approved mapping and feature flag; verify favorites/progress/SRS/results/lastStudiedIndex against original deck version; incremental switch with fallback to unavailable state when rights unclear. Do not silently delete/overwrite/relabel legacy data or carry TID content into new dataset/RAG/evaluation. Actual legal rights and review decisions require owner/source evidence; this review makes no legal determination.
