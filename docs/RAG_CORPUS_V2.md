# StudyDeck Tutor corpus V2: bounded original-source expansion

This source-only change preserves the previous three-note pilot (V1), its original note IDs, revisions, text, fixed paired provider benchmark identity, and nine canonical question/section labels. It adds four original explanations with custom examples. No imported textbook, learner transcript, external source, assessment key, or exercise bank data is used. Each source is authored for StudyDeck in this change, revision 1, with two short sections. All additions are **retrieval-only**. The existing DeepSeek selector is not authorized to receive new canonical questions; an added source can produce only a related original excerpt with the explicit limitation, or abstain.

The production account grant, expiry, canonical origin, quota and ordinary Gemini routing are unchanged. This commit is not permission to deploy, widen the pilot, enable Android, or call a provider. The prior V1 live QA evidence (selected Past Simple quote and unsupported third conditional) applies only to the three-note V1 package. The expanded V2 source can retrieve a third-conditional note without contacting a provider; it is a new source version and requires a new reviewed package and authorization.

## Original source/version manifest

Sort the complete detached snapshot by source ID with `localeCompare`, serialize with JSON.stringify, hash UTF-8 bytes with SHA-256. The Deno test pins both complete snapshots and every source ID/revision/digest, checks two nonempty sections per source and the 1,000 UTF-16-unit Flutter citation limit. Mutation of a detached snapshot must not affect the runtime.

- V1 (three sources): `c7b3b50bd9910f7cf6cfe649d991822b67097dba00cd0726d6d29effe8858951` — unchanged historical paired operator corpus hash.
- V2 (seven sources): `814ae97ae7ff9dc30c3c170e780f5b181ac6e08890f3ace7ced928afd585b052`

| Source ID | Revision | Original excerpt characters | SHA-256 of note record |
|---|---:|---:|---|
| sd-grammar-agreement-01 | 1 | 546 | `8431ce164adc84c9d42f34dae483de80fdffc4470f868e30fb5b585f47f85633` |
| sd-grammar-articles-01 | 1 | 256 | `f8b1829416f7be78bbd4002f6f039baf8f49a200c0588c632ed3f9fe28138d8b` |
| sd-grammar-countable-01 | 1 | 655 | `891aea9c26c7ed686a5e003e7ee0dc4a37669ca6e7083f5848086f9d9550e740` |
| sd-grammar-tense-01 | 1 | 361 | `9b3a79768a0e60714ebd0eb565edc012e2760cb09d399550cf3037cf11a748ce` |
| sd-grammar-third-conditional-01 | 1 | 563 | `5736164ae8cdf5e0c9c200f7aa3a9a3397bd21a0a577da4713f90e467c1ec98f` |
| sd-vocab-contrast-01 | 1 | 250 | `a18333a051d735faf8f8fb84ac25247110f27c19427bf4695e61d7f9df1dac7c` |
| sd-vocab-make-do-01 | 1 | 476 | `cb4469ef7a051f4db97bdf3949a1d81938d5318bb1ab4495eb7404d68239efbc` |

The old paired comparison explicitly uses `tutorCorpusSnapshot('v1')` and `retrieveTutorNote(..., 'v1')`, not the new runtime default. Its fixed 13 questions, 9 answerable / 4 abstention cases, schema, corpus hash and operator call limit are unchanged. V2 has no new model-comparison results or provider build claims. The prior three-note lexical benchmark's 61+20 cases likewise remain explicitly V1-scoped, rather than silently replacing old labels with newly available sources.

## Source-level retrieval evaluation

Executed actual TypeScript retrieval modules from the three-note lexical version and expanded source via Node.js v24.24.0, zero network, secrets or real learners. The 57 development cases were authored for this scope and are not independent external data.

| Development target | Three-note V1 | Seven-note V2 |
|---|---:|---:|
| Nine legacy canonical queries | 9/9 | 9/9 |
| Added-source questions | 0/28 | 28/28 |
| Ambiguous queries, correct abstention | 3/8 | 8/8 |
| Out-of-scope queries, correct abstention | 12/12 | 12/12 |
| Total | 24/57 | 57/57 |

An additional 20 wording variants were authored after the retrieval rules were fixed and were not used to tune them.

| Additional wording variants | V1 | V2 |
|---|---:|---:|
| Added-source questions | 0/12 | 7/12 |
| Ambiguous queries, correct abstention | 2/3 | 3/3 |
| Out-of-scope queries, correct abstention | 5/5 | 5/5 |
| Total | 7/20 | 15/20 |

Five desired new-source hits remain safe abstentions: much chairs, how to count a piece of advice, a question about *does her friend watches*, *do exercises*, and a Vietnamese unreal-past paraphrase. They are deliberately retained as missed answers, not scored as correct. Explicit cross-topic conflict remains an abstention even when one note might be partially relevant. Generic task requests such as “Help me make a plan for my weekend” and the idiom “make do with a small budget” are not vocabulary retrieval triggers.

A separate regression checks the plural lesson names “countable nouns” and “uncountable nouns”, including a mixed-article ambiguity. All 35 actual added-source hits across the development and additional variants invoke the existing DeepSeek selector helper with an injected fetch and produce **0 provider fetches**. The handler tests additionally verify all four new source IDs on canonical production-origin fixtures, the exact original citation revision and text, and the auth/quota request events with no provider event. The earlier V1 lexical and fixed paired mock tests remain in CI.

These are technical fixture counts, not user learning gain, live usage, BM25/vector evaluation, production latency, or evidence of a model response on a new source. V2 runtime release still requires a fresh five-file package checksum/typecheck and an approved isolated pilot; it is not general availability.
