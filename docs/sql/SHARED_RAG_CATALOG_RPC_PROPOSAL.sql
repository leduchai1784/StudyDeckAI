-- DRAFT ONLY, not a migration. Empty registry and QA audience. No existing data or ACL changes.
-- Every active grant refers to an independently reviewed exact source/field.
begin;
create schema studydeck_shared_rag;
revoke all on schema studydeck_shared_rag from public, anon, authenticated;
grant usage on schema studydeck_shared_rag to authenticated, service_role;
-- Server-managed, exact-account pilot, capped at 24h. Never seed here.
create table studydeck_shared_rag.qa_audience (
  user_id uuid primary key references auth.users(id) on delete cascade,
  issued_at timestamptz not null,
  expires_at timestamptz not null,
  check (expires_at > issued_at and expires_at <= issued_at + interval '24 hours')
);
alter table studydeck_shared_rag.qa_audience enable row level security;
alter table studydeck_shared_rag.qa_audience force row level security;
revoke all on studydeck_shared_rag.qa_audience from public, anon, authenticated;
grant select on studydeck_shared_rag.qa_audience to authenticated;
grant select, insert, update, delete on studydeck_shared_rag.qa_audience to service_role;
create policy current_qa_audience on studydeck_shared_rag.qa_audience
for select to authenticated using (
  user_id=auth.uid() and issued_at<=statement_timestamp() and expires_at>statement_timestamp()
  and (select public.has_current_learner_consent())
);
create function studydeck_shared_rag.has_active_qa()
returns boolean language sql stable security invoker set search_path='' as $$
  select auth.uid() is not null and (select public.has_current_learner_consent())
    and exists(select 1 from studydeck_shared_rag.qa_audience a
      where a.user_id=auth.uid()
        and a.issued_at<=statement_timestamp() and a.expires_at>statement_timestamp())
$$;
revoke all on function studydeck_shared_rag.has_active_qa() from public,anon,authenticated;
grant execute on function studydeck_shared_rag.has_active_qa() to authenticated, service_role;
create table studydeck_shared_rag.approved_chunks (
  chunk_id uuid primary key,
  namespace text not null check (namespace in (
    'studydeck.catalog.v1.cefr','studydeck.catalog.v1.ielts_open',
    'studydeck.catalog.v1.ielts_legacy','studydeck.catalog.v1.expanded_cefr',
    'studydeck.catalog.v1.expanded_topic')),
  course_id uuid not null references public.courses(id),
  lesson_id uuid not null references public.lessons(id),
  vocabulary_id uuid not null references public.vocabulary(id),
  source_id text not null check (source_id ~ '^[A-Za-z0-9._:-]{1,80}$'),
  source_revision text not null check (source_revision ~ '^[A-Za-z0-9._:-]{1,80}$'),
  release_sha256 text not null check (release_sha256 ~ '^[0-9a-f]{64}$'),
  locator text not null check (locator in ('meaning','example','pronunciation','partOfSpeech')),
  payload_sha256 text not null check (payload_sha256 ~ '^[0-9a-f]{64}$'),
  excerpt_sha256 text not null check (excerpt_sha256 ~ '^[0-9a-f]{64}$'),
  review_status text not null default 'pending' check (review_status in ('pending','approved','rejected')),
  rights_status text not null default 'pending' check (rights_status in ('pending','allowed','denied')),
  rights_scope text not null check (rights_scope = 'shared_learning_extract_v1'),
  active boolean not null default false,
  withdrawn boolean not null default false,
  source_url text not null check (length(source_url)<=512 and source_url ~ '^https://[A-Za-z0-9.-]+(/|$)' and
    lower(split_part(split_part(source_url,'/',3),'.',1)) <> '' and
    lower(rtrim(split_part(source_url,'/',3),'.')) !~ '(^|\.)theieltsdictionary\.com$'),
  license_url text not null check (length(license_url)<=512 and license_url ~ '^https://[A-Za-z0-9.-]+(/|$)'),
  license_id text not null check (length(license_id)<=80 and btrim(license_id)<>''),
  attribution text not null check (length(attribution)<=300 and btrim(attribution)<>''),
  rights_reference text not null check (length(rights_reference)<=300 and btrim(rights_reference)<>''),
  review_reference text not null check (length(review_reference)<=300 and btrim(review_reference)<>''),
  check (not active or (review_status='approved' and rights_status='allowed' and not withdrawn))
);
-- Multiple historical revisions may remain; at most one active field per word.
create unique index approved_chunks_active_field
  on studydeck_shared_rag.approved_chunks(vocabulary_id,locator) where active;
alter table studydeck_shared_rag.approved_chunks enable row level security;
alter table studydeck_shared_rag.approved_chunks force row level security;
revoke all on studydeck_shared_rag.approved_chunks from public, anon, authenticated;
grant select on studydeck_shared_rag.approved_chunks to authenticated;
grant select, insert, update, delete on studydeck_shared_rag.approved_chunks to service_role;
create policy current_shared_grants on studydeck_shared_rag.approved_chunks
for select to authenticated using (
  (select studydeck_shared_rag.has_active_qa())
  and active and not withdrawn and review_status='approved' and rights_status='allowed'
);
-- All references below must be public-safe attribution/opaque approval IDs,
-- never private documents, contact details, credentials or actual rights files.
create function studydeck_shared_rag.binding(m studydeck_shared_rag.approved_chunks)
returns jsonb language sql immutable security invoker set search_path='' as $$
  select jsonb_build_object('namespace',m.namespace,'courseId',m.course_id,
    'lessonId',m.lesson_id,'vocabularyId',m.vocabulary_id,'sourceId',m.source_id,
    'sourceRevision',m.source_revision,'releaseSha256',m.release_sha256,
    'chunkId',m.chunk_id,'locator',m.locator,'payloadSha256',m.payload_sha256,
    'excerptSha256',m.excerpt_sha256)
$$;
create function public.shared_rag_manifest_v1()
returns jsonb language sql stable security invoker set search_path='' as $$
  select coalesce(jsonb_agg(studydeck_shared_rag.binding(m) || jsonb_build_object(
    'reviewStatus',m.review_status,'rightsStatus',m.rights_status,'rightsScope',m.rights_scope,
    'active',m.active,'withdrawn',m.withdrawn,'sourceUrl',m.source_url,'licenseId',m.license_id,
    'licenseUrl',m.license_url,'attribution',m.attribution,'rightsReference',m.rights_reference,
    'reviewReference',m.review_reference) order by m.chunk_id),'[]'::jsonb)
  from (select chunk_id from studydeck_shared_rag.approved_chunks order by chunk_id limit 33) ids
  join studydeck_shared_rag.approved_chunks m using(chunk_id)
  where (select studydeck_shared_rag.has_active_qa())
$$;
-- Compact canonical JSON-array serialization identical to JSON.stringify for
-- PostgreSQL UTF-8 text/null. No normalization or trimming of source bytes.
create function studydeck_shared_rag.payload_sha(parts text[])
returns text language sql immutable security invoker set search_path='' as $$
  select encode(sha256(convert_to('['||string_agg(coalesce(to_json(part)::text,'null'),',' order by ord)||']','UTF8')),'hex')
  from unnest(parts) with ordinality as p(part,ord)
$$;
create function public.shared_rag_read_exact_v1(p_bindings jsonb)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare result jsonb;
begin
  if not studydeck_shared_rag.has_active_qa()
    or jsonb_typeof(p_bindings) is distinct from 'array' then return '[]'::jsonb; end if;
  if jsonb_array_length(p_bindings) not between 1 and 32
    or octet_length(p_bindings::text)>50000 then return '[]'::jsonb; end if;
  if (select count(distinct value->>'chunkId') from jsonb_array_elements(p_bindings)) <>
    jsonb_array_length(p_bindings) then return '[]'::jsonb; end if;
  -- No SQL, table name, user question or arbitrary lookup filter is accepted.
  -- Use the exact primary key (validated UUID form) and whole binding equality.
  with requested as (
    select value as binding, case when value->>'chunkId' ~
      '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      then (value->>'chunkId')::uuid end as chunk_id
    from jsonb_array_elements(p_bindings)
  ), exact as (
    select m.*, v.term,v.meaning,v.example,v.pronunciation,v.part_of_speech
    from requested r join studydeck_shared_rag.approved_chunks m on m.chunk_id=r.chunk_id
      and studydeck_shared_rag.binding(m)=r.binding
    join public.courses c on c.id=m.course_id and c.topic=m.namespace and c.review_status='approved'
    join public.lessons l on l.id=m.lesson_id and l.course_id=c.id and l.review_status='approved'
    join public.vocabulary v on v.id=m.vocabulary_id and v.lesson_id=l.id
      and v.review_status='approved' and v.type='word' and v.source='system'
    where m.active and not m.withdrawn and m.review_status='approved' and m.rights_status='allowed'
      and c.description::jsonb->>'format'='studydeck.catalog.release.v1'
      and c.description::jsonb->>'state'='ready'
      and c.description::jsonb->>'source_sha256'=m.release_sha256
      -- Raw lessons.content is deliberately column-restricted (assessment
      -- keys). Never read it here. Curator must verify original source binding
      -- in the grant evidence; current row/parent FKs and digest pin identity.
      and studydeck_shared_rag.payload_sha(array[
        'studydeck.shared.vocabulary.v1',m.namespace,m.course_id::text,m.lesson_id::text,
        m.vocabulary_id::text,m.source_id,m.source_revision,m.release_sha256,
        v.term,v.meaning,v.example,v.pronunciation,v.part_of_speech])=m.payload_sha256
      and encode(sha256(convert_to(case m.locator when 'meaning' then v.meaning
        when 'example' then v.example when 'pronunciation' then v.pronunciation
        when 'partOfSpeech' then v.part_of_speech end,'UTF8')),'hex')=m.excerpt_sha256
      and length(v.term) between 1 and 120 and btrim(v.term)<>''
      and length(v.meaning) between 1 and 1000 and btrim(v.meaning)<>''
      and (v.example is null or (length(v.example) between 1 and 1000 and btrim(v.example)<>''))
      and (v.pronunciation is null or length(v.pronunciation) between 1 and 200)
      and (v.part_of_speech is null or length(v.part_of_speech) between 1 and 100)
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'namespace',e.namespace,'courseId',e.course_id,'lessonId',e.lesson_id,
    'vocabularyId',e.vocabulary_id,'sourceId',e.source_id,'sourceRevision',e.source_revision,
    'releaseSha256',e.release_sha256,'chunkId',e.chunk_id,'term',e.term,'meaning',e.meaning,
    'example',e.example,'pronunciation',e.pronunciation,'partOfSpeech',e.part_of_speech,
    'courseReviewStatus','approved','lessonReviewStatus','approved','vocabularyReviewStatus','approved',
    'releaseState','ready','active',true,'withdrawn',false,'checkedForRequest',true,'accessAllowed',true)
    order by e.chunk_id),'[]'::jsonb) into result from exact e;
  if jsonb_array_length(result)<>jsonb_array_length(p_bindings) then return '[]'::jsonb; end if;
  return result;
exception when others then
  -- Invalid/malformed source metadata cannot disclose raw payload or errors.
  return '[]'::jsonb;
end $$;
revoke all on function studydeck_shared_rag.binding(studydeck_shared_rag.approved_chunks),
  studydeck_shared_rag.payload_sha(text[]) from public, anon, authenticated;
grant execute on function studydeck_shared_rag.binding(studydeck_shared_rag.approved_chunks),
  studydeck_shared_rag.payload_sha(text[]) to authenticated,service_role;
revoke all on function public.shared_rag_manifest_v1(),public.shared_rag_read_exact_v1(jsonb) from public,anon,authenticated;
grant execute on function public.shared_rag_manifest_v1(),public.shared_rag_read_exact_v1(jsonb) to authenticated;
commit;
