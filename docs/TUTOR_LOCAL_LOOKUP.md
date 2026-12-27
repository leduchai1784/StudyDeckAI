# Tutor local learning-material lookup (not an AI response)

The Tutor overview card and Tutor chat have a separate **Tra cứu học liệu (không gọi AI)** entry. It opens a closeable local search panel, usable whether the user is signed in or a guest. This is deliberately **not** the existing Hỏi theo học liệu / RAG capability. The locked RAG path, its temporary account grant, and ordinary Gemini chat remain unchanged. The local feature does not reserve quota, call a provider/backend, read account records, create chat messages or persist a search. An account-generation change clears typed search text and result so the next user cannot see the previous temporary input.

Only the seven StudyDeck-authored versioned notes are bundled. The JSON asset contains the exact source sections, IDs, revisions and normalized lexical rules derived from the same corpus contract as isolated TS retrieval. No exam keys, learner content, external readings or uploads are indexed. On load, Dart validates the exact asset SHA-256 before parsing. A mismatch or unreadable asset fails closed, without showing source/search controls. The TS CI test verifies the full source/rule snapshot, corpus digest, and the Unicode lowercase/NFD/ascii-fold table. Both TS and Dart run the same 92 independently labelled technical lookup questions (including known safe abstentions and accent/punctuation cases); no provider call is needed. A unique topic opens a genuine original note; multiple topics or no match abstain. Clicking a known topic browses the same local source directly. Source details are presented as original text with source title and revision, not generated advice.

- Corpus V2 SHA-256: `814ae97ae7ff9dc30c3c170e780f5b181ac6e08890f3ace7ced928afd585b052`
- Local bundle SHA-256: `fa240bbed29228bbc567e50fbbaa96186a1b0ad3e4ad059e44f96bae65d9e08b`
- Normalization table: 492 non-ASCII folds and 310 combining-mark ranges pinned to the Deno 2.5.6 TS lowercase/NFD contract (Unicode 15); the Flutter bundle is independent of browser Unicode versions.
- V1 paired-provider comparison remains frozen with its original three-note source/hash and no expanded call budget.
- Local source search results are not model evidence or official scores.

## Anonymized V1 actual QA record (separate from local/V2 fixture tests)

AAA verified the isolated V1 pilot in the existing production Web app, exact repository main `7d502634c43c9c5ef982d43bdbc15d113cf08f68`. Only the temporary isolated RAG function and limited approved grant were used; the ordinary Gemini gateway and OAuth remained unchanged.

| Functional case | Actual result |
|---|---|
| Supported Past Simple question | One successful provider-selected exact StudyDeck quote; expanding the citation showed the corresponding source. |
| Unsupported third-conditional question in V1 | Insufficient evidence / abstention; no source answer. |

This was two functional cases, with only **one** successful provider-selected quote. It is not a broad model benchmark, learner study, verified upstream model-build ID, latency measurement, or learning-effectiveness result. After verification AAA removed the isolated temporary function and all three temporary grant configuration entries and verified the AI RAG entry was locked again. No account ID/email, secret, token or learner transcript is retained in this record.

The seven-note V2 corpus, local lookup and additional fixture metrics are separate source implementation and technical tests; they are not live-provider results. No public provider activation follows from shipping local lookup.
