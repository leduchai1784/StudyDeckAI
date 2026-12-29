begin;
-- Isolated fixtures only; no actual public rights, identities or gate seed.
insert into auth.users(id,email) values
 ('a1000000-0000-4000-8000-000000000001','public-fixture-one@example.test'),
 ('a1000000-0000-4000-8000-000000000002','public-fixture-two@example.test');
insert into auth.sessions(id,user_id) values
 ('a6000000-0000-4000-8000-000000000001','a1000000-0000-4000-8000-000000000001'),
 ('a6000000-0000-4000-8000-000000000002','a1000000-0000-4000-8000-000000000002');
do $$ begin
 if (select count(*) from studydeck_shared_rag.public_examples)<>0 or (select count(*) from studydeck_shared_rag.public_examples_gate)<>0
  or has_table_privilege('authenticated','studydeck_shared_rag.public_examples','select,insert,update,delete')
  or has_table_privilege('authenticated','studydeck_shared_rag.public_examples_gate','select,insert,update,delete')
  or has_function_privilege('anon','public.shared_rag_public_examples_manifest_v2()','execute')
  or has_function_privilege('anon','public.shared_rag_public_examples_read_v2(jsonb)','execute')
  or has_function_privilege('authenticated','studydeck_shared_rag.public_examples_allowed()','execute')
  or has_column_privilege('authenticated','public.lessons','content','select')
 then raise exception 'Unseeded gate/ACL boundary violated'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000001","session_id":"a6000000-0000-4000-8000-000000000001","role":"authenticated","email":"public-fixture-one@example.test"}',true);
select public.accept_learner_consent('a1000000-0000-4000-8000-000000000001',1,1,'over16_or_guardian_consent');
reset role;
insert into public.courses(id,title,topic,description,review_status)
 values('a2000000-0000-4000-8000-000000000002','Synthetic','studydeck.catalog.v1.ielts_open',
 '{"format":"studydeck.catalog.release.v1","state":"ready","source_sha256":"4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb"}','pending');
insert into public.lessons(id,course_id,title,content,review_status)
 values('a3000000-0000-4000-8000-000000000002','a2000000-0000-4000-8000-000000000002','Synthetic',
 '{"format":"studydeck.catalog.lesson.v1","kind":"vocabulary_topic","external_id":"FIXTURE","source_file":"assets/data/ielts_open_topics.json","vocabulary_bindings":[{"original_id":11,"vocabulary_id":"a4000000-0000-4000-8000-000000000002"}],"payload":{"words":[{"id":11,"title":"fixture","source_id":"word_atlas_cc_by_4","source_entry_id":"fixture","source_sense_index":1,"source_example_index":2,"example":"A synthetic example."}],"other":"PRIVATE_SENTINEL"}}','pending');
insert into public.vocabulary(id,lesson_id,term,meaning,example,pronunciation,part_of_speech,review_status,type,source)
 values('a4000000-0000-4000-8000-000000000002','a3000000-0000-4000-8000-000000000002','fixture','PRIVATE_SENTINEL','A synthetic example.',null,'noun','pending','word','system');
insert into studydeck_shared_rag.public_examples(chunk_id,slot,namespace,course_id,lesson_id,vocabulary_id,original_id,source_entry_id,source_sense_index,source_example_index,
 source_id,source_revision,release_sha256,locator,payload_sha256,excerpt_sha256,review_status,rights_status,rights_scope,active,source_url,license_url,license_id,attribution,rights_reference,review_reference)
values('a5000000-0000-4000-8000-000000000003',1,'studydeck.catalog.v1.ielts_open','a2000000-0000-4000-8000-000000000002',
 'a3000000-0000-4000-8000-000000000002','a4000000-0000-4000-8000-000000000002',11,'fixture',1,2,
 'word_atlas_cc_by_4','c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5','4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb','example',
 studydeck_shared_rag.payload_sha(array['studydeck.shared.vocabulary.extract.v1','studydeck.catalog.v1.ielts_open','a2000000-0000-4000-8000-000000000002',
 'a3000000-0000-4000-8000-000000000002','a4000000-0000-4000-8000-000000000002','word_atlas_cc_by_4','c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5',
 '4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb','fixture','example','A synthetic example.']),
 encode(sha256(convert_to('A synthetic example.','UTF8')),'hex'),'approved','allowed','shared_learning_public_examples_v2',true,
 'https://github.com/designfuchen/word-atlas','https://creativecommons.org/licenses/by/4.0/','CC-BY-4.0',
 'Word Atlas contributors — CC BY 4.0; English example unchanged.','synthetic-right-only','synthetic-review-only');

do $$ begin
 if exists(select 1 from studydeck_shared_rag.public_examples_rate)
 or has_table_privilege('authenticated','studydeck_shared_rag.public_examples_rate','select,insert,update,delete')
 or has_function_privilege('authenticated','studydeck_shared_rag.public_examples_try_admit()','execute')
 or has_function_privilege('authenticated','studydeck_shared_rag.public_examples_manifest_unmetered_v2()','execute')
 or has_function_privilege('authenticated','studydeck_shared_rag.public_examples_read_unmetered_v2(jsonb)','execute')
 or has_function_privilege('authenticated','studydeck_shared_rag.purge_public_examples_rate()','execute')
 then raise exception 'Rate counter seeded or private bypass exposed'; end if;
end $$;
set local role authenticated;
do $$ begin if public.shared_rag_public_examples_manifest_v2()<>'[]'::jsonb then raise exception 'Gate off escaped'; end if; end $$;
reset role;
do $$ begin if exists(select 1 from studydeck_shared_rag.public_examples_rate) then raise exception 'Closed gate charged'; end if; end $$;
insert into studydeck_shared_rag.public_examples_gate(singleton,enabled) values(true,true);
set local role authenticated;
do $$ declare m jsonb;b jsonb;r jsonb;
begin
 m:=public.shared_rag_public_examples_manifest_v2();
 if jsonb_array_length(m)<>1 then raise exception 'Ordinary consented learner denied'; end if;
 b:=(m->0)-array['reviewStatus','rightsStatus','rightsScope','active','withdrawn','sourceUrl','licenseId','licenseUrl','attribution','rightsReference','reviewReference'];
 r:=public.shared_rag_public_examples_read_v2(jsonb_build_array(b));
 if jsonb_array_length(r)<>1 or r->0->>'excerpt'<>'A synthetic example.' then raise exception 'Metered exact read failed'; end if;
end $$;
reset role;
do $$ begin if (select calls from studydeck_shared_rag.public_examples_rate where user_id='a1000000-0000-4000-8000-000000000001')<>2 then raise exception 'Both RPCs must charge'; end if; end $$;
update studydeck_shared_rag.public_examples_rate set calls=59,window_start=date_trunc('minute',clock_timestamp());
set local role authenticated;
do $$ begin
 -- Malformed but authorized direct RPC still spends one bounded unit, no raw input stored.
 if public.shared_rag_public_examples_read_v2('[]')<>'[]' then raise exception 'Malformed reference accepted'; end if;
 begin
  perform public.shared_rag_public_examples_manifest_v2();
  raise exception 'Cap bypass via other endpoint';
 exception when sqlstate 'PT429' then null;
 end;
 begin
  perform public.shared_rag_public_examples_read_v2('[]');
  raise exception 'Read cap bypassed';
 exception when sqlstate 'PT429' then null;
 end;
end $$;
reset role;
do $$ begin if (select calls from studydeck_shared_rag.public_examples_rate where user_id='a1000000-0000-4000-8000-000000000001')<>60 then raise exception 'Cap accounting drift'; end if; end $$;
-- Simulate elapsed minute and stale fixture account, not a production rollover.
update studydeck_shared_rag.public_examples_rate set window_start=clock_timestamp()-interval '2 minutes';
insert into studydeck_shared_rag.public_examples_rate(user_id,window_start,calls)
 values('a1000000-0000-4000-8000-000000000002',clock_timestamp()-interval '25 hours',1);
set local role authenticated;
do $$ begin if jsonb_array_length(public.shared_rag_public_examples_manifest_v2())<>1 then raise exception 'Fresh minute denied'; end if; end $$;
reset role;
do $$ begin
 if (select calls from studydeck_shared_rag.public_examples_rate where user_id='a1000000-0000-4000-8000-000000000001')<>1
 or exists(select 1 from studydeck_shared_rag.public_examples_rate where user_id='a1000000-0000-4000-8000-000000000002')
 then raise exception 'Rollover or retention cleanup failed'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000002","session_id":"a6000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
do $$ begin if public.shared_rag_public_examples_manifest_v2()<>'[]'::jsonb then raise exception 'No consent escaped'; end if; end $$;
reset role;
do $$ begin if exists(select 1 from studydeck_shared_rag.public_examples_rate where user_id='a1000000-0000-4000-8000-000000000002') then raise exception 'No-consent charged'; end if; end $$;
rollback;
