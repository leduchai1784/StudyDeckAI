# Word Atlas snapshot

Source: https://github.com/designfuchen/word-atlas

Downloaded file: https://raw.githubusercontent.com/designfuchen/word-atlas/main/data/word-atlas.json

SHA256: `c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5`

Import additionally requires the IELTS example to contain the exact headword, case insensitive with word boundaries, and rejects a changed snapshot checksum. Matching the headword does not verify that the example expresses the first sense; that remains part of manual review.

Attribution: **Word Atlas contributors — CC BY 4.0**.

License: https://creativecommons.org/licenses/by/4.0/ ; upstream notice saved in `WORD_ATLAS_LICENSE.md`.

Upstream states that content was generated with AI, automatically checked, and has not been individually proofread. It is not an official IELTS list. Source level estimates are not independently verified CEFR labels.

Changes: select first 20 entries per topic labeled B1/B2 in this local snapshot; use first sense, UK IPA and IELTS example, remove Chinese glosses/translations, retain English collocations and near synonyms, add stable hashed numeric IDs, topic deck IDs and pending review status. English definitions are retained as English, not labeled Vietnamese. No images or audio files copied; StudyDeck continues to use its TTS.

Rebuild: `python tool/import_ielts_open.py`. Existing destination cards are kept by source entry ID, preserving manual edits and order. Delete/recreate is not required. To revise source or selection, review an explicit migration before changing IDs/order.

Known correction: `multiply` uses the source's everyday example (`ex[0]`) with the mathematical first sense, rather than the IELTS example about bacterial reproduction. Per-entry `source_example_index` records this exception. Other entries retain `ex[1]`; this is not a claim that all sense/example pairs have been professionally reviewed.

IDs are deterministic 40-bit hashes plus a namespace offset, safe for Dart 64-bit and JavaScript integer precision. A future PostgreSQL import must use `bigint`, not `integer`; no DB import is performed here.

## Vietnamese draft for lecturer review

Vietnamese fields (`viword`, `videscription`, `example_vi`, `collocations_vi`) are AI-assisted translations added by StudyDeck, not translations supplied by Word Atlas. The English source and source IDs are retained. All entries remain `pending`; only a human reviewer may approve them.

`python tool/translate_ielts_vi.py` fills missing Vietnamese fields using the project's configured Gemini API. It skips approved entries and retains nonempty manually edited fields. This command uses the network and may incur API charges. `python tool/check_ielts_vi.py` validates completeness and unchanged English source; it does not certify linguistic accuracy. `python tool/export_ielts_review.py` creates a UTF-8 CSV for the lecturer, without modifying review status.
