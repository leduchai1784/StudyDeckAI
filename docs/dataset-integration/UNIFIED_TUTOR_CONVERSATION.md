# Tutor single conversation — review candidate

The AI overview has three entries: Tutor, learning plan, recommendation. Tutor opens one conversation with a single composer and ordinary history in the header; no mode tabs in either production Tutor route. The fixture-only legacy mode screen remains for existing distinct source-policy tests.

- Ordinary questions use the existing Gemini chat service and owner-scoped history.
- Explicit `Học liệu StudyDeck: …` or the source-bound deep link uses the exact existing source-only lookup and citations; capability and each source are revalidated. Missing or denied source never falls through to Gemini.
- A selected local TXT or DOCX on Web takes precedence over any public lookup and never sends its bytes, filename, query, excerpts or history to a provider or network. The bounded parser produces exact cited text only, not an AI summary. Android picker is unavailable until no-persistent-cache support is verified; PDF and image extraction are not enabled by this change.
- Local draft and source exchanges are transient, separate from ordinary history. Removing/replacing the file clears that file's exchanges and restores the previous ordinary draft; stale source-composer callbacks and late file picker or lookup responses are rejected by owner and source epoch. Account changes clear all transient source data.
- This draft preserves source/provider configuration, permissions, quota and private model gates. It is not a new provider activation, file upload service or model synthesis release.

Fixture tests cover 320/390 light/dark, enlarged text, actual route/Back, no overview probe, local parser/lookup, source request dispatch, no source data in provider or ordinary history, late owner callback and old direct history route. Fixture screenshots are generated offline and are not actual live account/device evidence.
