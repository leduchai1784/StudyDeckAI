-- Draft operator proposal. Depends on exact v1 provider proposal. Do not run
-- until verified callable metadata, independent approval and exact CI.
-- With any historical provider row, stop completely; requires separate reviewed
-- preserving migration. This proposal never deletes historical receipts.
begin;
lock table studydeck_shared_rag.provider_grant, studydeck_shared_rag.provider_consent,
  studydeck_shared_rag.provider_ticket in access exclusive mode;
do $$
begin
  if not exists(select 1 from pg_roles where rolname=current_user and (rolbypassrls or rolsuper)) then
    raise exception 'Provider v2 requires verified migration operator';
  end if;
  if exists(select 1 from studydeck_shared_rag.provider_grant)
    or exists(select 1 from studydeck_shared_rag.provider_consent)
    or exists(select 1 from studydeck_shared_rag.provider_ticket) then
    raise exception 'Provider v2 requires empty v1 provider state; preserve historical records';
  end if;
  if not exists(select 1 from pg_constraint where conrelid='studydeck_shared_rag.provider_grant'::regclass
      and conname='provider_grant_model_check' and convalidated
      and position('DeepSeek-V4.1-Flash-1017' in pg_get_constraintdef(oid))>0)
    or not exists(select 1 from pg_constraint where conrelid='studydeck_shared_rag.provider_grant'::regclass
      and conname='provider_grant_rights_scope_check' and convalidated
      and position('shared_catalog_deepseek_extract_v1' in pg_get_constraintdef(oid))>0)
    or not exists(select 1 from pg_constraint where conrelid='studydeck_shared_rag.provider_consent'::regclass
      and conname='provider_consent_policy_version_check' and convalidated
      and position('shared-deepseek-v1' in pg_get_constraintdef(oid))>0)
    or position('DeepSeek-V4.1-Flash-1017' in pg_get_functiondef('public.shared_rag_provider_control_v1(text,jsonb)'::regprocedure))=0
    or position('shared-deepseek-v1' in pg_get_functiondef('public.shared_rag_provider_control_v1(text,jsonb)'::regprocedure))=0
    or position('shared_catalog_deepseek_extract_v1' in pg_get_functiondef('public.shared_rag_provider_control_v1(text,jsonb)'::regprocedure))=0 then
    raise exception 'Provider v2 expected exact v1 constraints not found';
  end if;
end $$;
alter table studydeck_shared_rag.provider_grant
  drop constraint provider_grant_model_check,
  add constraint provider_grant_model_check check(model='deepseek-flash'),
  drop constraint provider_grant_rights_scope_check,
  add constraint provider_grant_rights_scope_check check(rights_scope='shared_catalog_deepseek_extract_v2');
alter table studydeck_shared_rag.provider_consent
  drop constraint provider_consent_policy_version_check,
  add constraint provider_consent_policy_version_check check(policy_version='shared-deepseek-v2');
-- Same function identities and unchanged privileges, RLS, source pin,
-- per-account/session checks, consent epoch, quotas and atomic ticket states.
create or replace function studydeck_shared_rag.provider_current_reference()
returns jsonb language plpgsql volatile security invoker set search_path='' as $$
declare g studydeck_shared_rag.provider_grant%rowtype;
        m studydeck_shared_rag.approved_chunks%rowtype;
        current_rows jsonb;
begin
  if not studydeck_shared_rag.has_active_qa() then return null; end if;
  select * into g from studydeck_shared_rag.provider_grant where active and model='deepseek-flash' and rights_scope='shared_catalog_deepseek_extract_v2' for share;
  if not found then return null; end if;
  select * into m from studydeck_shared_rag.approved_chunks
    where chunk_id=g.chunk_id and active and not withdrawn
    and rights_scope='shared_learning_single_field_v1' and locator='example'
    and source_id=g.source_id and source_revision=g.source_revision
    and payload_sha256=g.payload_sha256 and excerpt_sha256=g.excerpt_sha256
    for share;
  if not found then return null; end if;
  -- Serialize source drift with admission in the same DB transaction.
  perform 1 from public.courses where id=m.course_id for share;
  perform 1 from public.lessons where id=m.lesson_id for share;
  perform 1 from public.vocabulary where id=m.vocabulary_id for share;
  current_rows:=public.shared_rag_read_exact_v1(jsonb_build_array(studydeck_shared_rag.binding(m)));
  if jsonb_typeof(current_rows) is distinct from 'array' or jsonb_array_length(current_rows)<>1
    or current_rows->0->>'locator' is distinct from 'example' then return null; end if;
  return jsonb_build_object('reference',jsonb_build_object('chunkId',g.chunk_id,
    'sourceId',g.source_id,'sourceRevision',g.source_revision,'payloadSha256',g.payload_sha256,
    'excerptSha256',g.excerpt_sha256),'rightsReference',g.rights_reference,
    'rightsRevision',g.rights_revision,'allowed',true);
end $$;
revoke all on function studydeck_shared_rag.provider_current_reference() from public,anon,authenticated,service_role;

create or replace function public.shared_rag_provider_control_v1(p_operation text,p_payload jsonb default '{}'::jsonb)
returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare uid uuid:=auth.uid(); sid uuid; now_ms bigint; now_ts timestamptz;
  claim text:=auth.jwt()->>'session_id'; a studydeck_shared_rag.qa_audience%rowtype;
  c studydeck_shared_rag.provider_consent%rowtype;
  t studydeck_shared_rag.provider_ticket%rowtype;
  grant_result jsonb; proof jsonb; b jsonb; ticket uuid; ref jsonb;
  policy constant text:='shared-deepseek-v2';
  model constant text:='deepseek-flash';
  uuid_pattern constant text:='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  consented boolean:=false;
begin
  if uid is null or claim is null or claim !~ uuid_pattern or jsonb_typeof(p_payload) is distinct from 'object'
    or octet_length(p_payload::text)>10000 then return null; end if;
  sid:=claim::uuid;
  -- Require current session, not just an unexpired signed JWT from a removed session.
  perform 1 from auth.sessions where id=sid and user_id=uid for share;
  if not found then return null; end if;
  -- Exact epoch bound to this verified JWT session. Revocation is always
  -- available to the same account, even after audience expires.
  if p_operation='revoke_consent' and p_payload=jsonb_build_object('policyVersion',policy) then
    update studydeck_shared_rag.provider_consent set consented=false,epoch=gen_random_uuid(),updated_at=clock_timestamp()
      where user_id=uid;
    return jsonb_build_object('consented',false,'policyVersion',policy);
  end if;
  if p_operation='consent_status' and p_payload='{}'::jsonb then
    select * into c from studydeck_shared_rag.provider_consent where user_id=uid;
    consented:=found and c.consented and c.session_id=sid and c.policy_version=policy;
    return jsonb_build_object('consented',consented,'policyVersion',policy);
  end if;
  -- Per-account row lock serializes issuance, proof and all state transitions
  -- across concurrent Edge instances. Direct RPC calls cannot affect others.
  select * into a from studydeck_shared_rag.qa_audience where user_id=uid for update;
  now_ts:=clock_timestamp(); now_ms:=floor(extract(epoch from now_ts)*1000)::bigint;
  if not found or a.issued_at>now_ts or a.expires_at<=now_ts or not public.has_current_learner_consent()
    then return null; end if;
  -- Source-free metadata permit: current JWT session + QA + general learner
  -- consent only. No external disclosure grant, provider consent or quota
  -- allocation, and no source/corpus lookup.
  if p_operation='preflight_authorized' and p_payload='{}'::jsonb then
    return jsonb_build_object('authorized',true);
  end if;
  select * into c from studydeck_shared_rag.provider_consent where user_id=uid for update;
  consented:=found and c.consented and c.session_id=sid and c.policy_version=policy;
  if p_operation='availability' and p_payload='{}'::jsonb then
    grant_result:=studydeck_shared_rag.provider_current_reference();
    return jsonb_build_object('available',grant_result is not null);
  end if;
  if p_operation='accept_consent' and p_payload=jsonb_build_object('policyVersion',policy) then
    if studydeck_shared_rag.provider_current_reference() is null then return null; end if;
    if not consented then
      insert into studydeck_shared_rag.provider_consent(user_id,session_id,epoch,policy_version,consented)
      values(uid,sid,gen_random_uuid(),policy,true)
      on conflict(user_id) do update set session_id=excluded.session_id,epoch=excluded.epoch,
        policy_version=excluded.policy_version,consented=true,updated_at=clock_timestamp();
    end if;
    return jsonb_build_object('consented',true,'policyVersion',policy);
  end if;
  if not consented then return null; end if;
  if p_operation='prepare' and p_payload='{}'::jsonb then
    if studydeck_shared_rag.provider_current_reference() is null
      or (select count(*) from studydeck_shared_rag.provider_ticket where user_id=uid and issued_at>now_ts-interval '24 hours')>=20
      or (select count(*) from studydeck_shared_rag.provider_ticket where user_id=uid and consumed_at>now_ts-interval '24 hours')>=10
      then return null; end if;
    insert into studydeck_shared_rag.provider_ticket(invocation_id,user_id,session_id,epoch,issued_at,expires_at_ms,state)
      values(gen_random_uuid(),uid,sid,c.epoch,now_ts,least(now_ms+12000,floor(extract(epoch from a.expires_at)*1000)::bigint),'prepared')
      returning * into t;
    return jsonb_build_object('invocationId',t.invocation_id,'expiresAtMs',t.expires_at_ms);
  end if;
  if p_operation='proof' then
    if (select count(*) from jsonb_object_keys(p_payload))<>1 or jsonb_typeof(p_payload->'references') is distinct from 'array'
      or jsonb_array_length(p_payload->'references')<>1 then return null; end if;
    grant_result:=studydeck_shared_rag.provider_current_reference();
    if grant_result is null or p_payload->'references'->0 is distinct from grant_result->'reference' then return null; end if;
    return jsonb_build_object('model',model,'rightsScope','shared_catalog_deepseek_extract_v2',
      'accountEpoch',encode(sha256(convert_to(sid::text,'UTF8')),'hex'),'consentVersion',encode(sha256(convert_to(c.epoch::text,'UTF8')),'hex'),'consentCurrent',true,'grants',jsonb_build_array(grant_result));
  end if;
  if p_operation='claim' then
    if (select count(*) from jsonb_object_keys(p_payload))<>1 or coalesce(p_payload->>'invocationId','') !~ uuid_pattern then return null; end if;
    ticket:=(p_payload->>'invocationId')::uuid;
  elsif p_operation in ('reserve','consume','settle') then
    if (select count(*) from jsonb_object_keys(p_payload)) <> (case p_operation when 'reserve' then 1 when 'consume' then 2 else 3 end)
      or jsonb_typeof(p_payload->'binding') is distinct from 'object' then return null; end if;
    b:=p_payload->'binding';
    if (select count(*) from jsonb_object_keys(b))<>4 or coalesce(b->>'invocationId','') !~ uuid_pattern
      or coalesce(b->>'bindingSha256','') !~ '^[0-9a-f]{64}$' or jsonb_typeof(b->'expiresAtMs') is distinct from 'number'
      or jsonb_typeof(b->'authorization') is distinct from 'object' then return null; end if;
    ticket:=(b->>'invocationId')::uuid;
    if p_operation<>'reserve' and p_payload->>'reservationId' is distinct from ticket::text then return null; end if;
    if p_operation='settle' and jsonb_typeof(p_payload->'observedSelection') is distinct from 'boolean' then return null; end if;
  else return null; end if;
  select * into t from studydeck_shared_rag.provider_ticket where invocation_id=ticket and user_id=uid for update;
  if not found or t.session_id<>sid or t.epoch<>c.epoch or t.expires_at_ms<=now_ms then return null; end if;
  if p_operation='claim' then
    if t.state<>'prepared' then return null; end if;
    update studydeck_shared_rag.provider_ticket set state='claimed' where invocation_id=ticket;
    return jsonb_build_object('invocationId',ticket,'expiresAtMs',t.expires_at_ms);
  end if;
  if b->'expiresAtMs' is distinct from to_jsonb(t.expires_at_ms) then return null; end if;
  if p_operation='settle' then
    if t.state not in ('reserved','consumed') or t.binding_sha256 is distinct from b->>'bindingSha256'
      or t.authorization_proof is distinct from b->'authorization' or (t.state='reserved' and (p_payload->>'observedSelection')::boolean)
      then return null; end if;
    update studydeck_shared_rag.provider_ticket set state='settled',observed_selection=(p_payload->>'observedSelection')::boolean
      where invocation_id=ticket returning * into t;
  else
    grant_result:=studydeck_shared_rag.provider_current_reference();
    if grant_result is null then return null; end if;
    proof:=jsonb_build_object('model',model,'rightsScope','shared_catalog_deepseek_extract_v2',
      'accountEpoch',encode(sha256(convert_to(sid::text,'UTF8')),'hex'),'consentVersion',encode(sha256(convert_to(c.epoch::text,'UTF8')),'hex'),'consentCurrent',true,'grants',jsonb_build_array(grant_result));
    if b->'authorization' is distinct from proof then return null; end if;
    if p_operation='reserve' then
      if t.state<>'claimed' then return null; end if;
      update studydeck_shared_rag.provider_ticket set state='reserved',binding_sha256=b->>'bindingSha256',authorization_proof=proof
        where invocation_id=ticket returning * into t;
    else
      if t.state<>'reserved' or t.binding_sha256 is distinct from b->>'bindingSha256'
        or t.authorization_proof is distinct from proof
        or (select count(*) from studydeck_shared_rag.provider_ticket where user_id=uid and consumed_at>now_ts-interval '24 hours')>=10
        or t.expires_at_ms<=floor(extract(epoch from clock_timestamp())*1000)::bigint
        then return null; end if;
      update studydeck_shared_rag.provider_ticket set state='consumed',consumed_at=clock_timestamp()
        where invocation_id=ticket returning * into t;
    end if;
  end if;
  return jsonb_build_object('reservationId',ticket,'invocationId',ticket,'expiresAtMs',t.expires_at_ms,
    'bindingSha256',t.binding_sha256,'state',t.state);
exception when others then
  -- A failed transaction block rolls back its changes; no private error.
  return null;
end $$;
revoke all on function public.shared_rag_provider_control_v1(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.shared_rag_provider_control_v1(text,jsonb) to authenticated;
commit;
