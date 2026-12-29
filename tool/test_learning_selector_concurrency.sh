#!/usr/bin/env bash
set -euo pipefail
export PGHOST=localhost PGPORT=5432 PGUSER=postgres PGDATABASE=learning_selector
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
-- Isolated native concurrency stub only; disposable full regression uses
-- existing actual learner consent contract and authorization fixtures.
create function public.has_current_learner_consent() returns boolean language sql stable as $$ select true $$;
insert into auth.users values('d1000000-0000-4000-8000-000000000001');
insert into auth.sessions values
 ('d2000000-0000-4000-8000-000000000001','d1000000-0000-4000-8000-000000000001'),
 ('d2000000-0000-4000-8000-000000000002','d1000000-0000-4000-8000-000000000001');
SQL
psql -v ON_ERROR_STOP=1 -f docs/sql/LEARNING_ACTION_SELECTOR_PROPOSAL.sql
psql -v ON_ERROR_STOP=1 <<'SQL'
update studydeck_selector.gate set enabled=true,pilot_user_id='d1000000-0000-4000-8000-000000000001',
 issued_at=clock_timestamp()-interval '1 minute',expires_at=clock_timestamp()+interval '10 minutes' where singleton;
SQL
claims='{"sub":"d1000000-0000-4000-8000-000000000001","session_id":"d2000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":false}'
run() {
  local op="$1" payload="$2"
  psql -qAt -v ON_ERROR_STOP=1 -c "begin; set local role authenticated; set local request.jwt.claims='$claims'; select public.learning_action_selector_control_v1('$op','$payload'::jsonb); commit;"
}
test "$(run consent '{"allowed":true,"policy_version":"learning-selector-v1"}')" = '{"consent": true, "policy_version": "learning-selector-v1"}'
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Same UUID concurrent calls: precisely one spends one slot.
payload='{"request_id":"d3000000-0000-4000-8000-000000000001","purpose":"recommendation"}'
run reserve "$payload" > "$work/a" & a=$!
run reserve "$payload" > "$work/b" & b=$!
wait "$a"; wait "$b"
test "$(cat "$work/a" "$work/b" | grep -Fc '{"reserved": true}')" -eq 1
# Each contender reconsents for its own real session and reserves in one
# transaction. Advisory lock serializes both sessions on the same QA user.
# A reconsent/session switch cannot create a second independent allowance.
race_session() {
  local own_claims="$1" payload="$2"
  psql -qAt -v ON_ERROR_STOP=1 -c "begin; set local role authenticated; set local request.jwt.claims='$own_claims'; select public.learning_action_selector_control_v1('consent','{\"allowed\":true,\"policy_version\":\"learning-selector-v1\"}'::jsonb); select public.learning_action_selector_control_v1('reserve','$payload'::jsonb); commit;"
}
other_claims='{"sub":"d1000000-0000-4000-8000-000000000001","session_id":"d2000000-0000-4000-8000-000000000002","role":"authenticated","is_anonymous":false}'
race_session "$claims" '{"request_id":"d3000000-0000-4000-8000-000000000002","purpose":"recommendation"}' > "$work/c" & c=$!
race_session "$other_claims" '{"request_id":"d3000000-0000-4000-8000-000000000003","purpose":"agent"}' > "$work/d" & d=$!
wait "$c"; wait "$d"
test "$(cat "$work/c" "$work/d" | grep -Fc '{"reserved": true}')" -eq 1
test "$(psql -qAt -c 'select count(*) from studydeck_selector.ticket')" -eq 2
# Revoke and reconsent cannot refund the consumed reservation.
test "$(run consent '{"allowed":false,"policy_version":"learning-selector-v1"}')" = '{"consent": false, "policy_version": "learning-selector-v1"}'
test "$(run consent '{"allowed":true,"policy_version":"learning-selector-v1"}')" = '{"consent": true, "policy_version": "learning-selector-v1"}'
test -z "$(run reserve '{"request_id":"d3000000-0000-4000-8000-000000000004","purpose":"agent"}')"
test "$(psql -qAt -c 'select count(*) from studydeck_selector.ticket')" -eq 2
echo 'PASS same-account concurrent replay denied, multi-session/two-purpose race hard pilot cap two exact'
