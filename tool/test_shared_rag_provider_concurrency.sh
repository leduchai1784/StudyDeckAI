#!/usr/bin/env bash
# No production project/secret/network. CI service is disposable local PG.
set -euo pipefail
export PGHOST=127.0.0.1 PGPORT=5432 PGUSER=postgres PGDATABASE=rag_provider_concurrency
: "${PGPASSWORD:?CI local password required}"
psql -v ON_ERROR_STOP=1 -q -f supabase/tests/shared_rag_provider_concurrency_bootstrap.sql
psql -v ON_ERROR_STOP=1 -q -f docs/sql/SHARED_RAG_PROVIDER_RUNTIME_PROPOSAL.sql
contract="${RAG_PROVIDER_CONTRACT:-v1}"
case "$contract" in
  v1) model='DeepSeek-V4.1-Flash-1017'; scope='shared_catalog_deepseek_extract_v1'; policy='shared-deepseek-v1' ;;
  v2) model='deepseek-flash'; scope='shared_catalog_deepseek_extract_v2'; policy='shared-deepseek-v2'
      psql -v ON_ERROR_STOP=1 -q -f docs/sql/SHARED_RAG_PROVIDER_FLASH_V2_PROPOSAL.sql ;;
  *) echo 'Unknown synthetic provider contract' >&2; exit 2 ;;
esac
psql -v ON_ERROR_STOP=1 -v model="$model" -v scope="$scope" -q <<'SQL'
insert into studydeck_shared_rag.provider_grant
select chunk_id,source_id,source_revision,payload_sha256,excerpt_sha256, :'model',:'scope','fixture-provider','1',true
from studydeck_shared_rag.approved_chunks;
-- Synthetic helper for the two real PostgreSQL connections. Exercises the
-- exact public RPC as authenticated user, never direct mutation for consume.
create function public.fixture_provider_binding() returns jsonb language plpgsql as $$
declare t jsonb;p jsonb;b jsonb;
begin
 t:=public.shared_rag_provider_control_v1('prepare','{}');
 p:=public.shared_rag_provider_control_v1('proof','{"references":[{"chunkId":"a5000000-0000-4000-8000-000000000002","sourceId":"word_atlas_cc_by_4","sourceRevision":"c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5","payloadSha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","excerptSha256":"0f7ce1f1633fcc16410814a78ea13e9e00455e0f3fe89b7404a59818ece2c1ad"}]}');
 if t is null or p is null then raise exception 'missing fixture proof/ticket'; end if;
 if public.shared_rag_provider_control_v1('claim',jsonb_build_object('invocationId',t->>'invocationId')) is null then raise exception 'claim'; end if;
 b:=t||jsonb_build_object('authorization',p,'bindingSha256',repeat('a',64));
 if public.shared_rag_provider_control_v1('reserve',jsonb_build_object('binding',b)) is null then raise exception 'reserve'; end if;
 return b;
end $$;
SQL
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
claims='{"sub":"a1000000-0000-4000-8000-000000000001","session_id":"a6000000-0000-4000-8000-000000000001"}'
sql() { psql -X -qAt -v ON_ERROR_STOP=1 --command "set role authenticated; select set_config('request.jwt.claims','$claims',false); $1" | tail -n 1; }
sql "select public.shared_rag_provider_control_v1('accept_consent','{\"policyVersion\":\"$policy\"}');" >/dev/null
# Two independent clients race on the same ticket. No provider call.
binding="$(sql 'select public.fixture_provider_binding();')"
consume() {
  local b="$1" delay="$2" outfile="$3"
  psql -X -qAt -v ON_ERROR_STOP=1 --command "set role authenticated; select set_config('request.jwt.claims','$claims',false); begin; select coalesce(public.shared_rag_provider_control_v1('consume',jsonb_build_object('binding','$b'::jsonb,'reservationId','$b'::jsonb->>'invocationId'))->>'state','denied'); select pg_sleep($delay); commit;" >"$outfile"
}
consume "$binding" 0.3 "$tmp/one" & p1=$!
consume "$binding" 0 "$tmp/two" & p2=$!
wait "$p1"; wait "$p2"
test "$(grep -hxc consumed "$tmp/one" "$tmp/two" | awk '{s+=$1} END{print s}')" = 1
test "$(grep -hxc denied "$tmp/one" "$tmp/two" | awk '{s+=$1} END{print s}')" = 1
# Eight more charges; two distinct tickets race for the final budget slot.
for i in $(seq 1 8); do
  b="$(sql 'select public.fixture_provider_binding();')"
  consume "$b" 0 "$tmp/extra"
  grep -qx consumed "$tmp/extra"
done
b1="$(sql 'select public.fixture_provider_binding();')"
b2="$(sql 'select public.fixture_provider_binding();')"
consume "$b1" 0.3 "$tmp/three" & p1=$!
consume "$b2" 0 "$tmp/four" & p2=$!
wait "$p1"; wait "$p2"
test "$(grep -hxc consumed "$tmp/three" "$tmp/four" | awk '{s+=$1} END{print s}')" = 1
test "$(grep -hxc denied "$tmp/three" "$tmp/four" | awk '{s+=$1} END{print s}')" = 1
test "$(psql -X -qAt -v ON_ERROR_STOP=1 --command 'select count(*) from studydeck_shared_rag.provider_ticket where consumed_at is not null;')" = 10
printf '%s\n' "PASS native PostgreSQL $contract concurrent duplicate consume and final quota slot; exactly 10 charged"
