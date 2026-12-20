-- QA catalog for an opt-in client build; no data, enablement or membership.
begin;

create function public.list_reading_qa_assessments(
  p_offset integer default 0, p_limit integer default 20
) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if p_offset is null or p_limit is null or p_offset<0 or p_offset>10000
    or p_limit not between 1 and 50 then
    raise exception 'Invalid page' using errcode='22023';
  end if;
  if auth.uid() is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
    or not public.has_current_learner_consent() then
    return '[]'::jsonb;
  end if;
  return (
    select coalesce(jsonb_agg(to_jsonb(x) order by x.id),'[]'::jsonb)
    from (
      select t.id,t.title,t.total_questions
      from studydeck_private.reading_qa_members m
      join studydeck_private.reading_qa_tests q on q.test_id=m.test_id
      join public.reading_tests t on t.id=q.test_id and t.review_status='approved'
      join studydeck_private.reading_scoring_tests s on s.test_id=t.id and s.enabled
      where m.learner_id=auth.uid() and t.total_questions>0
      order by t.id offset p_offset limit p_limit
    ) x
  );
end $$;

revoke all on function public.list_reading_qa_assessments(integer,integer)
  from public,anon,authenticated;
grant execute on function public.list_reading_qa_assessments(integer,integer)
  to authenticated;

commit;
