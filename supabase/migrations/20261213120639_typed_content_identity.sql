-- Phase 3.6 draft: typed bridge only, not an importer or a production apply.
begin;
create table studydeck_private.content_identity (
  namespace text not null check(namespace ~ '^[a-z0-9][a-z0-9._-]{0,63}$'),
  entity_type text not null check(entity_type in ('course','lesson','vocabulary','eduword')),
  external_id text not null check(external_id ~ '^[a-z0-9][a-z0-9._:-]{0,127}$'),
  course_id uuid references public.courses(id) on delete restrict,
  lesson_id uuid references public.lessons(id) on delete restrict,
  vocabulary_id uuid references public.vocabulary(id) on delete restrict,
  eduword_id integer references public.eduwords(id) on delete restrict,
  content_version text not null check(content_version ~ '^[0-9]+[.][0-9]+[.][0-9]+$'),
  content_hash text not null check(content_hash ~ '^[0-9a-f]{64}$'),
  primary key(namespace,entity_type,external_id),
  unique(namespace,course_id),unique(namespace,lesson_id),
  unique(namespace,vocabulary_id),unique(namespace,eduword_id),
  check(num_nonnulls(course_id,lesson_id,vocabulary_id,eduword_id)=1),
  check(case entity_type when 'course' then course_id is not null
    when 'lesson' then lesson_id is not null when 'vocabulary' then vocabulary_id is not null
    when 'eduword' then eduword_id is not null else false end)
);
-- Namespace-leading unique indexes do not cover target-only FK checks.
create index content_identity_course_fk on studydeck_private.content_identity(course_id) where course_id is not null;
create index content_identity_lesson_fk on studydeck_private.content_identity(lesson_id) where lesson_id is not null;
create index content_identity_vocab_fk on studydeck_private.content_identity(vocabulary_id) where vocabulary_id is not null;
create index content_identity_eduword_fk on studydeck_private.content_identity(eduword_id) where eduword_id is not null;
alter table studydeck_private.content_identity enable row level security;
revoke all on studydeck_private.content_identity from public,anon,authenticated;
grant select,insert,update on studydeck_private.content_identity to service_role;

create function studydeck_private.protect_content_identity() returns trigger
language plpgsql set search_path='' as $$
begin
  if row(new.namespace,new.entity_type,new.external_id,new.course_id,new.lesson_id,new.vocabulary_id,new.eduword_id)
    is distinct from row(old.namespace,old.entity_type,old.external_id,old.course_id,old.lesson_id,old.vocabulary_id,old.eduword_id)
    or (new.content_version=old.content_version and new.content_hash<>old.content_hash)
    or string_to_array(new.content_version,'.')::integer[]<string_to_array(old.content_version,'.')::integer[] then
    raise exception 'Identity or revision conflict' using errcode='23505'; end if;
  return new;
end $$;
revoke all on function studydeck_private.protect_content_identity() from public,anon,authenticated;
create trigger content_identity_immutable before update on studydeck_private.content_identity
  for each row execute function studydeck_private.protect_content_identity();

create function studydeck_private.bind_content_identity(
  p_namespace text,p_entity text,p_external text,p_version text,p_hash text,
  p_course uuid default null,p_lesson uuid default null,p_vocabulary uuid default null,p_eduword integer default null
) returns studydeck_private.content_identity language plpgsql set search_path='' as $$
declare existing studydeck_private.content_identity%rowtype;
begin
  insert into studydeck_private.content_identity(namespace,entity_type,external_id,content_version,content_hash,
    course_id,lesson_id,vocabulary_id,eduword_id)
  values(p_namespace,p_entity,p_external,p_version,p_hash,p_course,p_lesson,p_vocabulary,p_eduword)
  on conflict(namespace,entity_type,external_id) do nothing;
  select * into existing from studydeck_private.content_identity
    where namespace=p_namespace and entity_type=p_entity and external_id=p_external for update;
  if row(existing.course_id,existing.lesson_id,existing.vocabulary_id,existing.eduword_id)
    is distinct from row(p_course,p_lesson,p_vocabulary,p_eduword) then
    raise exception 'Identity target conflict' using errcode='23505'; end if;
  update studydeck_private.content_identity set content_version=p_version,content_hash=p_hash
    where namespace=p_namespace and entity_type=p_entity and external_id=p_external returning * into existing;
  return existing;
end $$;
revoke all on function studydeck_private.bind_content_identity(text,text,text,text,text,uuid,uuid,uuid,integer)
  from public,anon,authenticated;
grant execute on function studydeck_private.bind_content_identity(text,text,text,text,text,uuid,uuid,uuid,integer)
  to service_role;
commit;
