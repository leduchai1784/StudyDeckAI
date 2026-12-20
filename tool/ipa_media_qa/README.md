# Private IPA media QA: big / pig

These two American-English synthetic recordings were made entirely offline for
transport verification. They are not approved lesson material, are not added to
the Flutter asset manifest, and are not used by the live IPA catalog. They cover
the exact two words observed in the first production /b/–/p/ question; the
remaining items and a UK audio variant are not claimed.

Generated with FFmpeg's Flite filter using CMU's `kal16` voice, at 16 kHz mono
16-bit PCM. See the [CMU voice source license and author credits](https://github.com/festvox/flite/blob/master/lang/cmu_us_kal16/cmu_us_kal16.c)
and [Flite copying notice](https://github.com/festvox/flite/blob/master/COPYING).
No synthesizer/model packages, recordings from a website, or cloud TTS calls
are included. The generated words are isolated test speech.

- big.wav: SHA-256 328c48374f6b328b4a98294260303d6ecfc8c98e1d26f6d0825a03c127b325f5, 0.654 s.
- pig.wav: SHA-256 0724e30f80460d8d105b78eec22ccbd91ef897007783c977189768f53356df0e, 0.696 s.

The test uses Chrome's real HTMLAudioElement, allows autoplay only in the test
runner because Flutter widget actions are not trusted pointer input, and waits
for playback start and terminal media time. It does not attest that physical
speakers were audible, or that a language reviewer accepted pronunciation.
Do not bundle these files or connect to production until the two pronunciations
and any additional target words/accents are reviewed, and the approved source
is verified in an actual browser UI with a user gesture.
