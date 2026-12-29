begin;
insert into auth.users(id,email) values
 ('a1000000-0000-4000-8000-000000000001','provider-one@example.test'),
 ('a1000000-0000-4000-8000-000000000002','provider-two@example.test');
insert into auth.sessions(id,user_id) values
 ('a6000000-0000-4000-8000-000000000001','a1000000-0000-4000-8000-000000000001'),
 ('a6000000-0000-4000-8000-000000000002','a1000000-0000-4000-8000-000000000002'),
 ('a6000000-0000-4000-8000-000000000003','a1000000-0000-4000-8000-000000000001');
do $$ begin
 if (select count(*) from studydeck_shared_rag.provider_grant)<>0 or (select count(*) from studydeck_shared_rag.provider_consent)<>0
  or (select count(*) from studydeck_shared_rag.provider_ticket)<>0 then raise exception 'No real grant/consent/ticket seed'; end if;
 if has_table_privilege('authenticated','studydeck_shared_rag.provider_grant','select,insert,update,delete')
  or has_table_privilege('authenticated','studydeck_shared_rag.provider_ticket','select,insert,update,delete')
  or has_table_privilege('authenticated','studydeck_shared_rag.provider_consent','select,insert,update,delete')
  or has_function_privilege('anon','public.shared_rag_provider_control_v1(text,jsonb)','execute')
  or has_function_privilege('authenticated','studydeck_shared_rag.provider_current_reference()','execute')
  or has_column_privilege('authenticated','public.lessons','content','select') then raise exception 'Provider grants/ACL widened'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000001","session_id":"a6000000-0000-4000-8000-000000000001","email":"provider-one@example.test"}',true);
select public.accept_learner_consent('a1000000-0000-4000-8000-000000000001',1,1,'over16_or_guardian_consent');
reset role;
insert into studydeck_shared_rag.qa_audience(user_id,issued_at,expires_at) values
 ('a1000000-0000-4000-8000-000000000001',clock_timestamp()-interval '1 hour',clock_timestamp()+interval '1 hour');
set local role authenticated;
do $$ begin
 if public.shared_rag_provider_control_v1('preflight_authorized','{}') is distinct from '{"authorized":true}'::jsonb
   or public.shared_rag_provider_control_v1('preflight_authorized','{"query":"PRIVATE"}') is not null
   or public.shared_rag_provider_control_v1('prepare','{}') is not null then raise exception 'Source-free permit requires QA/session only'; end if;
end $$;
reset role;
do $$ begin if (select count(*) from studydeck_shared_rag.provider_grant)<>0
 or (select count(*) from studydeck_shared_rag.provider_consent)<>0 or (select count(*) from studydeck_shared_rag.provider_ticket)<>0
 then raise exception 'Metadata permit created source grant, consent or ticket'; end if; end $$;
update studydeck_shared_rag.qa_audience set issued_at=clock_timestamp()-interval '2 hours',expires_at=clock_timestamp()-interval '1 hour';
set local role authenticated;
do $$ begin if public.shared_rag_provider_control_v1('preflight_authorized','{}') is not null then raise exception 'Expired metadata audience escaped'; end if; end $$;
reset role;
update studydeck_shared_rag.qa_audience set issued_at=clock_timestamp()-interval '1 hour',expires_at=clock_timestamp()+interval '1 hour';

insert into public.courses(id,title,topic,description,review_status)
 values('a2000000-0000-4000-8000-000000000002','Synthetic','studydeck.catalog.v1.ielts_open',
 '{"format":"studydeck.catalog.release.v1","state":"ready","source_sha256":"4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb"}','pending');
insert into public.lessons(id,course_id,title,content,review_status)
 values('a3000000-0000-4000-8000-000000000002','a2000000-0000-4000-8000-000000000002','Synthetic',
 '{"format":"studydeck.catalog.lesson.v1","kind":"vocabulary_topic","external_id":"IELTS_OPEN_EDUCATION","source_file":"assets/data/ielts_open_topics.json","vocabulary_bindings":[{"original_id":57431460993,"vocabulary_id":"a4000000-0000-4000-8000-000000000002"}],"payload":{"words":[{"id":57431460993,"title":"multiply","source_id":"word_atlas_cc_by_4","source_entry_id":"multiply","source_sense_index":0,"source_example_index":0,"example":"Multiply the price by three to find the total."}]}}','pending');
insert into public.vocabulary(id,lesson_id,term,meaning,example,pronunciation,part_of_speech,review_status,type,source)
 values('a4000000-0000-4000-8000-000000000002','a3000000-0000-4000-8000-000000000002','multiply','SYNTHETIC_PRIVATE_MEANING','Multiply the price by three to find the total.',null,'verb','pending','word','system');
insert into studydeck_shared_rag.approved_chunks(chunk_id,namespace,course_id,lesson_id,vocabulary_id,source_id,source_revision,release_sha256,locator,payload_sha256,excerpt_sha256,
 review_status,rights_status,rights_scope,active,source_url,license_url,license_id,attribution,rights_reference,review_reference)
values('a5000000-0000-4000-8000-000000000002','studydeck.catalog.v1.ielts_open','a2000000-0000-4000-8000-000000000002',
 'a3000000-0000-4000-8000-000000000002','a4000000-0000-4000-8000-000000000002','word_atlas_cc_by_4',
 'c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5','4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb','example',
 studydeck_shared_rag.payload_sha(array['studydeck.shared.vocabulary.extract.v1','studydeck.catalog.v1.ielts_open',
 'a2000000-0000-4000-8000-000000000002','a3000000-0000-4000-8000-000000000002','a4000000-0000-4000-8000-000000000002',
 'word_atlas_cc_by_4','c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5','4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb','multiply','example','Multiply the price by three to find the total.']),
 '0f7ce1f1633fcc16410814a78ea13e9e00455e0f3fe89b7404a59818ece2c1ad','approved','allowed','shared_learning_single_field_v1',true,
 'https://github.com/designfuchen/word-atlas','https://creativecommons.org/licenses/by/4.0/','CC-BY-4.0',
 'Word Atlas contributors — CC BY 4.0; English example unchanged, selected ex[0].','fixture-display','fixture-review');
set local role authenticated;
do $$ begin
 if public.shared_rag_provider_control_v1('availability','{}') is distinct from '{"available":false}'::jsonb
  or public.shared_rag_provider_control_v1('accept_consent','{"policyVersion":"shared-deepseek-v2"}') is not null
  or public.shared_rag_provider_control_v1('prepare','{}') is not null then raise exception 'Display grant alone admitted provider'; end if;
end $$;
reset role;
-- Historical model and disclosure-v1 grant must fail at the exact SQL constraints.
do $$ begin
  begin
    insert into studydeck_shared_rag.provider_grant(chunk_id,source_id,source_revision,payload_sha256,excerpt_sha256,model,rights_scope,rights_reference,rights_revision,active)
    select chunk_id,source_id,source_revision,payload_sha256,excerpt_sha256,'DeepSeek-V4.1-Flash-1017','shared_catalog_deepseek_extract_v2','fixture-old','fixture-old',true
    from studydeck_shared_rag.approved_chunks where source_id='word_atlas_cc_by_4';
    raise exception 'Old model accepted';
  exception when check_violation then null; end;
  begin
    insert into studydeck_shared_rag.provider_grant(chunk_id,source_id,source_revision,payload_sha256,excerpt_sha256,model,rights_scope,rights_reference,rights_revision,active)
    select chunk_id,source_id,source_revision,payload_sha256,excerpt_sha256,'deepseek-flash','shared_catalog_deepseek_extract_v1','fixture-old','fixture-old',true
    from studydeck_shared_rag.approved_chunks where source_id='word_atlas_cc_by_4';
    raise exception 'Old scope accepted';
  exception when check_violation then null; end;
end $$;
insert into studydeck_shared_rag.provider_grant(chunk_id,source_id,source_revision,payload_sha256,excerpt_sha256,model,rights_scope,rights_reference,rights_revision,active)
select chunk_id,source_id,source_revision,payload_sha256,excerpt_sha256,'deepseek-flash','shared_catalog_deepseek_extract_v2','fixture-provider','fixture-revision',true
 from studydeck_shared_rag.approved_chunks where chunk_id='a5000000-0000-4000-8000-000000000002';
select set_config('provider.fixture.ref',(select jsonb_build_array(jsonb_build_object('chunkId',chunk_id,'sourceId',source_id,'sourceRevision',source_revision,'payloadSha256',payload_sha256,'excerptSha256',excerpt_sha256))::text from studydeck_shared_rag.provider_grant),true);
set local role authenticated;
do $$ declare p jsonb;t jsonb;b jsonb;r jsonb;
begin
 if public.shared_rag_provider_control_v1('availability','{}') is distinct from '{"available":true}'::jsonb
  or public.shared_rag_provider_control_v1('prepare','{}') is not null then raise exception 'Availability/consent distinction wrong'; end if;
 if public.shared_rag_provider_control_v1('accept_consent','{"policyVersion":"wrong"}') is not null
  or public.shared_rag_provider_control_v1('accept_consent','{"policyVersion":"shared-deepseek-v1"}') is not null
  or public.shared_rag_provider_control_v1('accept_consent','{"policyVersion":"shared-deepseek-v2"}')->>'consented'<>'true' then raise exception 'Explicit consent wrong'; end if;
 p:=public.shared_rag_provider_control_v1('proof',jsonb_build_object('references',current_setting('provider.fixture.ref')::jsonb));
 if p is null or p->>'consentCurrent'<>'true' or p::text like '%SYNTHETIC_PRIVATE_MEANING%' or p::text like '%a6000000-0000-4000-8000-000000000001%' then raise exception 'Provider proof unsafe or missing'; end if;
 if public.shared_rag_provider_control_v1('proof','{"references":[{"chunkId":"bad"}]}') is not null then raise exception 'Forged proof'; end if;
 t:=public.shared_rag_provider_control_v1('prepare','{}');
 if t is null or public.shared_rag_provider_control_v1('claim',jsonb_build_object('invocationId',t->>'invocationId')) is distinct from t
   or public.shared_rag_provider_control_v1('claim',jsonb_build_object('invocationId',t->>'invocationId')) is not null then raise exception 'Ticket or replay invalid'; end if;
 b:=t||jsonb_build_object('authorization',p,'bindingSha256',repeat('f',64));
 if public.shared_rag_provider_control_v1('reserve',jsonb_build_object('binding',b||'{"expiresAtMs":0}'::jsonb)) is not null then raise exception 'Forged expiry'; end if;
 r:=public.shared_rag_provider_control_v1('reserve',jsonb_build_object('binding',b));
 if r is null or r->>'state'<>'reserved' then raise exception 'Reserve failed'; end if;
 if public.shared_rag_provider_control_v1('reserve',jsonb_build_object('binding',b)) is not null then raise exception 'Replay reserve'; end if;
 r:=public.shared_rag_provider_control_v1('consume',jsonb_build_object('binding',b,'reservationId',t->>'invocationId'));
 if r is null or r->>'state'<>'consumed' then raise exception 'Consume failed'; end if;
 if public.shared_rag_provider_control_v1('consume',jsonb_build_object('binding',b,'reservationId',t->>'invocationId')) is not null then raise exception 'Double charge'; end if;
 r:=public.shared_rag_provider_control_v1('settle',jsonb_build_object('binding',b,'reservationId',t->>'invocationId','observedSelection',false));
 if r is null or r->>'state'<>'settled' then raise exception 'Settlement failed'; end if;
 perform set_config('provider.fixture.ticket',t::text,true);
end $$;
-- Cross-session JWT and cross-account replay cannot gain current provider proof.
select set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000001","session_id":"a6000000-0000-4000-8000-000000000003","email":"provider-one@example.test"}',true);
do $$ begin if public.shared_rag_provider_control_v1('proof',jsonb_build_object('references',current_setting('provider.fixture.ref')::jsonb)) is not null
 or public.shared_rag_provider_control_v1('prepare','{}') is not null then raise exception 'Session bleed'; end if; end $$;
select set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000002","session_id":"a6000000-0000-4000-8000-000000000002","email":"provider-two@example.test"}',true);
do $$ begin if public.shared_rag_provider_control_v1('preflight_authorized','{}') is not null or public.shared_rag_provider_control_v1('prepare','{}') is not null or public.shared_rag_provider_control_v1('claim',jsonb_build_object('invocationId',current_setting('provider.fixture.ticket')::jsonb->>'invocationId')) is not null then raise exception 'Cross owner'; end if; end $$;
select set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000001","session_id":"a6000000-0000-4000-8000-000000000001","email":"provider-one@example.test"}',true);
do $$ declare p jsonb;t jsonb;b jsonb;
begin
 t:=public.shared_rag_provider_control_v1('prepare','{}');
 p:=public.shared_rag_provider_control_v1('proof',jsonb_build_object('references',current_setting('provider.fixture.ref')::jsonb));
 perform public.shared_rag_provider_control_v1('claim',jsonb_build_object('invocationId',t->>'invocationId'));
 b:=t||jsonb_build_object('authorization',p,'bindingSha256',repeat('e',64));
 perform public.shared_rag_provider_control_v1('reserve',jsonb_build_object('binding',b));
 if public.shared_rag_provider_control_v1('revoke_consent','{"policyVersion":"shared-deepseek-v2"}')->>'consented'<>'false'
  or public.shared_rag_provider_control_v1('consume',jsonb_build_object('binding',b,'reservationId',t->>'invocationId')) is not null
  or public.shared_rag_provider_control_v1('accept_consent','{"policyVersion":"shared-deepseek-v2"}')->>'consented'<>'true'
  or public.shared_rag_provider_control_v1('consume',jsonb_build_object('binding',b,'reservationId',t->>'invocationId')) is not null then raise exception 'Revoke/reaccept epoch escaped'; end if;
end $$;
reset role;
update studydeck_shared_rag.provider_grant set active=false;
set local role authenticated;
do $$ begin if public.shared_rag_provider_control_v1('proof',jsonb_build_object('references',current_setting('provider.fixture.ref')::jsonb)) is not null then raise exception 'Withdrawn external grant'; end if; end $$;
reset role;
update studydeck_shared_rag.provider_grant set active=true;
update public.vocabulary set example='Changed' where id='a4000000-0000-4000-8000-000000000002';
set local role authenticated;
do $$ begin if public.shared_rag_provider_control_v1('availability','{}') is distinct from '{"available":false}'::jsonb then raise exception 'Source hash drift escaped'; end if; end $$;
reset role;
update public.vocabulary set example='Multiply the price by three to find the total.' where id='a4000000-0000-4000-8000-000000000002';
-- Nine additional charges exhaust ten, including the earlier settled failure.
set local role authenticated;
do $$ declare p jsonb;t jsonb;b jsonb;r jsonb;
begin
 for i in 1..9 loop
  t:=public.shared_rag_provider_control_v1('prepare','{}');
  p:=public.shared_rag_provider_control_v1('proof',jsonb_build_object('references',current_setting('provider.fixture.ref')::jsonb));
  perform public.shared_rag_provider_control_v1('claim',jsonb_build_object('invocationId',t->>'invocationId'));
  b:=t||jsonb_build_object('authorization',p,'bindingSha256',repeat('a',64));
  perform public.shared_rag_provider_control_v1('reserve',jsonb_build_object('binding',b));
  r:=public.shared_rag_provider_control_v1('consume',jsonb_build_object('binding',b,'reservationId',t->>'invocationId'));
  if r is null or r->>'state'<>'consumed' then raise exception 'Budget charge % failed',i; end if;
 end loop;
 if public.shared_rag_provider_control_v1('prepare','{}') is not null then raise exception 'Quota bypass'; end if;
end $$;
reset role;
do $$ begin if (select count(*) from studydeck_shared_rag.provider_ticket where consumed_at is not null)<>10 then raise exception 'Charge accounting wrong'; end if; end $$;
delete from auth.sessions where id='a6000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if public.shared_rag_provider_control_v1('availability','{}') is not null or public.shared_rag_provider_control_v1('preflight_authorized','{}') is not null then raise exception 'Revoked session escaped'; end if; end $$;
reset role;
rollback;
