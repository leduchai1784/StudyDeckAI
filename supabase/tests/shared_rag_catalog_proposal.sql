begin;
insert into auth.users(id,email) values
 ('a1000000-0000-4000-8000-000000000001','rag-one@example.test'),
 ('a1000000-0000-4000-8000-000000000002','rag-two@example.test');
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000001","email":"rag-one@example.test"}',true);
select public.accept_learner_consent('a1000000-0000-4000-8000-000000000001',1,1,'over16_or_guardian_consent');
reset role;
do $$ begin
 if (select count(*) from studydeck_shared_rag.qa_audience)<>0 then raise exception 'No QA audience seed permitted'; end if;
 if has_table_privilege('authenticated','studydeck_shared_rag.qa_audience','INSERT,UPDATE,DELETE') or has_table_privilege('anon','studydeck_shared_rag.qa_audience','SELECT') then raise exception 'QA audience privilege widened'; end if;
 if (select count(*) from studydeck_shared_rag.approved_chunks)<>0 then raise exception 'No rights seed permitted'; end if;
 if has_function_privilege('anon','public.shared_rag_manifest_v1()','execute') or
 has_function_privilege('anon','public.shared_rag_read_exact_v1(jsonb)','execute') or
 has_table_privilege('authenticated','studydeck_shared_rag.approved_chunks','INSERT,UPDATE,DELETE') then raise exception 'Unauthorized privilege'; end if;
 if has_column_privilege('authenticated','public.lessons','content','select') then raise exception 'Raw lesson ACL unexpectedly widened'; end if;
 if exists(select 1 from pg_proc where oid in ('public.shared_rag_manifest_v1()'::regprocedure,'public.shared_rag_read_exact_v1(jsonb)'::regprocedure) and prosecdef) then raise exception 'Must be invoker'; end if;
end $$;
insert into public.courses(id,title,topic,description,review_status)
values('a2000000-0000-4000-8000-000000000001','Synthetic','studydeck.catalog.v1.cefr',
 '{"format":"studydeck.catalog.release.v1","state":"ready","source_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}','approved');
insert into public.lessons(id,course_id,title,content,review_status)
values('a3000000-0000-4000-8000-000000000001','a2000000-0000-4000-8000-000000000001','Fixture',
 '{"format":"studydeck.catalog.lesson.v1","kind":"vocabulary_topic","vocabulary_bindings":[{"original_id":1,"vocabulary_id":"a4000000-0000-4000-8000-000000000001"}],"payload":{"correct_answer":"MUST_NOT_LEAK"}}','approved');
insert into public.vocabulary(id,lesson_id,term,meaning,example,pronunciation,part_of_speech,review_status)
values('a4000000-0000-4000-8000-000000000001','a3000000-0000-4000-8000-000000000001','fixture','nghĩa "thử"',E'One\nline',null,'noun','approved');
insert into studydeck_shared_rag.approved_chunks(
 chunk_id,namespace,course_id,lesson_id,vocabulary_id,source_id,source_revision,release_sha256,
 locator,payload_sha256,excerpt_sha256,review_status,rights_status,rights_scope,active,source_url,
 license_url,license_id,attribution,rights_reference,review_reference)
values('a5000000-0000-4000-8000-000000000001','studydeck.catalog.v1.cefr',
 'a2000000-0000-4000-8000-000000000001','a3000000-0000-4000-8000-000000000001',
 'a4000000-0000-4000-8000-000000000001','test-only','rev1',repeat('a',64),'meaning',
 encode(sha256(convert_to($canonical$["studydeck.shared.vocabulary.v1","studydeck.catalog.v1.cefr","a2000000-0000-4000-8000-000000000001","a3000000-0000-4000-8000-000000000001","a4000000-0000-4000-8000-000000000001","test-only","rev1","aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","fixture","nghĩa \"thử\"","One\nline",null,"noun"]$canonical$,'UTF8')),'hex'),
 encode(sha256(convert_to('nghĩa "thử"','UTF8')),'hex'),
 'approved','allowed','shared_learning_extract_v1',true,'https://example.test/source','https://example.test/license','FAKE_TEST_ONLY','Fixture author','fixture-right','fixture-review');
set local role authenticated;
do $$ begin
 if public.shared_rag_manifest_v1()<>'[]'::jsonb or (select count(*) from studydeck_shared_rag.approved_chunks)<>0 then
   raise exception 'Consented caller bypassed empty QA audience';
 end if;
end $$;
reset role;
insert into studydeck_shared_rag.qa_audience(user_id,issued_at,expires_at)
values('a1000000-0000-4000-8000-000000000001',statement_timestamp()-interval '1 hour',statement_timestamp()+interval '1 hour');
set local role authenticated;
do $$ declare m jsonb;b jsonb;r jsonb;
begin
 m:=public.shared_rag_manifest_v1();
 if jsonb_array_length(m)<>1 then raise exception 'Expected approved manifest'; end if;
 b:=(m->0)-array['reviewStatus','rightsStatus','rightsScope','active','withdrawn','sourceUrl','licenseId','licenseUrl','attribution','rightsReference','reviewReference'];
 r:=public.shared_rag_read_exact_v1(jsonb_build_array(b));
 if jsonb_array_length(r)<>1 or r->0->>'meaning'<>'nghĩa "thử"' or r::text like '%MUST_NOT_LEAK%' then raise exception 'Valid exact row missing or unsafe'; end if;
 if public.shared_rag_read_exact_v1(jsonb_build_array(b||'{"locator":"example"}'::jsonb))<>'[]'::jsonb
 or public.shared_rag_read_exact_v1(jsonb_build_array(b||'{"unexpected":"x"}'::jsonb))<>'[]'::jsonb
 or public.shared_rag_read_exact_v1(jsonb_build_array(b,b))<>'[]'::jsonb
 or public.shared_rag_read_exact_v1(jsonb_build_array('{"chunkId":"invalid"}'::jsonb))<>'[]'::jsonb
 or public.shared_rag_read_exact_v1('{}')<>'[]'::jsonb then raise exception 'Forged binding accepted'; end if;
 perform set_config('rag.fixture.binding',jsonb_build_array(b)::text,true);
end $$;
select set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000002","email":"rag-two@example.test"}',true);
do $$ begin if public.shared_rag_manifest_v1()<>'[]'::jsonb or public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb or (select count(*) from studydeck_shared_rag.approved_chunks)<>0 then raise exception 'No-consent caller can read'; end if; end $$;
select public.accept_learner_consent('a1000000-0000-4000-8000-000000000002',1,1,'over16_or_guardian_consent');
do $$ begin if public.shared_rag_manifest_v1()<>'[]'::jsonb or public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb or (select count(*) from studydeck_shared_rag.approved_chunks)<>0 or (select count(*) from studydeck_shared_rag.qa_audience)<>0 then raise exception 'Consented nonpilot caller can read'; end if; end $$;
select set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000001","email":"rag-one@example.test"}',true);
reset role;
update studydeck_shared_rag.qa_audience set issued_at=statement_timestamp()-interval '2 hours',expires_at=statement_timestamp()-interval '1 hour';
set local role authenticated;
do $$ begin if public.shared_rag_manifest_v1()<>'[]'::jsonb or public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb or (select count(*) from studydeck_shared_rag.approved_chunks)<>0 or (select count(*) from studydeck_shared_rag.qa_audience)<>0 then raise exception 'Expired QA escaped'; end if; end $$;
reset role;
delete from studydeck_shared_rag.qa_audience;
set local role authenticated;
do $$ begin if public.shared_rag_manifest_v1()<>'[]'::jsonb or public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb then raise exception 'Revoked QA escaped'; end if; end $$;
reset role;
insert into studydeck_shared_rag.qa_audience(user_id,issued_at,expires_at)
values('a1000000-0000-4000-8000-000000000001',statement_timestamp()-interval '1 hour',statement_timestamp()+interval '1 hour');
update public.lessons set review_status='pending' where id='a3000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb  then raise exception 'Pending parent escaped'; end if; end $$;
reset role;
update public.lessons set review_status='approved' where id='a3000000-0000-4000-8000-000000000001';
update public.vocabulary set example='changed unquoted field' where id='a4000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb  then raise exception 'Payload drift escaped'; end if; end $$;
reset role;
update public.vocabulary set example=E'One\nline' where id='a4000000-0000-4000-8000-000000000001';
update public.courses set description=(description::jsonb||'{"state":"loading"}'::jsonb)::text where id='a2000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb  then raise exception 'Nonready release escaped'; end if; end $$;
reset role;
update public.courses set description=(description::jsonb||'{"state":"ready"}'::jsonb)::text where id='a2000000-0000-4000-8000-000000000001';
update public.courses set review_status='pending' where id='a2000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb then raise exception 'Pending course escaped'; end if; end $$;
reset role;
update public.courses set review_status='approved' where id='a2000000-0000-4000-8000-000000000001';
update public.vocabulary set review_status='pending' where id='a4000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb then raise exception 'Pending vocabulary escaped'; end if; end $$;
reset role;
update public.vocabulary set review_status='approved' where id='a4000000-0000-4000-8000-000000000001';
update public.vocabulary set source='ai_generated' where id='a4000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb then raise exception 'Non-system vocabulary escaped'; end if; end $$;
reset role;
update public.vocabulary set source='system' where id='a4000000-0000-4000-8000-000000000001';
update public.courses set description=(description::jsonb||jsonb_build_object('source_sha256',repeat('b',64)))::text where id='a2000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb then raise exception 'Release hash drift escaped'; end if; end $$;
reset role;
update public.courses set description=(description::jsonb||jsonb_build_object('source_sha256',repeat('a',64)))::text where id='a2000000-0000-4000-8000-000000000001';
update public.learner_onboarding set terms_version=0 where user_id='a1000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb then raise exception 'Consent revoked escaped'; end if; end $$;
reset role;
update public.learner_onboarding set terms_version=1 where user_id='a1000000-0000-4000-8000-000000000001';
update studydeck_shared_rag.approved_chunks set active=false,rights_status='denied' where chunk_id='a5000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb then raise exception 'Rights denied escaped'; end if; end $$;
reset role;
update studydeck_shared_rag.approved_chunks set rights_status='allowed',active=true where chunk_id='a5000000-0000-4000-8000-000000000001';
update studydeck_shared_rag.approved_chunks set active=false,withdrawn=true where chunk_id='a5000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.binding')::jsonb)<>'[]'::jsonb or public.shared_rag_manifest_v1()<>'[]'::jsonb then raise exception 'Revocation escaped'; end if; end $$;
reset role;

-- Isolated synthetic IDs, exact one reviewed English example. Other mock fields
-- and pending parent catalog must not become reachable via this grant.
insert into public.courses(id,title,topic,description,review_status)
values('a2000000-0000-4000-8000-000000000002','Single field fixture','studydeck.catalog.v1.ielts_open',
 '{"format":"studydeck.catalog.release.v1","state":"ready","source_sha256":"4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb"}','pending');
insert into public.lessons(id,course_id,title,content,review_status)
values('a3000000-0000-4000-8000-000000000002','a2000000-0000-4000-8000-000000000002','Single field fixture',
 '{"format":"studydeck.catalog.lesson.v1","kind":"vocabulary_topic","external_id":"IELTS_OPEN_EDUCATION","source_file":"assets/data/ielts_open_topics.json","vocabulary_bindings":[{"original_id":57431460993,"vocabulary_id":"a4000000-0000-4000-8000-000000000002"}],"payload":{"words":[{"id":57431460993,"title":"multiply","source_id":"word_atlas_cc_by_4","source_entry_id":"multiply","source_sense_index":0,"source_example_index":0,"example":"Multiply the price by three to find the total."}],"correct_answer":"MUST_NOT_LEAK"}}','pending');
insert into public.vocabulary(id,lesson_id,term,meaning,example,pronunciation,part_of_speech,review_status)
values('a4000000-0000-4000-8000-000000000002','a3000000-0000-4000-8000-000000000002','multiply',
 'PRIVATE_FIXTURE_MEANING','Multiply the price by three to find the total.','PRIVATE_FIXTURE_IPA','PRIVATE_FIXTURE_POS','pending');
insert into studydeck_shared_rag.approved_chunks(
 chunk_id,namespace,course_id,lesson_id,vocabulary_id,source_id,source_revision,release_sha256,locator,
 payload_sha256,excerpt_sha256,review_status,rights_status,rights_scope,active,source_url,license_url,license_id,attribution,rights_reference,review_reference)
values('a5000000-0000-4000-8000-000000000002','studydeck.catalog.v1.ielts_open','a2000000-0000-4000-8000-000000000002',
 'a3000000-0000-4000-8000-000000000002','a4000000-0000-4000-8000-000000000002','word_atlas_cc_by_4',
 'c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5',
 '4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb','example',
 studydeck_shared_rag.payload_sha(array['studydeck.shared.vocabulary.extract.v1','studydeck.catalog.v1.ielts_open',
 'a2000000-0000-4000-8000-000000000002','a3000000-0000-4000-8000-000000000002','a4000000-0000-4000-8000-000000000002',
 'word_atlas_cc_by_4','c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5','4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb',
 'multiply','example','Multiply the price by three to find the total.']),
 '0f7ce1f1633fcc16410814a78ea13e9e00455e0f3fe89b7404a59818ece2c1ad',
 'approved','allowed','shared_learning_single_field_v1',true,'https://github.com/designfuchen/word-atlas',
 'https://creativecommons.org/licenses/by/4.0/','CC-BY-4.0','Word Atlas contributors — CC BY 4.0; English example unchanged, selected ex[0].','fixture-right-only','fixture-review-only');
set local role authenticated;
do $$ declare m jsonb;b jsonb;r jsonb;
begin
 if exists(select 1 from public.courses where id='a2000000-0000-4000-8000-000000000002')
 or exists(select 1 from public.vocabulary where id='a4000000-0000-4000-8000-000000000002') then raise exception 'Pending catalog ACL widened'; end if;
 m:=public.shared_rag_manifest_v1();
 if jsonb_array_length(m)<>1 or m->0->>'rightsScope'<>'shared_learning_single_field_v1' then raise exception 'Single field manifest missing'; end if;
 b:=(m->0)-array['reviewStatus','rightsStatus','rightsScope','active','withdrawn','sourceUrl','licenseId','licenseUrl','attribution','rightsReference','reviewReference'];
 r:=public.shared_rag_read_exact_v1(jsonb_build_array(b));
 if jsonb_array_length(r)<>1 or r->0->>'excerpt'<>'Multiply the price by three to find the total.'
 or r->0->>'fieldReviewStatus'<>'approved' or r->0 ?| array['courseReviewStatus','lessonReviewStatus','vocabularyReviewStatus','meaning','example','pronunciation','partOfSpeech']
 or r::text like '%PRIVATE_FIXTURE%' or r::text like '%MUST_NOT_LEAK%' then raise exception 'Single field missing or leaked parent/other data'; end if;
 if public.shared_rag_read_exact_v1(jsonb_build_array(b||'{"locator":"meaning"}'::jsonb))<>'[]'::jsonb
 or studydeck_shared_rag.read_single_exact(jsonb_build_array(b||'{"locator":"pronunciation"}'::jsonb))<>'[]'::jsonb then raise exception 'Forged single binding accepted'; end if;
 perform set_config('rag.fixture.single_binding',jsonb_build_array(b)::text,true);
end $$;
select set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000002","email":"rag-two@example.test"}',true);
do $$ begin if public.shared_rag_manifest_v1()<>'[]'::jsonb
 or public.shared_rag_read_exact_v1(current_setting('rag.fixture.single_binding')::jsonb)<>'[]'::jsonb
 or studydeck_shared_rag.read_single_exact(current_setting('rag.fixture.single_binding')::jsonb)<>'[]'::jsonb then raise exception 'Nonpilot definer bypass'; end if; end $$;
select set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000001","email":"rag-one@example.test"}',true);
reset role;
update studydeck_shared_rag.qa_audience set issued_at=statement_timestamp()-interval '2 hours',expires_at=statement_timestamp()-interval '1 hour';
set local role authenticated;
do $$ begin if studydeck_shared_rag.read_single_exact(current_setting('rag.fixture.single_binding')::jsonb)<>'[]'::jsonb then raise exception 'Expired definer bypass'; end if; end $$;
reset role;
update studydeck_shared_rag.qa_audience set issued_at=statement_timestamp()-interval '1 hour',expires_at=statement_timestamp()+interval '1 hour';
update public.vocabulary set example='altered' where id='a4000000-0000-4000-8000-000000000002';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.single_binding')::jsonb)<>'[]'::jsonb then raise exception 'Single excerpt drift escaped'; end if; end $$;
reset role;
update public.vocabulary set example='Multiply the price by three to find the total.' where id='a4000000-0000-4000-8000-000000000002';
-- Git LF digest is known content but not the reviewed live CRLF release.
update public.courses set description=(description::jsonb||jsonb_build_object('source_sha256','43716dba9626efca0c103a5d41344324bbce2d2df9270b52f50829938b1484f1'))::text
 where id='a2000000-0000-4000-8000-000000000002';
set local role authenticated;
do $$ begin if public.shared_rag_read_exact_v1(current_setting('rag.fixture.single_binding')::jsonb)<>'[]'::jsonb then raise exception 'Unapproved LF publication escaped'; end if; end $$;
reset role;
update public.courses set description=(description::jsonb||jsonb_build_object('source_sha256','4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb'))::text
 where id='a2000000-0000-4000-8000-000000000002';
update public.courses set review_status='rejected' where id='a2000000-0000-4000-8000-000000000002';
set local role authenticated;
do $$ begin if studydeck_shared_rag.read_single_exact(current_setting('rag.fixture.single_binding')::jsonb)<>'[]'::jsonb then raise exception 'Rejected parent escaped'; end if; end $$;
reset role;
update public.courses set review_status='pending' where id='a2000000-0000-4000-8000-000000000002';
update public.learner_onboarding set terms_version=0 where user_id='a1000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin if studydeck_shared_rag.read_single_exact(current_setting('rag.fixture.single_binding')::jsonb)<>'[]'::jsonb then raise exception 'Revoked consent definer bypass'; end if; end $$;
reset role;
update public.learner_onboarding set terms_version=1 where user_id='a1000000-0000-4000-8000-000000000001';
update studydeck_shared_rag.approved_chunks set active=false where chunk_id='a5000000-0000-4000-8000-000000000002';
set local role authenticated;
do $$ begin if studydeck_shared_rag.read_single_exact(current_setting('rag.fixture.single_binding')::jsonb)<>'[]'::jsonb then raise exception 'Revoked single grant escaped'; end if; end $$;
reset role;

rollback;
