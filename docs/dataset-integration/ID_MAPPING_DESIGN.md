# OPEN-02 — stable identity decision

## Approved handover status - 2026-12-13

The owner acknowledged Phase 3.6 local testing and approved handing the remediation to Dots for offline Phase 4, limited to two units and ten existing lesson IDs. Offline Pilot Authoring remains **CONDITIONAL GO**; Staging Integration **NO GO**; Production Publishing **NO GO**. [Authoritative scope and acceptance](HANDOVER_TO_DOTS.md).

Publication branch: `review/phase-3-6`, based on application commit `63fb01d917ebffe8a2bda7c8a0613ad3c6618cb9` already pushed by the owner. Local execution results below were recorded before that packaging commit; this documentation publication does not claim a new runtime test. Earlier pending-owner wording is historical and superseded only for this handover/offline scope. Staging, upstream dataset fixes and all production restrictions remain unchanged. No Phase 4.5 execution is authorized.

---

## Phase 3.6 implementation update

[Pending typed bridge migration](../../supabase/migrations/20261213120639_typed_content_identity.sql) implements namespace/entity/external primary key, exactly one typed target, real course/lesson/vocabulary UUID and EduWord int FKs, per-namespace unique targets and immutable identity trigger. Binding locks the existing mapping and rejects changed identity, duplicate target, FK failure, same-version hash drift and version downgrade. No title/sequence hash or regenerated internal IDs.

[Parameter-only adapter prototype](../../tool/content_identity_adapter.py) preserves UUID/int types without coercing external IDs; no DB connection/credentials. Local PostgreSQL tests exercise reuse/update/conflicts/rollback/history preservation; four Python adapter tests pass. Existing eight SQLite invariants retained. No content import, curriculum ID change, device favorites/SRS/lastStudiedIndex migration or user-row mutation. Text/bigint and future entities remain explicit future typed bridges, not arbitrary polymorphic unchecked keys. Full importer/concurrency/device state acceptance remains BLOCKED.

---

Historical Phase 3.5 findings below are retained; the Phase 3.6 update above supersedes their current remediation status.


Choose **persisted typed mapping**, preserving existing internal IDs. External IDs remain exact dataset strings, scoped by dataset namespace + entity type. Mapping identity excludes content version; versions belong to revisions. This is a reviewed design, not a deployed migration/importer.

| Option | Decision |
|---|---|
| UUIDv5(namespace,entity+external) | Stable for new rows but cannot discover existing random UUIDs/int aliases; namespace/Unicode changes cause silent divergence. Not primary strategy |
| external_id unique column | Useful on new catalog tables, cannot uniformly cover legacy int/text/UUID tables or aliases without repeated migrations |
| Persisted mapping | Selected; stable aliases, conflict inspection, arbitrary existing keys and explicit version lineage |
| Legacy adapter | Required supplement for EduWord int/deck ordering, not a new canonical identity |

Conceptual `content_identity(namespace,entity_type,external_id,internal_key_kind,internal_uuid,internal_text,internal_int,created_release,retired_at)`; exactly one typed target. PK(namespace,entity_type,external_id), unique target per entity/namespace. Use concrete entity bridge tables with real target FKs (course_identity→courses, lesson_identity→lessons, vocabulary_identity→vocabulary/approved legacy alias), not unenforced polymorphic IDs. Multiple historical aliases live in a separate explicitly-reviewed alias relation. Import/review service writes only; client can read only safe published identity projections.

Resolve parents in dependency order, in one transaction; lock identity/release run to prevent racing duplicate insertion. If mapping exists, preserve internal key. For new UUID targets allocate once transactionally. Never infer equality by title/lemma/order. Existing record match requires explicit curator-approved alias; ambiguous matches are CONFLICT. Refuse same version/different hash, schema major mismatch, target mismatch, missing parent, case-normalized external collision or alias reuse. Roll back all content/mapping writes. Unique constraints arbitrate concurrent races; retry boundedly after transaction failure, not partial upsert.

Existing keys: UUID course/lesson/vocabulary; text skill IDs; integer EduWord; bigint identity dictation sentences. [supabase/migrations/20261212044447_studydeck_initial_schema.sql:31](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L31), [supabase/migrations/20261212044447_studydeck_initial_schema.sql:475](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L475), [supabase/migrations/20261212044447_studydeck_initial_schema.sql:257](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L257). User state includes int wordId and lastStudiedIndex: [lib/models/user_deck_progress.dart:50](../../lib/models/user_deck_progress.dart#L50), [lib/services/flashcard_progress_service.dart:116](../../lib/services/flashcard_progress_service.dart#L116).

Preservation contract: importer never writes users, consent, results, favorites, deck membership, SRS, quiz histories, completed lessons, plans or device preferences. Keep old UUID/int aliases resolvable; freeze old deck membership/order version. lastStudiedIndex is interpreted using its original deck version; future explicit migration to card identity needs owner-approved reconciliation, not replacing index by new sequence. Content withdrawal archives identity, never deletes user evidence or reassigns the ID to another sense.

Review SQLite prototype passes eight checks: first import, repeat idempotence, version change/same ID, existing key reuse, conflict rejection, invalid FK rejection, rollback, progress retained. [Code](contract_probes.py), [results](evidence/contract-probes.json). It is an invariant sketch only: PostgreSQL concurrency, real device favorites/SRS/indices and actual importer remain BLOCKED/unimplemented. Future tests additionally cover duplicate target aliases, order/version migration, transactional race, publish rollback and same-version hash drift across all entity kinds.
