-- Owner approved bounded Cloud grammar repair in chat on 2026-12-15.
-- Single project: sxrbxlsuuqidjrpgzxwb. No content/user writes or RLS changes.
-- Deliberately CREATE (not REPLACE): fail atomically if an API already exists.
begin;
create schema if not exists studydeck_private;

create function studydeck_private.grammar_public_json(p jsonb) returns jsonb
language plpgsql immutable set search_path='' as $$
declare result jsonb; item record;
begin
  if jsonb_typeof(p)='object' then
    result:='{}';
    for item in select * from jsonb_each(p) loop
      if lower(regexp_replace(item.key,'[^a-zA-Z0-9]','','g')) not in
        ('correctindex','correctanswer','correctanswers','answer','answerkey','acceptedanswers',
         'alternativeanswers','iscorrect','explanation','answerexplanation','transcript',
         'fulltranscript','transcriptevidence','targettext','targetword','rubric','scoringrules') then
        result:=result||jsonb_build_object(item.key,studydeck_private.grammar_public_json(item.value));
      end if;
    end loop;
    return result;
  elsif jsonb_typeof(p)='array' then
    select coalesce(jsonb_agg(studydeck_private.grammar_public_json(value) order by ord),'[]')
      into result from jsonb_array_elements(p) with ordinality x(value,ord);
    return result;
  end if;
  return p;
end $$;
revoke all on function studydeck_private.grammar_public_json(jsonb) from public,anon,authenticated;

-- Public owner-published catalog only. This privileged reader has no dynamic SQL
-- and cannot read another course, user records, or unpublished release content.
create function studydeck_private.read_grammar_catalog(p_course_id uuid,p_offset integer,p_limit integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare release jsonb; rows jsonb;
begin
  if p_course_id is null or p_offset is null or p_limit is null or p_offset<0 or p_offset>10000
    or p_limit<1 or p_limit>50 then raise exception 'Invalid page' using errcode='22023'; end if;
  select c.description::jsonb into release from public.courses c
    where c.id=p_course_id and c.topic='studydeck.catalog.v1.grammar'
    and coalesce(to_jsonb(c)->>'review_status','pending') in ('approved','pending');
  if release is null or release->>'format' is distinct from 'studydeck.catalog.release.v1'
    or release->>'state' is distinct from 'ready'
    or release->>'source_sha256' is distinct from '5d30e555af7044bf4bab32ccdf08f19cfe2eda762961081a28bc119003aa7821'
    or release->>'authorization' is distinct from 'Owner explicitly confirms ownership and requests upload in chat on 2026-12-14'
    then return '[]'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'order_index',x.order_index,
    'content',studydeck_private.grammar_public_json(x.content::jsonb)::text)
    order by x.order_index,x.id),'[]') into rows
    from (select l.id,l.order_index,l.content from public.lessons l
      where l.course_id=p_course_id
      and coalesce(to_jsonb(l)->>'review_status','pending') in ('approved','pending')
      and (l.content::jsonb)->>'format'='studydeck.catalog.lesson.v1'
      and (l.content::jsonb)->>'kind'='grammar_lesson'
      order by l.order_index,l.id offset p_offset limit p_limit) x;
  return rows;
end $$;
revoke all on function studydeck_private.read_grammar_catalog(uuid,integer,integer) from public,anon,authenticated;
grant usage on schema studydeck_private to anon,authenticated;
grant execute on function studydeck_private.read_grammar_catalog(uuid,integer,integer) to anon,authenticated;

create function public.get_catalog_lessons(p_course_id uuid,p_offset integer default 0,p_limit integer default 10)
returns jsonb language sql security invoker set search_path='' as $$
  select studydeck_private.read_grammar_catalog(p_course_id,p_offset,p_limit);
$$;
revoke all on function public.get_catalog_lessons(uuid,integer,integer) from public,anon,authenticated;
grant execute on function public.get_catalog_lessons(uuid,integer,integer) to anon,authenticated;
notify pgrst,'reload schema';
commit;
