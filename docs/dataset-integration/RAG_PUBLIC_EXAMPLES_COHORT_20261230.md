# Public source-only example cohort: 25 exact reviewed fields (operator candidate)

**Scope:** User approved the named 25 CC BY 4.0 English example fields at 2026-12-30 02:35:29 ICT; no paid provider or pending course publication. Approval covers this field subset only. This artifact is NOT a migration or seed; do not run until AAA has confirmed #654 exact main, schema, ACLs, and deployment. It does not open gate or activate any learner-facing runtime. No actual database insertion has occurred as of preparation.

## Evidence
- Read-only live production #654-shaped query found 380 distinct terms and original IDs, all word/course/lesson review_status=pending; no broad catalog approval inferred.
- 32 selected B1 terms had exact current ready release and unique raw source binding. Independently recomputed canonical payload and excerpt SHA in browser JS vs actual DB; 32/32 exact. Verified upstream immutable [Word Atlas commit](https://github.com/designfuchen/word-atlas/tree/707b475535483e45dacb65643fb7a13e445ac693), [index](https://github.com/designfuchen/word-atlas/blob/707b475535483e45dacb65643fb7a13e445ac693/public/atlas/index.json) blob 6d7216167313e1151db81f3f4a3f98a511a971e7 and eight selected shards: same entry IDs and exact ex[0]/ex[1] UTF-8 hashes; StudyDeck [repo asset](https://github.com/leduchai1784/StudyDeckAI/blob/e4834d688f5fc03db3683571c73b5102f103d0ad/assets/data/ielts_open_topics.json) blob 69526771722d43d2dc8c1afc054b4064bd9fc2f9 exactly matched each example and mapping, 32/32. All 25 remaining after semantic screening passed original source sense usage; this is review of example fidelity and educational language, not human expert certification or assessment quality.
- [Upstream content license](https://github.com/designfuchen/word-atlas/blob/707b475535483e45dacb65643fb7a13e445ac693/CONTENT_LICENSE.md) covers exact English examples under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) to the extent of rights the maintainers can grant. Attribution: Word Atlas contributors — CC BY 4.0; English example unchanged. Upstream discloses AI-generated content automatically checked, not individually proofread, and not official IELTS. Preserve example text unchanged and provenance and label examples as educational, not measured data or factual research claims.
- Excluded seven otherwise exact fields: benefit (noun mapping vs verb example), concentrate (attention vs resources), examination (formal exam vs inspection), schedule (noun vs verb), volunteer (noun vs verb), approximately (survey percentage phrasing), percentage (unverified observed trend wording).
- Source ID `word_atlas_cc_by_4`, revision `c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5`, release `4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb` (live CRLF), namespace `studydeck.catalog.v1.ielts_open`, course ID `b0a060a3-5f3b-430e-b32e-ff755300ad28`, locator example. All 25 distinct vocabulary and original IDs; source entry=term. Rights reference `OWNER-20261230-023529-25-EXAMPLES`, review ref `WORD-ATLAS-25-SOURCE-AUDIT-20261230` (independent source/semantic audit, not claimed human expert review).

| Slot | Term | Catalog topic | Upstream shard/offset-within-shard | Sense/example index | Original ID | SHA256 excerpt |
|---:|---|---|---|---|---:|---|
| 1 | accommodation | IELTS_OPEN_TRAVEL | 24/16 | 0/1 | 416537007566 | `2350afe64e59973b9d788a1ed8423a951abc9bcf1da3b5d1e2a97d578583e75a` |
| 2 | advertise | IELTS_OPEN_MEDIA | 20/29 | 0/1 | 873889341941 | `22f314c030fa4cc424dbd720fabbf8f46da15122fe89e002a650ff5e87315771` |
| 3 | afford | IELTS_OPEN_ECONOMY | 19/61 | 0/1 | 1011642009622 | `1c10bf6ff4d69ac22554da0d2186208b2fe6c5995fc4fe7b338630bcaa9cc502` |
| 4 | announce | IELTS_OPEN_MEDIA | 22/46 | 0/1 | 1021405005975 | `3898c9526b76ebd5dd55dd541ffc31414b549399dc52a98d3967e7a2700b892d` |
| 5 | campus | IELTS_OPEN_EDUCATION | 21/53 | 0/1 | 349933004558 | `0cefe339f5a34e00e4d41ac4b579cc54279829c9a15db61e3c4ea125b4a405f0` |
| 6 | climate | IELTS_OPEN_ENVIRONMENT | 27/22 | 0/1 | 384530808837 | `a609f480ccb271e6266ab452a45867fb35706d5dba75f5f0a75ed142a196921e` |
| 7 | confidence | IELTS_OPEN_EMOTION | 18/36 | 0/1 | 233232313370 | `c66cc571eb10c95bb9dd6f198ba5d4111929902ed89c1bef68f706c56eea473d` |
| 8 | demand | IELTS_OPEN_ECONOMY | 22/39 | 0/1 | 996810366166 | `b8a865cfcb6592c1c46ec916db620410ee35750279fb0bf96ee67c86de68e495` |
| 9 | development | IELTS_OPEN_ECONOMY | 18/50 | 0/1 | 471106224485 | `25b1fab58b85701c6950ee86881b8f1179f013ef7d70606bc5c4160f64ecf53a` |
| 10 | employment | IELTS_OPEN_WORK | 18/64 | 0/1 | 638587117926 | `0c317bc674def469c99240e1e8c109e05d27265bd51ab284c5e698682b80ee9a` |
| 11 | environmental | IELTS_OPEN_ENVIRONMENT | 18/90 | 0/1 | 587528507358 | `4b2b4777dd5e5c16f62f3830acadd1ef89750502703bbe66af258904180de823` |
| 12 | fluent | IELTS_OPEN_EDUCATION | 19/10 | 0/1 | 875403597372 | `673aca5f0693304f26d434bc78dda1b08dd6bad99c7e3e321bbabb6cba185dc6` |
| 13 | global | IELTS_OPEN_ENVIRONMENT | 26/54 | 0/1 | 763590882279 | `b3f3813f08b44c37c5551c6afa5c10dd2f903183a72b3e558a85b44db3f545de` |
| 14 | growth | IELTS_OPEN_ECONOMY | 21/24 | 0/1 | 186897347730 | `d16dc3df3afe3439b90cd138cf4d7f38124c301921073eeb1e4279952f13ba1d` |
| 15 | industry | IELTS_OPEN_ECONOMY | 19/82 | 0/1 | 330100056056 | `1e1dc6e73a0f8ba199bfaf80b561866773a792a3757be25c76b7992995b98469` |
| 16 | multiply | IELTS_OPEN_EDUCATION | 18/72 | 0/0 | 57431460993 | `0f7ce1f1633fcc16410814a78ea13e9e00455e0f3fe89b7404a59818ece2c1ad` |
| 17 | opportunity | IELTS_OPEN_EDUCATION | 19/83 | 0/1 | 246069650412 | `4eb992bce31d96a80cf5de7bc93f023a649b6374c550a5e749ff9509857cd096` |
| 18 | purpose | IELTS_OPEN_THINKING | 20/41 | 0/1 | 823392770911 | `177846b23efa86213affc8c89526810fdc7844019d8c3002d0dff6e9fbd7a841` |
| 19 | recycle | IELTS_OPEN_ENVIRONMENT | 18/74 | 0/1 | 900851058183 | `c26315dc2fba93d8f3788f52adb72c4d9edf4bed7bca57a37716f82c50d8e7fb` |
| 20 | reduce | IELTS_OPEN_ENVIRONMENT | 22/34 | 0/1 | 479106901444 | `59e339cf2e523e20b065b855ea5ae3c76bdf2dac60889bf19ec5e2500b67b92a` |
| 21 | research | IELTS_OPEN_SCIENCE | 20/88 | 0/1 | 924405373280 | `83daac6882d7d0a45ffcd930693f9c616bf3b675f77a40b675aa91a437d06764` |
| 22 | responsibility | IELTS_OPEN_SOCIETY | 18/94 | 0/1 | 818139579853 | `7991d5842ccbc867917cd5eaf1915d7013617d96078a555c3d0c84a444fd51dd` |
| 23 | solution | IELTS_OPEN_THINKING | 18/32 | 0/1 | 919330914496 | `767369863c2407b02f355b343aa35865b7c9fca65b084e79f6d0e1a407042e8f` |
| 24 | therefore | IELTS_OPEN_THINKING | 18/33 | 0/1 | 700863251464 | `f8733c243151e786fac0c01c4b97c0a4e0de35d29ed537868fb64853b290f240` |
| 25 | workplace | IELTS_OPEN_WORK | 18/62 | 0/1 | 1037809200312 | `f4594f145767cc475426279e01406cf07d66f8fc6d10fe26d93eab3522bb3621` |

## Guarded registry staging SQL (REVIEW ONLY)

The exact per-row course, lesson, vocabulary IDs and payload SHA are in the VALUES list below. It requires the registry to be empty and gate absent, exact pending/approved source joins and SHA recomputation; both new tables forced RLS, narrow authenticated RPC grants and no anon access. Only registry rows inserted; no learner/provider/QA/parent catalog changes. This performs no network/provider call. Do not run without AAA confirming #654 exact main and live empty schema; keep public gate off until approved operator readback, rate/abuse limit verification and separate actual rollout. Preexisting provider pilot disabled. Rollback only registry rows and gate as per #654 docs.

```sql
-- Operator proposal. DO NOT RUN before exact approved main + schema/ACL readback.
-- This inserts only the 25 reviewed public example fields; registry gate remains OFF.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
LOCK TABLE studydeck_shared_rag.public_examples_gate,studydeck_shared_rag.public_examples IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE public.courses,public.lessons,public.vocabulary IN SHARE MODE;
DO $guard$
DECLARE
  n integer;
  rights_ref constant text := 'OWNER-20261230-023529-25-EXAMPLES';
  review_ref constant text := 'WORD-ATLAS-25-SOURCE-AUDIT-20261230';
BEGIN
  IF current_user <> 'postgres'
    OR (SELECT count(*) FROM studydeck_shared_rag.public_examples_gate) <> 0
    OR (SELECT count(*) FROM studydeck_shared_rag.public_examples) <> 0
    OR (SELECT count(*) FROM pg_class WHERE oid IN ('studydeck_shared_rag.public_examples_gate'::regclass,'studydeck_shared_rag.public_examples'::regclass) AND relrowsecurity AND relforcerowsecurity) <> 2
    OR has_table_privilege('anon','studydeck_shared_rag.public_examples','SELECT,INSERT,UPDATE,DELETE')
    OR has_table_privilege('authenticated','studydeck_shared_rag.public_examples','SELECT,INSERT,UPDATE,DELETE')
    OR has_table_privilege('anon','studydeck_shared_rag.public_examples_gate','SELECT,INSERT,UPDATE,DELETE')
    OR has_table_privilege('authenticated','studydeck_shared_rag.public_examples_gate','SELECT,INSERT,UPDATE,DELETE')
    OR has_function_privilege('anon','public.shared_rag_public_examples_manifest_v2()','EXECUTE')
    OR has_function_privilege('anon','public.shared_rag_public_examples_read_v2(jsonb)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.shared_rag_public_examples_manifest_v2()','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.shared_rag_public_examples_read_v2(jsonb)','EXECUTE')
    OR EXISTS (SELECT 1 FROM studydeck_shared_rag.qa_audience WHERE expires_at>now())
    OR EXISTS (SELECT 1 FROM studydeck_shared_rag.approved_chunks WHERE active)
    OR EXISTS (SELECT 1 FROM studydeck_shared_rag.provider_grant WHERE active)
    OR EXISTS (SELECT 1 FROM studydeck_shared_rag.provider_consent WHERE consented)
  THEN RAISE EXCEPTION 'Unexpected registry, eligibility or ACL'; END IF;
  WITH expected(slot,term,original_id,lesson_id,vocabulary_id,example_index,payload_sha,excerpt_sha) AS (VALUES
    (1,'accommodation',416537007566::bigint,'8426e8d5-297f-4fdd-8fc9-17bd75bc4c6f'::uuid,'ad4050a9-5ea0-48e3-9642-3bd6571b7c94'::uuid,1,'aa17f068a893b856f18d7c86b8ebfdc76108db271e9f4fa72d8aa4c14f2dbc84','2350afe64e59973b9d788a1ed8423a951abc9bcf1da3b5d1e2a97d578583e75a'),
    (2,'advertise',873889341941::bigint,'56a633b5-cb86-4ed4-a4cb-6cf78fef318b'::uuid,'32bb0f8e-3b8c-40fa-9dd1-f0233b6a3653'::uuid,1,'76428450149af486d85b2c10e9e9a1287a9a5e59248292f5479e1663921269a1','22f314c030fa4cc424dbd720fabbf8f46da15122fe89e002a650ff5e87315771'),
    (3,'afford',1011642009622::bigint,'6c9ae57e-add6-4820-b500-3618796987d3'::uuid,'d8030048-2f7f-47f5-a386-53cf869745d5'::uuid,1,'d1e2ec3254b5565952ba201c22fee2527f0c5e31d1a9de832d5cf75ab7c7ce9e','1c10bf6ff4d69ac22554da0d2186208b2fe6c5995fc4fe7b338630bcaa9cc502'),
    (4,'announce',1021405005975::bigint,'56a633b5-cb86-4ed4-a4cb-6cf78fef318b'::uuid,'3652aeae-b84d-464f-a4bf-9bcf77c98c4e'::uuid,1,'de25b7cd86aca358fb129019ad4e0cc7a8a7913c0352458da26836fb41a54923','3898c9526b76ebd5dd55dd541ffc31414b549399dc52a98d3967e7a2700b892d'),
    (5,'campus',349933004558::bigint,'b5fe1663-6753-4dd4-8e3a-c5eb1d892726'::uuid,'0bf1e88d-39a9-41d6-9fb4-fc672340d252'::uuid,1,'7359ce392ee87205e012f5ed4575df90e18ade8414d9d04242850d596db48880','0cefe339f5a34e00e4d41ac4b579cc54279829c9a15db61e3c4ea125b4a405f0'),
    (6,'climate',384530808837::bigint,'ceed93f0-4d9e-4ef6-a8a6-6ec9029d79a7'::uuid,'4201e73f-d0a8-4fe3-8dcb-c690494ee0a3'::uuid,1,'d8fe81ff9a7e62a15858f400581f01cea3e3c92f72204da40d034b4430ebe8de','a609f480ccb271e6266ab452a45867fb35706d5dba75f5f0a75ed142a196921e'),
    (7,'confidence',233232313370::bigint,'eedc693f-2963-45ef-9155-bc1f837b7f77'::uuid,'c6de5cb3-fcd5-4edd-9a0b-ba596d6579f7'::uuid,1,'46acea64c7a78992f968c361211aadd03d971f0908c7d5acee2c70515bbdd4a0','c66cc571eb10c95bb9dd6f198ba5d4111929902ed89c1bef68f706c56eea473d'),
    (8,'demand',996810366166::bigint,'6c9ae57e-add6-4820-b500-3618796987d3'::uuid,'e0130f54-c250-49b4-bda5-52aaea4e1030'::uuid,1,'6d4f0f42420aaa36d92d868e43371718b71a9120ae15cc377c5520ade3520290','b8a865cfcb6592c1c46ec916db620410ee35750279fb0bf96ee67c86de68e495'),
    (9,'development',471106224485::bigint,'6c9ae57e-add6-4820-b500-3618796987d3'::uuid,'b634b23e-92e5-4dfe-9f2a-2f0ff74248e7'::uuid,1,'d604fc0404c796642d18b7257359a7f8cec6f560c0cd1d673dc77ce35f8a7452','25b1fab58b85701c6950ee86881b8f1179f013ef7d70606bc5c4160f64ecf53a'),
    (10,'employment',638587117926::bigint,'d4ab0e93-388b-4672-aa7b-2e80a46a92de'::uuid,'3bea99de-1f47-4085-8cda-de9656b03cc5'::uuid,1,'d40424df382ddef1d4a961e8034aee4c905cf200f3d425d41b95c199529a44bd','0c317bc674def469c99240e1e8c109e05d27265bd51ab284c5e698682b80ee9a'),
    (11,'environmental',587528507358::bigint,'ceed93f0-4d9e-4ef6-a8a6-6ec9029d79a7'::uuid,'a2c12e69-ec40-4564-b0de-f10325906b43'::uuid,1,'dcca22faf59214c2c0867ce032ed33fb192c149e6facaad67671490827fe9470','4b2b4777dd5e5c16f62f3830acadd1ef89750502703bbe66af258904180de823'),
    (12,'fluent',875403597372::bigint,'b5fe1663-6753-4dd4-8e3a-c5eb1d892726'::uuid,'7efc106b-09cc-4cbb-a153-0aa23b96e3e3'::uuid,1,'00ad64946a7c06db868e50e3463b8ed2793758526011f52db3b51de860404db9','673aca5f0693304f26d434bc78dda1b08dd6bad99c7e3e321bbabb6cba185dc6'),
    (13,'global',763590882279::bigint,'ceed93f0-4d9e-4ef6-a8a6-6ec9029d79a7'::uuid,'e7a9ddf2-b367-4690-8090-112971679ee5'::uuid,1,'d25dbfe3f7142e6f404672dc4972895cb6dedaa07f8a1536d015dd679a9dabbb','b3f3813f08b44c37c5551c6afa5c10dd2f903183a72b3e558a85b44db3f545de'),
    (14,'growth',186897347730::bigint,'6c9ae57e-add6-4820-b500-3618796987d3'::uuid,'b0a184ce-324f-4368-9ea9-e85db4b20b23'::uuid,1,'26e27076b883f41560190845074a7f2f7c5a83d4f2f82053469b66d24140f3b3','d16dc3df3afe3439b90cd138cf4d7f38124c301921073eeb1e4279952f13ba1d'),
    (15,'industry',330100056056::bigint,'6c9ae57e-add6-4820-b500-3618796987d3'::uuid,'17772cf3-e364-415a-9814-e9bc5ff32c64'::uuid,1,'611856e104b79ff2ac0ca878684c09b8fdbffb97b46c147fde3f40da818bfd00','1e1dc6e73a0f8ba199bfaf80b561866773a792a3757be25c76b7992995b98469'),
    (16,'multiply',57431460993::bigint,'b5fe1663-6753-4dd4-8e3a-c5eb1d892726'::uuid,'fdc4d655-a92a-48f5-ac2e-84c4907786f7'::uuid,0,'6c23d2bb228725aed739f67bf5f5ee872c511bd5704fc503dd8d17e756545755','0f7ce1f1633fcc16410814a78ea13e9e00455e0f3fe89b7404a59818ece2c1ad'),
    (17,'opportunity',246069650412::bigint,'b5fe1663-6753-4dd4-8e3a-c5eb1d892726'::uuid,'f56dec03-a57a-4cb3-bce4-fa4282e7aa3b'::uuid,1,'8d112c7f1d0afe85304f0a48a93b05049f1bf46c90ecc1b6a71d5abca4f669f5','4eb992bce31d96a80cf5de7bc93f023a649b6374c550a5e749ff9509857cd096'),
    (18,'purpose',823392770911::bigint,'232470ee-b894-45b9-8766-7e12a2df8a42'::uuid,'5455bc10-6ae1-4b54-92bf-3b0913388e27'::uuid,1,'dbea27c05c6de79a932da5d9fbef26bcb832f74bce35bc1c4beec75dce22dfe0','177846b23efa86213affc8c89526810fdc7844019d8c3002d0dff6e9fbd7a841'),
    (19,'recycle',900851058183::bigint,'ceed93f0-4d9e-4ef6-a8a6-6ec9029d79a7'::uuid,'d98d132b-c96f-428b-9499-e9943f1d9d46'::uuid,1,'2c634337f5e6bfae23bc77913143a0e0b403d3a89bf95c547195e31c0179616f','c26315dc2fba93d8f3788f52adb72c4d9edf4bed7bca57a37716f82c50d8e7fb'),
    (20,'reduce',479106901444::bigint,'ceed93f0-4d9e-4ef6-a8a6-6ec9029d79a7'::uuid,'6ca97267-92d5-4717-8756-5a48319fcec7'::uuid,1,'b27228650bd17dcad80c2f8d7477ff7d5f9b477a723e00cb66709506910973dc','59e339cf2e523e20b065b855ea5ae3c76bdf2dac60889bf19ec5e2500b67b92a'),
    (21,'research',924405373280::bigint,'d9395c01-0e02-4283-9f67-4a33415d329d'::uuid,'74e501bd-1728-49dc-a122-e4717924ed27'::uuid,1,'0d4d1e4127977b90ce8552abd6065ac418923318265aded4018a5b033dd1e660','83daac6882d7d0a45ffcd930693f9c616bf3b675f77a40b675aa91a437d06764'),
    (22,'responsibility',818139579853::bigint,'0b588d8c-0cb2-4147-bc6d-6c72fd8bab4e'::uuid,'89bcd398-2df0-4a9a-9f53-5fb135f6cb62'::uuid,1,'0c15d081655ecab87a74e629b9df5e4cb2de13b73da5a523a2958ea8adfbf13d','7991d5842ccbc867917cd5eaf1915d7013617d96078a555c3d0c84a444fd51dd'),
    (23,'solution',919330914496::bigint,'232470ee-b894-45b9-8766-7e12a2df8a42'::uuid,'53d1a64e-2eab-457e-9874-0b54e788c7ea'::uuid,1,'b67c6a19f6407fc3c48580d15c1a18aa25a1d5bd0bc4060e8fa44c6f43a78148','767369863c2407b02f355b343aa35865b7c9fca65b084e79f6d0e1a407042e8f'),
    (24,'therefore',700863251464::bigint,'232470ee-b894-45b9-8766-7e12a2df8a42'::uuid,'0b515ff1-438e-4ee0-8798-935d2cf7ca3c'::uuid,1,'b56a42523409d275ca6672f85e032e2fcff16536c55dad964dbbe5b4e0ca8551','f8733c243151e786fac0c01c4b97c0a4e0de35d29ed537868fb64853b290f240'),
    (25,'workplace',1037809200312::bigint,'d4ab0e93-388b-4672-aa7b-2e80a46a92de'::uuid,'63735de3-af7d-4837-b738-6099a063d47b'::uuid,1,'85879f78ac698640a4bea715ba44891cb4bbb7886059baa39034ac8213758a81','f4594f145767cc475426279e01406cf07d66f8fc6d10fe26d93eab3522bb3621')
  ), checked AS (
    SELECT e.*,c.id AS course_id
    FROM expected e JOIN public.courses c ON c.id='b0a060a3-5f3b-430e-b32e-ff755300ad28'::uuid AND c.topic='studydeck.catalog.v1.ielts_open'
    JOIN public.lessons l ON l.id=e.lesson_id AND l.course_id=c.id
    JOIN public.vocabulary v ON v.id=e.vocabulary_id AND v.lesson_id=l.id AND v.term=e.term
    WHERE c.review_status IN ('pending','approved') AND l.review_status IN ('pending','approved')
      AND v.review_status IN ('pending','approved') AND v.type='word' AND v.source='system'
      AND length(v.term) BETWEEN 1 AND 120 AND length(v.example) BETWEEN 1 AND 1000
      AND c.description::jsonb->>'format'='studydeck.catalog.release.v1'
      AND c.description::jsonb->>'state'='ready'
      AND c.description::jsonb->>'source_sha256'='4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb'
      AND l.content::jsonb->>'format'='studydeck.catalog.lesson.v1'
      AND l.content::jsonb->>'kind'='vocabulary_topic'
      AND l.content::jsonb->>'source_file'='assets/data/ielts_open_topics.json'
      AND (SELECT count(*) FROM jsonb_array_elements(l.content::jsonb->'vocabulary_bindings') b WHERE b->'original_id'=to_jsonb(e.original_id))=1
      AND (SELECT count(*) FROM jsonb_array_elements(l.content::jsonb->'vocabulary_bindings') b WHERE b->'original_id'=to_jsonb(e.original_id) AND b->>'vocabulary_id'=e.vocabulary_id::text)=1
      AND (SELECT count(*) FROM jsonb_array_elements(l.content::jsonb->'payload'->'words') w WHERE w->'id'=to_jsonb(e.original_id))=1
      AND (SELECT count(*) FROM jsonb_array_elements(l.content::jsonb->'payload'->'words') w
            WHERE w->'id'=to_jsonb(e.original_id) AND w->>'title'=v.term AND w->>'source_id'='word_atlas_cc_by_4'
              AND w->>'source_entry_id'=e.term AND w->'source_sense_index'=to_jsonb(0)
              AND w->'source_example_index'=to_jsonb(e.example_index) AND w->>'example'=v.example)=1
      AND encode(sha256(convert_to(v.example,'UTF8')),'hex')=e.excerpt_sha
      AND studydeck_shared_rag.payload_sha(ARRAY['studydeck.shared.vocabulary.extract.v1','studydeck.catalog.v1.ielts_open',c.id::text,l.id::text,v.id::text,'word_atlas_cc_by_4','c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5','4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb',v.term,'example',v.example])=e.payload_sha
  )
  INSERT INTO studydeck_shared_rag.public_examples
    (chunk_id,slot,course_id,lesson_id,vocabulary_id,original_id,source_entry_id,source_sense_index,source_example_index,namespace,source_id,source_revision,release_sha256,locator,payload_sha256,excerpt_sha256,review_status,rights_status,rights_scope,active,withdrawn,source_url,license_url,license_id,attribution,rights_reference,review_reference)
  SELECT gen_random_uuid(),slot,course_id,lesson_id,vocabulary_id,original_id,term,0,example_index,'studydeck.catalog.v1.ielts_open','word_atlas_cc_by_4','c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5','4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb','example',payload_sha,excerpt_sha,'approved','allowed','shared_learning_public_examples_v2',true,false,'https://github.com/designfuchen/word-atlas','https://creativecommons.org/licenses/by/4.0/','CC-BY-4.0','Word Atlas contributors — CC BY 4.0; English example unchanged.',rights_ref,review_ref
  FROM checked ORDER BY slot;
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n <> 25 OR (SELECT count(*) FROM studydeck_shared_rag.public_examples) <> 25 OR EXISTS(SELECT 1 FROM studydeck_shared_rag.public_examples_gate)
    THEN RAISE EXCEPTION 'Exact 25 field or empty gate requirement failed'; END IF;
END
$guard$;
COMMIT;
SELECT count(*) AS fields_total, count(*) FILTER (WHERE active AND NOT withdrawn AND review_status='approved' AND rights_status='allowed') AS reviewed_active_registry,
       count(DISTINCT original_id) AS distinct_originals, count(DISTINCT vocabulary_id) AS distinct_vocabulary,
       (SELECT count(*) FROM studydeck_shared_rag.public_examples_gate) AS gate_rows
FROM studydeck_shared_rag.public_examples;
```
