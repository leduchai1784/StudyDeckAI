-- PROPOSAL ONLY. No data or gate seed; no mutation to existing QA/catalog/provider lane.
begin;
create table studydeck_shared_rag.public_examples_gate (
  singleton boolean primary key default true check(singleton),
  enabled boolean not null default false
);
create table studydeck_shared_rag.public_examples (
  chunk_id uuid primary key,
  slot integer not null check(slot between 1 and 32),
  course_id uuid not null references public.courses(id),
  lesson_id uuid not null references public.lessons(id),
  vocabulary_id uuid not null references public.vocabulary(id),
  original_id bigint not null check(original_id>0),
  source_entry_id text not null check(length(source_entry_id) between 1 and 120),
  source_sense_index integer not null check(source_sense_index between 0 and 1000),
  source_example_index integer not null check(source_example_index between 0 and 1000),
  namespace text not null check(namespace='studydeck.catalog.v1.ielts_open'),
  source_id text not null check(source_id='word_atlas_cc_by_4'),
  source_revision text not null check(source_revision='c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5'),
  release_sha256 text not null check(release_sha256='4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb'),
  locator text not null check(locator='example'),
  payload_sha256 text not null check(payload_sha256 ~ '^[0-9a-f]{64}$'),
  excerpt_sha256 text not null check(excerpt_sha256 ~ '^[0-9a-f]{64}$'),
  review_status text not null default 'pending' check(review_status in ('pending','approved','rejected')),
  rights_status text not null default 'pending' check(rights_status in ('pending','allowed','denied')),
  rights_scope text not null check(rights_scope='shared_learning_public_examples_v2'),
  active boolean not null default false,
  withdrawn boolean not null default false,
  source_url text not null check(source_url='https://github.com/designfuchen/word-atlas'),
  license_url text not null check(license_url='https://creativecommons.org/licenses/by/4.0/'),
  license_id text not null check(license_id='CC-BY-4.0'),
  attribution text not null check(attribution='Word Atlas contributors — CC BY 4.0; English example unchanged.'),
  rights_reference text not null check(length(rights_reference) between 1 and 300 and btrim(rights_reference)<>''),
  review_reference text not null check(length(review_reference) between 1 and 300 and btrim(review_reference)<>''),
  check(not active or (review_status='approved' and rights_status='allowed' and not withdrawn))
);
create unique index public_examples_active_slot on studydeck_shared_rag.public_examples(slot) where active;
create unique index public_examples_active_word on studydeck_shared_rag.public_examples(vocabulary_id) where active;
create unique index public_examples_active_original on studydeck_shared_rag.public_examples(original_id) where active;
alter table studydeck_shared_rag.public_examples_gate enable row level security;
alter table studydeck_shared_rag.public_examples_gate force row level security;
alter table studydeck_shared_rag.public_examples enable row level security;
alter table studydeck_shared_rag.public_examples force row level security;
revoke all on studydeck_shared_rag.public_examples_gate,studydeck_shared_rag.public_examples from public,anon,authenticated,service_role;
grant select,insert,update on studydeck_shared_rag.public_examples_gate,studydeck_shared_rag.public_examples to service_role;

-- Definer RPCs expose only approved exact public fields. Neither raw registry nor
-- any pending catalog row is granted to authenticated users. Explicit checks
-- replace reliance on bypassed RLS, including signed current session ownership.
create function studydeck_shared_rag.public_examples_allowed()
returns boolean language plpgsql stable security definer set search_path='' as $$
declare uid uuid:=auth.uid(); claim text:=auth.jwt()->>'session_id';
begin
  if uid is null or claim is null or claim !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    or auth.jwt()->>'role' is distinct from 'authenticated'
    or auth.jwt()->'is_anonymous'='true'::jsonb then return false; end if;
  return exists(select 1 from auth.sessions where id=claim::uuid and user_id=uid)
    and coalesce(public.has_current_learner_consent(),false)
    and exists(select 1 from studydeck_shared_rag.public_examples_gate where singleton and enabled);
exception when others then return false;
end $$;
revoke all on function studydeck_shared_rag.public_examples_allowed() from public,anon,authenticated,service_role;

create function studydeck_shared_rag.public_example_binding(m studydeck_shared_rag.public_examples)
returns jsonb language sql immutable security invoker set search_path='' as $$
  select jsonb_build_object('namespace',m.namespace,'courseId',m.course_id,'lessonId',m.lesson_id,
    'vocabularyId',m.vocabulary_id,'sourceId',m.source_id,'sourceRevision',m.source_revision,
    'releaseSha256',m.release_sha256,'chunkId',m.chunk_id,'locator',m.locator,
    'payloadSha256',m.payload_sha256,'excerptSha256',m.excerpt_sha256)
$$;
revoke all on function studydeck_shared_rag.public_example_binding(studydeck_shared_rag.public_examples) from public,anon,authenticated,service_role;

create function public.shared_rag_public_examples_manifest_v2()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  if studydeck_shared_rag.public_examples_allowed() is not true then return '[]'::jsonb; end if;
  select coalesce(jsonb_agg(studydeck_shared_rag.public_example_binding(m)||jsonb_build_object(
    'reviewStatus',m.review_status,'rightsStatus',m.rights_status,'rightsScope',m.rights_scope,
    'active',m.active,'withdrawn',m.withdrawn,'sourceUrl',m.source_url,'licenseId',m.license_id,
    'licenseUrl',m.license_url,'attribution',m.attribution,'rightsReference',m.rights_reference,
    'reviewReference',m.review_reference) order by m.chunk_id),'[]'::jsonb)
    into result from (select * from studydeck_shared_rag.public_examples
      where active and not withdrawn and review_status='approved' and rights_status='allowed' order by chunk_id limit 33) m;
  if jsonb_array_length(result)>32 then return '[]'::jsonb; end if;
  return result;
exception when others then return '[]'::jsonb;
end $$;

create function public.shared_rag_public_examples_read_v2(p_bindings jsonb)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  if studydeck_shared_rag.public_examples_allowed() is not true or jsonb_typeof(p_bindings) is distinct from 'array' then return '[]'::jsonb; end if;
  if jsonb_array_length(p_bindings) not between 1 and 32 or octet_length(p_bindings::text)>50000
    or (select count(distinct value->>'chunkId') from jsonb_array_elements(p_bindings))<>jsonb_array_length(p_bindings)
  then return '[]'::jsonb; end if;
  with req as (
    select value binding, case when value->>'chunkId' ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      then (value->>'chunkId')::uuid end chunk_id from jsonb_array_elements(p_bindings)
  ), checked as (
    select m.*,v.term,v.example from req join studydeck_shared_rag.public_examples m
      on m.chunk_id=req.chunk_id and studydeck_shared_rag.public_example_binding(m)=req.binding
    join public.courses c on c.id=m.course_id and c.topic=m.namespace
    join public.lessons l on l.id=m.lesson_id and l.course_id=c.id
    join public.vocabulary v on v.id=m.vocabulary_id and v.lesson_id=l.id
    where m.active and not m.withdrawn and m.review_status='approved' and m.rights_status='allowed'
      and c.review_status in ('pending','approved') and l.review_status in ('pending','approved')
      and v.review_status in ('pending','approved') and v.type='word' and v.source='system'
      and length(v.term) between 1 and 120 and length(v.example) between 1 and 1000
      and c.description::jsonb->>'format'='studydeck.catalog.release.v1' and c.description::jsonb->>'state'='ready'
      and c.description::jsonb->>'source_sha256'=m.release_sha256
      and l.content::jsonb->>'format'='studydeck.catalog.lesson.v1' and l.content::jsonb->>'kind'='vocabulary_topic'
      and l.content::jsonb->>'source_file'='assets/data/ielts_open_topics.json'
      and (select count(*) from jsonb_array_elements(l.content::jsonb->'vocabulary_bindings') b where b->'original_id'=to_jsonb(m.original_id))=1
      and (select count(*) from jsonb_array_elements(l.content::jsonb->'vocabulary_bindings') b
        where b->'original_id'=to_jsonb(m.original_id) and b->>'vocabulary_id'=m.vocabulary_id::text)=1
      and (select count(*) from jsonb_array_elements(l.content::jsonb->'payload'->'words') w where w->'id'=to_jsonb(m.original_id))=1
      and (select count(*) from jsonb_array_elements(l.content::jsonb->'payload'->'words') w
        where w->'id'=to_jsonb(m.original_id) and w->>'title'=v.term and w->>'source_id'=m.source_id
          and w->>'source_entry_id'=m.source_entry_id and w->'source_sense_index'=to_jsonb(m.source_sense_index)
          and w->'source_example_index'=to_jsonb(m.source_example_index) and w->>'example'=v.example)=1
      and encode(sha256(convert_to(v.example,'UTF8')),'hex')=m.excerpt_sha256
      and studydeck_shared_rag.payload_sha(array['studydeck.shared.vocabulary.extract.v1',m.namespace,m.course_id::text,m.lesson_id::text,
        m.vocabulary_id::text,m.source_id,m.source_revision,m.release_sha256,v.term,m.locator,v.example])=m.payload_sha256
  )
  select coalesce(jsonb_agg(jsonb_build_object('namespace',e.namespace,'courseId',e.course_id,'lessonId',e.lesson_id,
    'vocabularyId',e.vocabulary_id,'sourceId',e.source_id,'sourceRevision',e.source_revision,'releaseSha256',e.release_sha256,
    'chunkId',e.chunk_id,'term',e.term,'locator',e.locator,'excerpt',e.example,'fieldReviewStatus','approved',
    'releaseState','ready','active',true,'withdrawn',false,'checkedForRequest',true,'accessAllowed',true) order by e.chunk_id),'[]'::jsonb)
    into result from checked e;
  if jsonb_array_length(result)<>jsonb_array_length(p_bindings) then return '[]'::jsonb; end if;
  return result;
exception when others then return '[]'::jsonb;
end $$;
revoke all on function public.shared_rag_public_examples_manifest_v2(),public.shared_rag_public_examples_read_v2(jsonb) from public,anon,authenticated,service_role;
grant execute on function public.shared_rag_public_examples_manifest_v2(),public.shared_rag_public_examples_read_v2(jsonb) to authenticated;
commit;
