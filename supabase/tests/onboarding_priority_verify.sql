select
  (select count(*)=7 from unnest(array['vocabulary','grammar','listening','speaking','reading','writing','no_preference']) p
    where studydeck_private.valid_onboarding(jsonb_build_object('goal','Original goal','level','Original level','time',U&'15 ph\00fat/ng\00e0y','practice_priority',p),15)) seven_codes_valid,
  not studydeck_private.valid_onboarding(jsonb_build_object('goal','goal','level','level','time',U&'15 ph\00fat/ng\00e0y','practice_priority','TikTok'),15) invalid_code_rejected,
  not studydeck_private.valid_onboarding(jsonb_build_object('goal','goal','level','level','time',U&'60 ph\00fat/ng\00e0y','practice_priority','reading'),60) sixty_rejected,
  studydeck_private.valid_onboarding(jsonb_build_object('goal','old','level','old','time',U&'15 ph\00fat/ng\00e0y','referral','TikTok'),15) legacy_referral_valid,
  not has_function_privilege('anon','public.complete_learner_onboarding_priority(uuid,text,jsonb,integer,boolean,text)','execute') anon_denied,
  has_function_privilege('authenticated','public.complete_learner_onboarding_priority(uuid,text,jsonb,integer,boolean,text)','execute') authenticated_granted,
  (select relrowsecurity from pg_class where oid='public.learner_onboarding'::regclass) rls_enabled,
  (select count(*)=1 from supabase_migrations.schema_migrations where version='20261215142040') migration_recorded;
