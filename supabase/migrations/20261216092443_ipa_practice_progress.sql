-- LOCAL REVIEW ONLY: owner approval of this exact migration is required for Cloud.
-- Practice/reference history only. No assessment/IELTS/mastery or legacy writes.
begin;
set local lock_timeout = '5s';

create schema ipa_practice_private;
revoke all on schema ipa_practice_private from public, anon, authenticated;
grant usage on schema ipa_practice_private to authenticated;

create table public.ipa_practice_attempts (
  user_id uuid not null references auth.users(id) on delete cascade,
  id uuid not null,
  category_id text not null references public.ipa_categories(id),
  parent_id uuid,
  state jsonb not null check (jsonb_typeof(state) = 'object' and octet_length(state::text) <= 65536),
  revision integer not null check (revision > 0),
  operation_id uuid not null,
  correct_count integer not null check (correct_count >= 0),
  answered_count integer not null check (answered_count >= correct_count),
  total_count integer not null check (total_count between 1 and 100 and total_count >= answered_count),
  completed boolean not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, id),
  foreign key (user_id, parent_id) references public.ipa_practice_attempts(user_id, id),
  check (not completed or answered_count = total_count)
);
create index ipa_practice_attempts_owner_recent on public.ipa_practice_attempts(user_id, updated_at desc);
create index ipa_practice_attempts_owner_category on public.ipa_practice_attempts(user_id, category_id, updated_at desc);
alter table public.ipa_practice_attempts enable row level security;
revoke all on public.ipa_practice_attempts from public, anon, authenticated;
grant select on public.ipa_practice_attempts to authenticated;
create policy ipa_practice_read_own on public.ipa_practice_attempts for select to authenticated
  using (user_id = (select auth.uid())
    and not coalesce((select auth.jwt()->>'is_anonymous')::boolean, false)
    and (select public.has_current_learner_consent()));

-- A private definer is needed to validate answers/derive counts while direct
-- INSERT/UPDATE remain forbidden. Public API wrapper below is security invoker.
create function ipa_practice_private.save_attempt(
  p_attempt_id uuid, p_state jsonb, p_expected_revision integer, p_operation_id uuid
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  owner_id uuid := auth.uid();
  old_row public.ipa_practice_attempts;
  saved public.ipa_practice_attempts;
  parent public.ipa_practice_attempts;
  category text;
  ids text[];
  question_id text;
  selected text;
  q public.ipa_questions;
  cursor_index integer;
  answered integer;
  correct integer := 0;
  retry_parent uuid;
  complete boolean;
  existing boolean;
  expected_ids text[];
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean, false)
      or not public.has_current_learner_consent() then
    raise exception 'Authenticated consent is required' using errcode = '42501';
  end if;
  if p_attempt_id is null or p_operation_id is null or p_expected_revision is null
      or p_expected_revision < 0 or p_state is null
      or jsonb_typeof(p_state) is distinct from 'object'
      or octet_length(p_state::text) > 65536 then
    raise exception 'Invalid IPA state' using errcode = '22023';
  end if;
  if (select count(*) from jsonb_object_keys(p_state)) <> 10
      or not p_state ?& array['schemaVersion','id','categoryId','questionIds','answers',
        'targetWords','cursor','startedAt','completedAt','parentId']
      or p_state->'schemaVersion' is distinct from '1'::jsonb
      or p_state->>'id' is distinct from p_attempt_id::text
      or jsonb_typeof(p_state->'categoryId') is distinct from 'string'
      or jsonb_typeof(p_state->'questionIds') is distinct from 'array'
      or jsonb_typeof(p_state->'answers') is distinct from 'object'
      or jsonb_typeof(p_state->'targetWords') is distinct from 'object'
      or jsonb_typeof(p_state->'cursor') is distinct from 'number'
      or p_state->>'cursor' !~ '^(0|[1-9][0-9]?)$'
      or jsonb_typeof(p_state->'startedAt') is distinct from 'string' then
    raise exception 'Invalid IPA state fields' using errcode = '22023';
  end if;
  category := p_state->>'categoryId';
  if not exists (select 1 from public.ipa_categories c where c.id = category
      and c.review_status <> 'rejected'
      and (c.review_status = 'approved' or c.catalog_access = 'reference')) then
    raise exception 'IPA reference is unavailable' using errcode = '42501';
  end if;
  if exists(select 1 from jsonb_array_elements(p_state->'questionIds') j
      where jsonb_typeof(j) <> 'string') then
    raise exception 'Invalid question identifiers' using errcode = '22023';
  end if;
  ids := array(select jsonb_array_elements_text(p_state->'questionIds'));
  cursor_index := (p_state->>'cursor')::integer;
  answered := (select count(*) from jsonb_object_keys(p_state->'answers'));
  if coalesce(cardinality(ids), 0) not between 1 and 100
      or cardinality(ids) <> (select count(distinct i) from unnest(ids) i)
      or cursor_index >= cardinality(ids)
      or answered not between cursor_index and cursor_index + 1
      or (select count(*) from jsonb_object_keys(p_state->'targetWords')) <> cardinality(ids)
      or exists(select 1 from jsonb_object_keys(p_state->'answers') k where not k = any(ids))
      or exists(select 1 from jsonb_object_keys(p_state->'targetWords') k where not k = any(ids)) then
    raise exception 'Invalid IPA answer sequence' using errcode = '22023';
  end if;
  for idx in 1..cardinality(ids) loop
    question_id := ids[idx];
    select * into q from public.ipa_questions where id = question_id and category_id = category
      and review_status <> 'rejected' and (review_status = 'approved' or catalog_access = 'reference');
    if not found or q.word_a = q.word_b or q.target_word not in(q.word_a, q.word_b)
        or jsonb_typeof(p_state->'targetWords'->question_id) is distinct from 'string'
        or p_state->'targetWords'->>question_id is distinct from q.target_word then
      raise exception 'IPA content changed or is unavailable' using errcode = '22023';
    end if;
    if idx <= cursor_index and not p_state->'answers' ? question_id then
      raise exception 'Unanswered previous question' using errcode = '22023';
    end if;
    if p_state->'answers' ? question_id then
      if idx > cursor_index + 1 or jsonb_typeof(p_state->'answers'->question_id) <> 'string' then
        raise exception 'Unexpected IPA answer' using errcode = '22023';
      end if;
      selected := p_state->'answers'->>question_id;
      if selected not in(q.word_a, q.word_b) then
        raise exception 'Unknown IPA option' using errcode = '22023';
      end if;
      if selected = q.target_word then correct := correct + 1; end if;
    end if;
  end loop;
  if p_state->'parentId' <> 'null'::jsonb then
    if jsonb_typeof(p_state->'parentId') <> 'string' then
      raise exception 'Invalid retry parent' using errcode = '22023';
    end if;
    retry_parent := (p_state->>'parentId')::uuid;
  end if;
  complete := p_state->'completedAt' <> 'null'::jsonb;
  if (p_state->>'startedAt')::timestamptz > now() + interval '5 minutes'
      or (complete and (jsonb_typeof(p_state->'completedAt') <> 'string'
        or answered <> cardinality(ids) or cursor_index <> cardinality(ids) - 1
        or (p_state->>'completedAt')::timestamptz < (p_state->>'startedAt')::timestamptz
        or (p_state->>'completedAt')::timestamptz > now() + interval '5 minutes')) then
    raise exception 'Invalid IPA completion' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(owner_id::text || p_attempt_id::text, 0));
  select * into old_row from public.ipa_practice_attempts
    where user_id = owner_id and id = p_attempt_id for update;
  existing := found;
  if existing and old_row.operation_id = p_operation_id then
    if old_row.state <> p_state then
      raise exception 'Operation identifier reused' using errcode = '22023';
    end if;
    return jsonb_build_object('state', old_row.state, 'revision', old_row.revision,
      'operation_id', old_row.operation_id, 'updated_at', old_row.updated_at);
  end if;
  if (not existing and p_expected_revision <> 0)
      or (existing and old_row.revision <> p_expected_revision) then
    raise exception 'IPA revision conflict' using errcode = '40001';
  end if;
  if existing then
    if old_row.completed or old_row.category_id <> category
        or old_row.state->'questionIds' <> p_state->'questionIds'
        or old_row.state->'targetWords' <> p_state->'targetWords'
        or old_row.state->'startedAt' <> p_state->'startedAt'
        or old_row.state->'parentId' <> p_state->'parentId'
        or not ((old_row.state->'answers') <@ (p_state->'answers'))
        or (old_row.state->>'cursor')::integer > cursor_index then
      raise exception 'IPA responses are immutable' using errcode = '22023';
    end if;
  elsif retry_parent is not null then
    select * into parent from public.ipa_practice_attempts
      where user_id = owner_id and id = retry_parent and category_id = category and completed;
    if not found then raise exception 'Retry parent unavailable' using errcode = '22023'; end if;
    expected_ids := array(select key from jsonb_each_text(parent.state->'answers')
      where value is distinct from parent.state->'targetWords'->>key order by key);
    if expected_ids is distinct from array(select i from unnest(ids) i order by i) then
      raise exception 'Retry must contain the missed questions' using errcode = '22023';
    end if;
  else
    expected_ids := array(select id from public.ipa_questions where category_id = category
      and review_status <> 'rejected' and (review_status = 'approved' or catalog_access = 'reference') order by id);
    if expected_ids is distinct from array(select i from unnest(ids) i order by i) then
      raise exception 'Full attempt must contain the category questions' using errcode = '22023';
    end if;
  end if;
  insert into public.ipa_practice_attempts(user_id,id,category_id,parent_id,state,
      revision,operation_id,correct_count,answered_count,total_count,completed)
    values(owner_id,p_attempt_id,category,retry_parent,p_state,p_expected_revision + 1,
      p_operation_id,correct,answered,cardinality(ids),complete)
    on conflict(user_id,id) do update set state = excluded.state,
      revision = excluded.revision, operation_id = excluded.operation_id,
      correct_count = excluded.correct_count, answered_count = excluded.answered_count,
      completed = excluded.completed, updated_at = now()
    returning * into saved;
  return jsonb_build_object('state', saved.state, 'revision', saved.revision,
    'operation_id', saved.operation_id, 'updated_at', saved.updated_at);
end;
$$;
revoke all on function ipa_practice_private.save_attempt(uuid,jsonb,integer,uuid) from public,anon,authenticated;
grant execute on function ipa_practice_private.save_attempt(uuid,jsonb,integer,uuid) to authenticated;

create function public.save_ipa_practice_attempt(
  p_attempt_id uuid,p_state jsonb,p_expected_revision integer,p_operation_id uuid
) returns jsonb language sql security invoker set search_path = '' as $$
  select ipa_practice_private.save_attempt(p_attempt_id,p_state,p_expected_revision,p_operation_id);
$$;
revoke all on function public.save_ipa_practice_attempt(uuid,jsonb,integer,uuid) from public,anon,authenticated;
grant execute on function public.save_ipa_practice_attempt(uuid,jsonb,integer,uuid) to authenticated;

comment on table public.ipa_practice_attempts is
  'User-scoped reference listening practice, not IELTS assessment or mastery. Counts validated from source; client writes via RPC only.';

-- One latest attempt for every practiced category, not a globally truncated
-- history which could hide less-recent categories on a new device. RLS applies.
create function public.get_ipa_practice_overview()
returns jsonb language sql stable security invoker set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('state', r.state,
    'revision', r.revision, 'operation_id', r.operation_id)), '[]'::jsonb)
  from (
    select distinct on (category_id) category_id,state,revision,operation_id
    from public.ipa_practice_attempts
    where user_id = (select auth.uid())
    order by category_id, (state->>'startedAt')::timestamptz desc, id desc
  ) r;
$$;
revoke all on function public.get_ipa_practice_overview() from public,anon,authenticated;
grant execute on function public.get_ipa_practice_overview() to authenticated;
commit;
