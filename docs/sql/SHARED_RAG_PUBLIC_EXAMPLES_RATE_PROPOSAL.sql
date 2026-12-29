-- PROPOSAL ONLY. Apply after empty reviewed public example registry, BEFORE any active gate or rows.
begin;
lock table studydeck_shared_rag.public_examples_gate,studydeck_shared_rag.public_examples in access exclusive mode;
do $$ begin
 if exists(select 1 from studydeck_shared_rag.public_examples_gate where enabled)
    or exists(select 1 from studydeck_shared_rag.public_examples where active)
 then raise exception 'Close public example release before installing rate boundary'; end if;
end $$;

-- No question, source, history, token, IP or response saved. One private
-- current-minute counter per account, deleted automatically with the account.
create table studydeck_shared_rag.public_examples_rate (
 user_id uuid primary key references auth.users(id) on delete cascade,
 window_start timestamptz not null,
 calls integer not null check(calls between 1 and 60)
);
create index public_examples_rate_age on studydeck_shared_rag.public_examples_rate(window_start);
alter table studydeck_shared_rag.public_examples_rate enable row level security;
alter table studydeck_shared_rag.public_examples_rate force row level security;
revoke all on studydeck_shared_rag.public_examples_rate from public,anon,authenticated,service_role;

-- The same authenticated current session/consent/public gate is required
-- before counting. INSERT ON CONFLICT row lock is the durable cap across
-- instances, tabs and sessions; no refund, reset on replay, or raw input.
create function studydeck_shared_rag.public_examples_try_admit()
returns boolean language plpgsql volatile security definer set search_path='' as $$
declare uid uuid:=auth.uid(); bucket timestamptz:=date_trunc('minute',clock_timestamp()); used integer;
begin
 if studydeck_shared_rag.public_examples_allowed() is not true or uid is null then return false; end if;
 insert into studydeck_shared_rag.public_examples_rate as existing(user_id,window_start,calls)
 values(uid,bucket,1)
 on conflict(user_id) do update set window_start=excluded.window_start,
 calls=case when existing.window_start<excluded.window_start then 1 else existing.calls+1 end
 where existing.window_start<excluded.window_start or (existing.window_start=excluded.window_start and existing.calls<60)
 returning calls into used;
 if used is null then return false; end if;
 -- First request each minute opportunistically removes expired counters, with
 -- limited work and no wait on another active account. Owner maintenance also
 -- runs when there is no traffic; no raw request information is retained.
 if used=1 then
  delete from studydeck_shared_rag.public_examples_rate where user_id in (
   select user_id from studydeck_shared_rag.public_examples_rate
    where window_start < clock_timestamp()-interval '24 hours'
    order by window_start limit 100 for update skip locked
  );
 end if;
 return true;
exception when others then return false;
end $$;
revoke all on function studydeck_shared_rag.public_examples_try_admit() from public,anon,authenticated,service_role;

-- Retention maintenance, fixed bounded batch and aggregate count only. Run
-- daily via authorized operator even during traffic gaps; repeat if 1000
-- deletions reported until zero. Account deletion still cascades immediately.
create function studydeck_shared_rag.purge_public_examples_rate()
returns integer language plpgsql volatile security definer set search_path='' as $$
declare removed integer;
begin
 delete from studydeck_shared_rag.public_examples_rate where user_id in (
  select user_id from studydeck_shared_rag.public_examples_rate
   where window_start < clock_timestamp()-interval '24 hours'
   order by window_start limit 1000 for update skip locked
 );
 get diagnostics removed=row_count;
 return removed;
end $$;
revoke all on function studydeck_shared_rag.purge_public_examples_rate() from public,anon,authenticated,service_role;
grant execute on function studydeck_shared_rag.purge_public_examples_rate() to service_role;

-- Retain exact source/RLS functions without duplicating their query. Move
-- implementations behind private schema and revoke all client executes before
-- installing the same public API names atomically. No unmetered public route.
alter function public.shared_rag_public_examples_manifest_v2() set schema studydeck_shared_rag;
alter function studydeck_shared_rag.shared_rag_public_examples_manifest_v2() rename to public_examples_manifest_unmetered_v2;
alter function public.shared_rag_public_examples_read_v2(jsonb) set schema studydeck_shared_rag;
alter function studydeck_shared_rag.shared_rag_public_examples_read_v2(jsonb) rename to public_examples_read_unmetered_v2;
revoke all on function studydeck_shared_rag.public_examples_manifest_unmetered_v2(),
 studydeck_shared_rag.public_examples_read_unmetered_v2(jsonb) from public,anon,authenticated,service_role;

create function public.shared_rag_public_examples_manifest_v2()
returns jsonb language plpgsql volatile security definer set search_path='' as $$
begin
 if studydeck_shared_rag.public_examples_allowed() is not true then return '[]'::jsonb; end if;
 if studydeck_shared_rag.public_examples_try_admit() is not true then raise sqlstate 'PT429' using message='Rate limited'; end if;
 return studydeck_shared_rag.public_examples_manifest_unmetered_v2();
end $$;
create function public.shared_rag_public_examples_read_v2(p_bindings jsonb)
returns jsonb language plpgsql volatile security definer set search_path='' as $$
begin
 if studydeck_shared_rag.public_examples_allowed() is not true then return '[]'::jsonb; end if;
 if studydeck_shared_rag.public_examples_try_admit() is not true then raise sqlstate 'PT429' using message='Rate limited'; end if;
 return studydeck_shared_rag.public_examples_read_unmetered_v2(p_bindings);
end $$;
revoke all on function public.shared_rag_public_examples_manifest_v2(),public.shared_rag_public_examples_read_v2(jsonb) from public,anon,authenticated,service_role;
grant execute on function public.shared_rag_public_examples_manifest_v2(),public.shared_rag_public_examples_read_v2(jsonb) to authenticated;
commit;
