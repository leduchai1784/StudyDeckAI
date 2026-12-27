# IPA V4 — five exact category banks

Independent continuation of V1–V3. Five source snapshots, ten questions and 20 category-word rows each: `wet-vs-wait` (/e/–/eɪ/), `f-h-fat-vs-hat` (/f/–/h/), `f-p-fan-vs-pan` (/f/–/p/), `so-vs-show` (/s/–/ʃ/), `tank-vs-thank` (/t/–/θ/). Existing isolated Flite slt US synthetic practice words only (not imported recordings). 100/100 clips decoded, 99 distinct waveforms (same exact fate in two source categories), 367,712 raw clip bytes; 0.612–1.116 seconds. All 20 within each category are distinct.

| Bank category | Bank SHA-256 |
| --- | --- |
| wet-vs-wait | `e8d939540bc14a71b3b518ee75e541339dd7707a524919216cacecd48252b010` |
| f-h-fat-vs-hat | `a87c9622376c8aab78428f0d0ffea2631d7fb874dccdbbb12b446e032cc66096` |
| f-p-fan-vs-pan | `bf2f866918a1854411b9c4b8585370062988ed21724b139061e61fde3f8b3fb5` |
| so-vs-show | `d569ebb0b589eb8cc4c545d95b74c9c8d50644095ff6d2375ae448518d7d6682` |
| tank-vs-thank | `f3bc25947c47ee5f45e5845697c39b74ea57de53064711d13cca800b9bdd9dac` |

Each bounded asset bank is pinned by exact JSON SHA-256; category, question and word+IPA+target identity are required. Validate 20 rows including source text, voice, engine, duration, canonical base64 size before decoding the selected clip, then verify exact MP3 bytes and SHA-256. Reuse existing BytesSource(audio/mpeg) dedicated per-clip completion guard. No automatic substitution or change to device voice/score/receipts. Each bank contains only its own reviewed source words; no arbitrary TTS inputs. Failing identity/digest stays locked.

Independent libflite Segment audit: 50/50 exact V4 contrasts, cumulative 110/110 across 11 of 42 repository categories. Remaining categories are not claimed covered: some have non-matching lexical pronunciations (get/git; watch/what; dog/jog), ambiguous heteronyms (lead/read), weak-form IPA mismatches (and, but, him), dialect differences (gone/gong), or other incomplete source mapping. The audit checks engine phone labels, not actual physical hearing or clinical pronunciation validity. Production/browser/device playback must be separately smoke-tested. No backend/provider/data changes. 
