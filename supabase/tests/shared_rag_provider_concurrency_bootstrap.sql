-- Synthetic dependency contracts only: this harness exercises the exact
-- production proposal's locking/CAS/budget with two independent PG sessions.
-- Real catalog/RLS semantics are tested separately by the full PGlite fixture.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin;
create schema auth;
create table auth.users(id uuid primary key);
create table auth.sessions(id uuid primary key,user_id uuid not null references auth.users);
create function auth.jwt() returns jsonb language sql stable as $$select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb$$;
create function auth.uid() returns uuid language sql stable as $$select (auth.jwt()->>'sub')::uuid$$;
create function public.has_current_learner_consent() returns boolean language sql stable as $$select auth.uid()='a1000000-0000-4000-8000-000000000001'::uuid$$;
create table public.courses(id uuid primary key);
create table public.lessons(id uuid primary key);
create table public.vocabulary(id uuid primary key);
create schema studydeck_shared_rag;
create table studydeck_shared_rag.qa_audience(user_id uuid primary key,issued_at timestamptz not null,expires_at timestamptz not null);
create table studydeck_shared_rag.approved_chunks(
 chunk_id uuid primary key,course_id uuid,lesson_id uuid,vocabulary_id uuid,source_id text,source_revision text,
 payload_sha256 text,excerpt_sha256 text,rights_scope text,locator text,active boolean,withdrawn boolean);
create function studydeck_shared_rag.has_active_qa() returns boolean language sql stable as $$
 select public.has_current_learner_consent() and exists(select 1 from studydeck_shared_rag.qa_audience
 where user_id=auth.uid() and issued_at<=statement_timestamp() and expires_at>statement_timestamp())$$;
create function studydeck_shared_rag.binding(m studydeck_shared_rag.approved_chunks) returns jsonb language sql immutable as $$
 select jsonb_build_object('chunkId',m.chunk_id,'sourceId',m.source_id,'sourceRevision',m.source_revision,
 'payloadSha256',m.payload_sha256,'excerptSha256',m.excerpt_sha256)$$;
create function public.shared_rag_read_exact_v1(p_bindings jsonb) returns jsonb language sql stable as $$
 select coalesce(jsonb_agg(jsonb_build_object('locator',locator)),'[]'::jsonb) from studydeck_shared_rag.approved_chunks m
 where studydeck_shared_rag.has_active_qa() and active and not withdrawn and jsonb_build_array(studydeck_shared_rag.binding(m))=p_bindings$$;
insert into auth.users values('a1000000-0000-4000-8000-000000000001');
insert into auth.sessions values('a6000000-0000-4000-8000-000000000001','a1000000-0000-4000-8000-000000000001');
insert into studydeck_shared_rag.qa_audience values('a1000000-0000-4000-8000-000000000001',clock_timestamp()-interval '1 hour',clock_timestamp()+interval '1 hour');
insert into public.courses values('a2000000-0000-4000-8000-000000000002');
insert into public.lessons values('a3000000-0000-4000-8000-000000000002');
insert into public.vocabulary values('a4000000-0000-4000-8000-000000000002');
insert into studydeck_shared_rag.approved_chunks values('a5000000-0000-4000-8000-000000000002',
 'a2000000-0000-4000-8000-000000000002','a3000000-0000-4000-8000-000000000002','a4000000-0000-4000-8000-000000000002',
 'word_atlas_cc_by_4','c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5',repeat('a',64),
 '0f7ce1f1633fcc16410814a78ea13e9e00455e0f3fe89b7404a59818ece2c1ad','shared_learning_single_field_v1','example',true,false);
