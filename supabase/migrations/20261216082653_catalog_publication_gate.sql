-- Owner-authorized group 1, 2026-12-16. Publication is separate from review.
-- Existing owner-published/reference data keeps reference access; new rows default
-- hidden. Only complete active CEFR/topic words receive owner review approval.
-- This is not expert/IELTS certification or permission to use pending data in AI.
begin;
set local lock_timeout='5s';
set local statement_timeout='120s';

do $$
declare t text; predicate text;
begin
  foreach t in array array[
    'courses','lessons','vocabulary','quizzes','questions','eduwords',
    'listening_tests','listening_sections','listening_questions',
    'dictation_exercises','dictation_sentences','ipa_categories','ipa_questions',
    'reading_tests','reading_passages','reading_questions','speaking_topics','speaking_questions'
  ] loop
    -- Never give public clients authority to publish or approve content.
    if has_table_privilege('anon','public.'||t,'INSERT,UPDATE,DELETE')
      or has_table_privilege('authenticated','public.'||t,'INSERT,UPDATE,DELETE') then
      raise exception 'Unexpected client catalog write privileges: %',t;
    end if;
    -- Fresh installs already receive review_status from the historical catalog
    -- migration; the reconciled Cloud upgrade did not have that column.
    execute format('alter table public.%I add column if not exists review_status text not null default ''pending'' check (review_status in (''pending'',''approved'',''rejected''))',t);
    execute format('alter table public.%I add column catalog_access text not null default ''hidden'' check (catalog_access in (''hidden'',''reference''))',t);
    execute format('alter table public.%I add column review_basis text',t);
    -- Cloud wrapper pins every pre-existing row before this compatibility step.
    -- Reference access is a record of existing publication, never review approval.
    execute format('update public.%I set catalog_access=''reference''',t);
    execute format('alter table public.%I enable row level security',t);
    predicate := 'review_status <> ''rejected'' and (review_status = ''approved'' or catalog_access = ''reference'')';
    predicate := predicate || case t
      when 'lessons' then ' and exists (select 1 from public.courses p where p.id = course_id)'
      when 'vocabulary' then ' and (lesson_id is null or exists (select 1 from public.lessons p where p.id = lesson_id))'
      when 'quizzes' then ' and (lesson_id is null or exists (select 1 from public.lessons p where p.id = lesson_id))'
      when 'questions' then ' and exists (select 1 from public.quizzes p where p.id = quiz_id)'
      when 'listening_sections' then ' and exists (select 1 from public.listening_tests p where p.id = test_id)'
      when 'listening_questions' then ' and exists (select 1 from public.listening_sections p where p.id = section_id)'
      when 'dictation_sentences' then ' and exists (select 1 from public.dictation_exercises p where p.id = exercise_id)'
      when 'ipa_questions' then ' and exists (select 1 from public.ipa_categories p where p.id = category_id)'
      when 'reading_passages' then ' and exists (select 1 from public.reading_tests p where p.id = test_id)'
      when 'reading_questions' then ' and exists (select 1 from public.reading_passages p where p.id = passage_id)'
      when 'speaking_questions' then ' and exists (select 1 from public.speaking_topics p where p.id = topic_id)'
      else '' end;
    if exists(select 1 from pg_policies where schemaname='public' and tablename=t and policyname='approved_catalog_required') then
      if not exists(select 1 from pg_policies where schemaname='public' and tablename=t and policyname='approved_catalog_required' and permissive='RESTRICTIVE' and cmd='SELECT' and roles @> array['anon','authenticated']::name[]) then
        raise exception 'Unexpected existing catalog policy: %',t;
      end if;
      execute format('alter policy approved_catalog_required on public.%I using (%s)',t,predicate);
    else
      execute format('create policy approved_catalog_required on public.%I as restrictive for select to anon,authenticated using (%s)',t,predicate);
    end if;
  end loop;
end $$;

-- Match the six required fields used by the current cleaned CEFR app payload.
-- Explicit original-id -> UUID bindings avoid title-based or cross-lesson joins.
with eligible as (
  select distinct v.id
  from public.courses c join public.lessons l on l.course_id=c.id
  cross join lateral jsonb_array_elements(l.content::jsonb->'payload'->'words') w
  cross join lateral jsonb_array_elements(l.content::jsonb->'vocabulary_bindings') b
  join public.vocabulary v on v.id=(b.value->>'vocabulary_id')::uuid and v.lesson_id=l.id
  where c.topic in ('studydeck.catalog.v1.cefr','studydeck.catalog.v1.expanded_cefr','studydeck.catalog.v1.expanded_topic')
    and b.value->'original_id'=w.value->'id'
    and v.term=w.value->>'title' and v.meaning=w.value->>'viword'
    and not exists (
      select 1 from unnest(array['title','viword','description','part_of_speech','transcription','example']) f
      where jsonb_typeof(w.value->f) is distinct from 'string'
        or lower(btrim(translate(w.value->>f,U&'\200B\200C\200D\FEFF',''))) in ('','-','—','...','…','n/a','//','/.../')
        or (f<>'title' and lower(btrim(translate(w.value->>f,U&'\200B\200C\200D\FEFF',''))) in ('null','none','unknown','undefined','tbd'))
    )
)
update public.vocabulary v set review_status='approved',
  review_basis='owner_cleaned_active_app_20261216_required6; not_independent_expert_review'
from eligible e where v.id=e.id;

-- The deployed private grammar reader bypasses RLS. Keep its bounded existing
-- source pin and sanitizer, but make rejected/hidden parents and children deny.
do $$
declare definition text;
begin
  if to_regprocedure('studydeck_private.read_grammar_catalog(uuid,integer,integer)') is not null then
    select pg_get_functiondef('studydeck_private.read_grammar_catalog(uuid,integer,integer)'::regprocedure) into definition;
    if position('coalesce(to_jsonb(c)->>''review_status'',''pending'') in (''approved'',''pending'')' in definition)=0
      or position('coalesce(to_jsonb(l)->>''review_status'',''pending'') in (''approved'',''pending'')' in definition)=0 then
      raise exception 'Grammar reader changed; re-audit before deployment';
    end if;
    definition:=replace(definition,
      'coalesce(to_jsonb(c)->>''review_status'',''pending'') in (''approved'',''pending'')',
      'c.review_status <> ''rejected'' and (c.review_status = ''approved'' or c.catalog_access = ''reference'')');
    definition:=replace(definition,
      'coalesce(to_jsonb(l)->>''review_status'',''pending'') in (''approved'',''pending'')',
      'l.review_status <> ''rejected'' and (l.review_status = ''approved'' or l.catalog_access = ''reference'')');
    execute definition;
  end if;
end $$;
commit;
