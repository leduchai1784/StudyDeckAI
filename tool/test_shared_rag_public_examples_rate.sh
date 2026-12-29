#!/usr/bin/env bash
# Disposable PostgreSQL only: same public RPC, two independent signed-session fixtures.
set -euo pipefail
export PGHOST=127.0.0.1 PGPORT=5432 PGUSER=postgres PGDATABASE=rag_public_rate
: "${PGPASSWORD:?local CI password required}"
psql -v ON_ERROR_STOP=1 -q -f supabase/tests/shared_rag_provider_concurrency_bootstrap.sql
psql -v ON_ERROR_STOP=1 -q -f docs/sql/SHARED_RAG_PUBLIC_EXAMPLES_PROPOSAL.sql
psql -v ON_ERROR_STOP=1 -q -f docs/sql/SHARED_RAG_PUBLIC_EXAMPLES_RATE_PROPOSAL.sql
psql -v ON_ERROR_STOP=1 -q <<'SQL'
insert into auth.sessions values('a6000000-0000-4000-8000-000000000003','a1000000-0000-4000-8000-000000000001');
insert into studydeck_shared_rag.public_examples_gate(singleton,enabled) values(true,true);
insert into studydeck_shared_rag.public_examples(chunk_id,slot,namespace,course_id,lesson_id,vocabulary_id,original_id,source_entry_id,source_sense_index,source_example_index,
 source_id,source_revision,release_sha256,locator,payload_sha256,excerpt_sha256,review_status,rights_status,rights_scope,active,source_url,license_url,license_id,attribution,rights_reference,review_reference)
values('a5000000-0000-4000-8000-000000000003',1,'studydeck.catalog.v1.ielts_open','a2000000-0000-4000-8000-000000000002',
 'a3000000-0000-4000-8000-000000000002','a4000000-0000-4000-8000-000000000002',11,'fixture',1,2,
 'word_atlas_cc_by_4','c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5','4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb','example',
 repeat('a',64),repeat('b',64),'approved','allowed','shared_learning_public_examples_v2',true,
 'https://github.com/designfuchen/word-atlas','https://creativecommons.org/licenses/by/4.0/','CC-BY-4.0',
 'Word Atlas contributors — CC BY 4.0; English example unchanged.','synthetic-right','synthetic-review');
-- Native harness tests locking only; the real catalog/field/RLS contract is
-- independently exercised by the disposable full schema regression.
create function public.fixture_metered_manifest() returns text language plpgsql security invoker as $$
begin
 if jsonb_array_length(public.shared_rag_public_examples_manifest_v2())=1 then return 'admitted'; end if;
 return 'unexpected_empty';
exception when sqlstate 'PT429' then return 'denied';
end $$;
grant execute on function public.fixture_metered_manifest() to authenticated;
SQL
# Avoid crossing a real minute boundary during the controlled short race.
seconds="$(psql -X -qAt -v ON_ERROR_STOP=1 -c 'select trunc(extract(second from clock_timestamp()))::int;')"
if (( seconds >= 49 )); then sleep "$((61-seconds))"; fi
psql -v ON_ERROR_STOP=1 -q -c "insert into studydeck_shared_rag.public_examples_rate values('a1000000-0000-4000-8000-000000000001',date_trunc('minute',clock_timestamp()),59);"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
race() {
 local sid="$1" delay="$2" out="$3"
 psql -X -qAt -v ON_ERROR_STOP=1 --command "set role authenticated; select set_config('request.jwt.claims','{\"sub\":\"a1000000-0000-4000-8000-000000000001\",\"session_id\":\"$sid\",\"role\":\"authenticated\"}',false); begin; select public.fixture_metered_manifest(); select pg_sleep($delay); commit;" >"$out"
}
race a6000000-0000-4000-8000-000000000001 0.3 "$tmp/one" & p1=$!
race a6000000-0000-4000-8000-000000000003 0 "$tmp/two" & p2=$!
wait "$p1"; wait "$p2"
test "$(grep -hxc admitted "$tmp/one" "$tmp/two" | awk '{s+=$1} END{print s}')" = 1
test "$(grep -hxc denied "$tmp/one" "$tmp/two" | awk '{s+=$1} END{print s}')" = 1
test "$(psql -X -qAt -v ON_ERROR_STOP=1 -c 'select calls from studydeck_shared_rag.public_examples_rate;')" = 60
printf '%s\n' 'PASS native PostgreSQL two sessions race for final source-only account slot; exactly 60 calls'
