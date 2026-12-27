# IPA stored synthetic audio V3: three additional exact consonant contrasts

Independent source batch after V1 /b/–/p/ and V2 /k/–/g/, /m/–/n/. Three exact current repository category snapshots, ten questions each:

- `cheap-vs-sheep`: /tʃ/–/ʃ/, 19 category-word rows (wish occurs in two distinct question IDs).
- `s-z-bus-vs-buzz`: /s/–/z/, 20 category-word rows.
- `sing-vs-thing`: /s/–/θ/, 20 category-word rows.

Each row is an independently generated or explicitly bound isolated common-word Flite slt US synthetic clip, not an imported recording or learner audio. Operator decode verification: **59 category-word asset paths**, 57 distinct SHA-256 values, 218,560 total bytes across rows, duration 0.720–1.044 seconds. Manifest SHA-256 `f753ff920b463273f70b4195d2db94cc6fdc692f34c18c7fe6e256f6eedec7e3`. Prior V1 and V2 manifests remain unchanged.

The exact category/word/IPA identity is pinned before bytes are passed to the dedicated audio player. V3 paths are category-specific (ch_sh, s_z, s_th). Gross is the same word and source IPA /ɡroʊs/ across two categories; the source-bound files may share bytes while retaining separate category+word+question identity. The known US homophones witch and which both /wɪtʃ/ may also produce identical synthetic waveform. Any other conflicting word/IPA duplicate digest fails closed; same-category repeated wish uses its verified source only for its two actual question IDs. No reuse for changed category/word/IPA/target or arbitrary user text. Device UK/US choices and stored fixed-US source remain distinct, completion not start is required to answer, ordinary scores never masquerade as the earlier TTS fingerprint.

Independent in-memory libflite 2.2 slt Segment-label audit on the same original isolated words: 30/30 V3 pairs differ at exactly one intended consonant with all other selected engine labels unchanged (10/10 each /tʃ/–/ʃ/, /s/–/z/, /s/–/θ/). Combined V1/V2/V3 lexical contrast check: 60/60 pairs. This is synthesis-engine pronunciation-label evidence, not clinical acoustics, a physical hearing check, or learner effectiveness.

Total bounded source scope after V3: six existing consonant categories, 60 questions, 119 explicitly bound category-word asset paths across the three manifests. Not full IPA coverage. Bank/bang, t/d and h/r, unknown/dialect-sensitive or rare-word categories stay outside the stored fallback. No public provider, backend data, exam keys, or recording source is changed. Actual Web/browser/device playback must still be smoke-tested; fixture transports confirm current-session control flow, not physical listening.
