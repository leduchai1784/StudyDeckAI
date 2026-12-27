# Tutor lexical retrieval V2, authored source fixture evaluation

**Historical three-note V1 corpus scope.** This report's counts and original fixture labels remain unchanged after the separate [seven-note corpus V2 expansion](RAG_CORPUS_V2.md). Do not interpret the lexical version label as the later corpus version.

The pilot remains one explicitly approved account at a time on the canonical Web origin with an expiry. The three original StudyDeck notes and their IDs, revisions, aliases, and text remain byte-for-field unchanged. V2 does not index imported curricula, private learner messages, assessment keys, or external textbooks.

## Retrieval change

V1 matched a unique normalized topic alias. V2 matches exact aliases or conservative source-specific Vietnamese/English concept phrases; example phrases require language-learning intent. More than one matching note causes abstention, and no matching note also causes abstention. General words such as “hour”, “article” and “yesterday” do not create an example match. This choice is simpler and reviewable for the three-source corpus than calibrating BM25 or a vector index on such a small collection. It is not a neural retrieval model.

An additional matched paraphrase receives the same explicit related-excerpt response, not a generated explanation. Only the existing nine canonical questions may invoke the DeepSeek section selector, with reviewed expected sections; selector failures fall back to the related original note. Ordinary Gemini routing, private grant, quotas and production host remain unchanged.

## Measured offline tests, no provider or learner traffic

Same authored case labels and exact source IDs for alias-only retrieval on `7d502634c43c9c5ef982d43bdbc15d113cf08f68` and the V2 source. Ran the two retrieval modules with Node.js v24.24.0 TypeScript stripping, no network or secrets. The Deno test in `tool/rag-qa-isolated/functions/ai-gateway-rag-qa/tutor_rag_test.ts` checks the V2 runtime and explicit retained misses. The first 61 cases were developed for the three-note scope and are not an independent dataset.

| Development cases | V1 correct | V2 correct |
|---|---:|---:|
| Existing canonical questions | 9/9 | 9/9 |
| Source-aligned paraphrases | 0/26 | 26/26 |
| Ambiguous questions, correct abstention | 6/8 | 8/8 |
| Negatives, correct abstention | 18/18 | 18/18 |
| Total | 33/61 | 61/61 |

Additional 20 wording variants were authored after the first rule set was fixed; these were not used to tune the rules.

| Additional variants | V1 correct | V2 correct |
|---|---:|---:|
| Source-aligned paraphrases | 1/12 | 8/12 |
| Ambiguous questions, correct abstention | 3/3 | 3/3 |
| Negatives, correct abstention | 5/5 | 5/5 |
| Total | 9/20 | 16/20 |

Four remaining source-aligned variants abstain: plural “completed past events”, “have hoặc has với V3”, “a/an theo âm hay theo chữ cái” and “mượn một quyển sách từ Hoa”. Their desired source and actual abstention are explicitly recorded in the test. No threshold is relaxed to make the variant table perfect, and the four misses do not count as correct source answers.

For all 34 newly retrieved paraphrases across both sets, the actual DeepSeek selector helper receives no allowed canonical match and the injected fetch is invoked **0 times**. Every positive development hit must cite one exact original note ID/revision and unchanged original note excerpt. The existing tests verify selected canonical sections, quota/session/origin/expiry denial and unsupported-query behavior.

These counts describe hand-authored retrieval cases for three notes, not user satisfaction, real usage, model accuracy, production latency, or broad English coverage. No deployment, external provider request, secret read, or user-account operation is part of this evaluation. The current five-file package must be rebuilt and typechecked at the reviewed V2 SHA before authorized deployment; the prior #330 artifact remains V1 and is not the new package.
