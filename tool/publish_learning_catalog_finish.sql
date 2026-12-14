-- Explicitly authorized catalog DML only. No schema, auth, RLS or learner writes.
begin;
do $finish$
declare ns text; expected int; cid uuid; item record;
begin
  foreach ns in array array['cefr','ielts_legacy','ielts_open','grammar'] loop
    perform pg_advisory_xact_lock(hashtext('studydeck.catalog.v1.' || ns));
    expected := case ns when 'cefr' then 6 when 'ielts_legacy' then 15 when 'ielts_open' then 19 else 31 end;
    if (select count(*) from public.courses where topic='studydeck.catalog.v1.' || ns) <> 1 then
      raise exception 'Missing or ambiguous course %',ns; end if;
    select id into cid from public.courses where topic='studydeck.catalog.v1.' || ns for update;
    if (select count(*) from public.lessons where course_id=cid) <> expected then
      raise exception 'Incomplete lesson inventory %',ns; end if;
    for item in select id,content::jsonb doc from public.lessons where course_id=cid loop
      if item.doc->>'format' <> 'studydeck.catalog.lesson.v1' then
        raise exception 'Unexpected contract'; end if;
      if ns <> 'grammar' and (
        select count(*) from jsonb_array_elements(item.doc->'vocabulary_bindings') b
        join public.vocabulary v on v.id=(b->>'vocabulary_id')::uuid
          and v.lesson_id=item.id
        join jsonb_array_elements(item.doc->'payload'->'words') w
          on w->'id'=b->'original_id' and v.term=w->>'title' and v.meaning=w->>'viword'
      ) <> jsonb_array_length(item.doc->'payload'->'words') then
        raise exception 'Invalid vocabulary identity/content mapping'; end if;
    end loop;
  end loop;
  if (select count(*) from public.vocabulary v join public.lessons l on l.id=v.lesson_id
      join public.courses c on c.id=l.course_id where c.topic in
      ('studydeck.catalog.v1.cefr','studydeck.catalog.v1.ielts_legacy','studydeck.catalog.v1.ielts_open')) <> 860 then
    raise exception 'Vocabulary inventory mismatch'; end if;
  foreach ns in array array['cefr','ielts_legacy','ielts_open','grammar'] loop
    expected := case ns when 'cefr' then 6 when 'ielts_legacy' then 15 when 'ielts_open' then 19 else 31 end;
    update public.courses set description=(description::jsonb ||
      jsonb_build_object('state','ready','lesson_count',expected))::text
      where topic='studydeck.catalog.v1.' || ns;
  end loop;
end $finish$;
commit;
