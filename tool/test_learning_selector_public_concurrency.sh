#!/usr/bin/env bash
set -euo pipefail
export PGHOST=localhost PGPORT=5432 PGUSER=postgres PGDATABASE=learning_selector_public
psql -v ON_ERROR_STOP=1 <<'SQL'
create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;
create schema auth;
create table auth.users(id uuid primary key);
create table auth.sessions(id uuid primary key,user_id uuid not null references auth.users(id));
create function auth.uid() returns uuid language sql stable as $$ select (current_setting('request.jwt.claims',true)::jsonb->>'sub')::uuid $$;
create function auth.jwt() returns jsonb language sql stable as $$ select current_setting('request.jwt.claims',true)::jsonb $$;
grant usage on schema auth,public to authenticated,anon;
grant execute on function auth.uid(),auth.jwt() to authenticated,anon;
create function public.has_current_learner_consent() returns boolean language sql stable as $$ select true $$;
insert into auth.users values('f1000000-0000-4000-8000-000000000001'),('f1000000-0000-4000-8000-000000000002');
insert into auth.sessions values('f2000000-0000-4000-8000-000000000001','f1000000-0000-4000-8000-000000000001'),('f2000000-0000-4000-8000-000000000002','f1000000-0000-4000-8000-000000000002');
SQL
psql -v ON_ERROR_STOP=1 -f docs/sql/LEARNING_ACTION_SELECTOR_PROPOSAL.sql
psql -v ON_ERROR_STOP=1 -f docs/sql/LEARNING_ACTION_SELECTOR_PUBLIC_PROPOSAL.sql
psql -v ON_ERROR_STOP=1 -c 'update studydeck_selector.public_gate set enabled=true,maximum_attempts=3 where singleton'
first='{"sub":"f1000000-0000-4000-8000-000000000001","session_id":"f2000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":false}'
second='{"sub":"f1000000-0000-4000-8000-000000000002","session_id":"f2000000-0000-4000-8000-000000000002","role":"authenticated","is_anonymous":false}'
run() {
  local claims="$1" op="$2" payload="$3"
  psql -qAt -v ON_ERROR_STOP=1 -c "begin; set local role authenticated; set local request.jwt.claims='$claims'; select public.learning_action_selector_control_v2('$op','$payload'::jsonb); commit;"
}
consent='{"allowed":true,"policy_version":"learning-selector-v2-public"}'
expected='{"consent": true, "policy_version": "learning-selector-v2-public"}'
test "$(run "$first" consent "$consent")" = "$expected"
test "$(run "$second" consent "$consent")" = "$expected"
test "$(run "$first" reserve '{"request_id":"f3000000-0000-4000-8000-000000000001","purpose":"recommendation"}')" = '{"reserved": true}'
test "$(run "$second" reserve '{"request_id":"f3000000-0000-4000-8000-000000000002","purpose":"agent"}')" = '{"reserved": true}'
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
run "$first" reserve '{"request_id":"f3000000-0000-4000-8000-000000000003","purpose":"agent"}' > "$work/a" & a=$!
run "$second" reserve '{"request_id":"f3000000-0000-4000-8000-000000000004","purpose":"recommendation"}' > "$work/b" & b=$!
wait "$a"; wait "$b"
test "$(cat "$work/a" "$work/b" | grep -Fc '{"reserved": true}')" -eq 1
test "$(psql -qAt -c "select count(*) from studydeck_selector.ticket where lane='public'")" -eq 3
test -z "$(run "$first" reserve '{"request_id":"f3000000-0000-4000-8000-000000000005","purpose":"agent"}')"
# An independent fixture demonstrates account cap across retained pilot
# receipts while the global quota has free slots. No real data or calls.
psql -v ON_ERROR_STOP=1 <<'SQL'
update studydeck_selector.public_gate set maximum_attempts=100 where singleton;
insert into studydeck_selector.ticket(user_id,request_id,session_id,epoch,purpose,reserved_at)
select c.user_id,('f3000000-0000-4000-8000-'||lpad((100+i)::text,12,'0'))::uuid,
 c.session_id,c.epoch,'agent',clock_timestamp()-interval '1 hour'
from studydeck_selector.public_consent c cross join lateral generate_series(1,
  9-(select count(*)::int from studydeck_selector.ticket t where t.user_id=c.user_id)) i
where c.user_id='f1000000-0000-4000-8000-000000000001';
SQL
run "$first" reserve '{"request_id":"f3000000-0000-4000-8000-000000000006","purpose":"agent"}' > "$work/c" & c=$!
run "$first" reserve '{"request_id":"f3000000-0000-4000-8000-000000000007","purpose":"recommendation"}' > "$work/d" & d=$!
wait "$c"; wait "$d"
test "$(cat "$work/c" "$work/d" | grep -Fc '{"reserved": true}')" -eq 1
test "$(psql -qAt -c "select count(*) from studydeck_selector.ticket where user_id='f1000000-0000-4000-8000-000000000001'")" -eq 10
echo 'PASS public global race across accounts and shared account quota race exact'
