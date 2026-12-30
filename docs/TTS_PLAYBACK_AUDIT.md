# TTS and learning audio audit — 2026-12-30

Owner requested checking the app's reading/pronunciation controls and restoring
sound. Bounded repair IMPLEMENTED / LOCAL_VERIFIED; vocabulary bundled playback
and device US/UK synthesis DEVICE_VERIFIED on the existing Pixel 7 emulator.
This does not establish every screen/device/browser combination or phase DONE.

## Reproduced fault and repair

The existing CEFR A2 Journey card's pronunciation button showed “Chưa xác minh
được bản đọc StudyDeck.” Native playback was blocked before audio dispatch.
Two existing word-audio test files reproduced 2 PASS / 6 FAIL.

The checked-out JSON had CRLF bytes while the reviewed Git blobs and existing
integrity pins bind LF bytes. Vocabulary manifest actual hash was
33ab5967e0f788c9e716b8bda308eefb16dd649d1c5a7f53bbb248f7af38f17d,
while the required/original Git hash is
0630d8ca1261e0566d83a8f93631f7a91fb938156119b6cbd738ddb38ee0a902.
All eleven vocabulary shards had the same CRLF-only discrepancy. Because lookup
loads this manifest before selecting a word or falling back to device TTS, the
failure affected both the 413-word bank and unknown-word fallback in that mode.

Restored 27 assets/audio JSON files to their exact reviewed HEAD bytes, only
after asserting the sole discrepancy was CRLF→LF. Added `.gitattributes`:
`assets/audio/*.json text eol=lf`. No recording, content, hash pin or integrity
validation was replaced or relaxed. These files were already correct in Git;
the tracked prevention is the checkout rule. With core.autocrlf=true, Git's
checkout filter now preserves all 27 reviewed JSON byte sequences.

All 24 audio JSON files actually packaged in the new APK match their reviewed
Git bytes. The packaged vocabulary manifest matches its original pin.

## Audited playback entry points

| Entry | Existing implementation | Verification in this batch |
|---|---|---|
| Vocabulary/topic/decks/quiz/review/settings | TtsService.speakWordAndWait and playVocabularyWord; bundled bank or selected device voice | Real Journey bank, US TTS and UK TTS output captured; word/service tests |
| IPA | listening_ipa_screen.dart; IpaBundledCatalog or TtsService.speakAndWait; browser adapter separately | All bundled version/partial banks and screen tests; native individual IPA screen not traversed |
| Dictation | listening_dictation_screen.dart; original MP3 or FlutterTts | Original bundled assets/screen regressions; native screen not traversed |
| Listening reference | listening_test_screen.dart / _PluginReferenceSpeech | Android dispatch/start/completion and cross-route mode-reset contract tests |
| Listening result/replay | listening_result_screen.dart / direct FlutterTts | Source inspection; native result replay not exercised |
| Speaking question | speaking_practice_screen.dart / direct FlutterTts or starter bank | Starter playback/ownership fixture regressions; native route not exercised |
| Shadowing | speaking_shadowing_screen.dart / direct FlutterTts or StudyDeck bank | StudyDeck playback and audio fixture checks; native route not exercised |
| Speaking roulette | speaking_roulette_screen.dart / TtsService.speakAndWait | Shared TTS service tests; route source inspected |

Audio settings describe vocabulary and AI Tutor, but the current AI Tutor chat
has no read-aloud/TTS playback control or TtsService call. No new Tutor read-aloud
feature was added under this repair. Existing listening/speaking audio URLs,
provider services and assessment behavior remain unchanged.

## Actual checks

- `flutter test --no-pub` on vocabulary_word_audio_test,
  vocabulary_word_tts_integration_test and tts_playback_test: 19 PASS (3 s).
- IPA bundled versions1–6/partial, shadowing_audio_pilot and listening_audio:
  25 PASS (6 s). Includes existing tamper/identity/completion rejection checks.
- IPA bundled flow, dictation original bundled, shadowing StudyDeck, speaking
  starter, listening device speech contract, audio settings save failure and
  private-document service/chat regressions: 79 PASS / 1 platform skip (33 s).
  The skipped case is Web-only null dispatch in an Android/VM run.
- Combined executed checks: 123 PASS, 1 platform skip, no final failures.
- `flutter analyze --no-pub`: no issues (27.7 s).
- `flutter build apk --debug --no-pub
  --dart-define=ENABLE_PRIVATE_DOCUMENT_DEEPSEEK=true`: PASS (72.3 s).
- Replacement install Success; launch Status ok / WARM / 11300 ms; retained
  session reached Home after explicit Start, then the original A2 Journey card.
- Installed APK SHA256:
  a67b2ddc5237032ad48381ed7cf9883840b4d0286fe29050e3b27a7ab544816e.

## Native output evidence and preserved settings

The desktop Computer Use audio host was unavailable. Instead, captured the
emulator's output-only PCM through its installed local gRPC streamAudio API.
Existing local authentication was used in memory; no token was printed/saved.
The microphone was not used. Captures and operator scripts remain ignored scratch.

For the same Journey pronunciation button, before repair output RMS was25.79
and correlation with the actual word reference was0.0213 (tap noise). After
repair RMS was4476.73 and reference correlation0.8530, substantiating real word
playback. The reference was decoded from the existing exact bundled MP3, with
the current playback rate accounted for; no source recordings were added or generated.

Temporarily selected device source to test both voices. US output RMS2468.56,
GoogleTTS logs eng-USA/en-US; UK output RMS2710.77, logs eng-GBR/en-GB. These are
native synthesis/output observations, beyond mocked plugin acknowledgements.

Restored original preferences: voice US, rate0.5, preferStudyDeck. Other toggles
were not changed. Android media stayed unmuted at its existing15/15 level; no
host volume/mute change, logout, storage clear, learner-answer submission or
Cloud/provider request was made by the agent.

## Pending document fix compatibility

The earlier partial-document-answer repair is still NOT deployed (Cloud v2).
Its request opt-in is now gated by build flag
ENABLE_PRIVATE_DOCUMENT_PARTIAL_REPLIES, default false. This TTS APK omits that
flag, preserving the current server request shape. A future separately approved
partial-answer rollout must deploy its handler, then build with both document
flags true. The older partial review APK is superseded: rebuild it after this
audio repair to avoid reintroducing CRLF-packaged audio. No Cloud change is
included in this task.
