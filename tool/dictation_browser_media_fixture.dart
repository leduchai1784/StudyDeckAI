// @dart=3.4
import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:studydeck_ai/features/skills/listening/data/dictation_original_practice.dart';

@JS('window')
external JSObject get _window;
@JS('document')
external JSObject get _document;

// A separately built browser fixture, never the application's release target.
// Real trusted DOM button clicks exercise the normal registered Web plugin.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: Scaffold(
    body: Center(child: Text('StudyDeck bundled Dictation media proof')),
  )));
  _report({'phase': 'ready'});
  _addButton(0, 1.0, 30);
  _addButton(2, 0.75, 100);
}

void _report(Map<String, Object?> status) =>
    _window.setProperty('studyDeckDictationProof'.toJS, jsonEncode(status).toJS);

void _addButton(int theme, double speed, int top) {
  final button = _document.callMethod<JSObject>('createElement'.toJS, 'button'.toJS);
  button.setProperty('id'.toJS, 'play-$theme'.toJS);
  button.setProperty('textContent'.toJS, 'Play ${speed}x'.toJS);
  button.callMethod('setAttribute'.toJS, 'style'.toJS,
      'position:fixed;left:30px;top:${top}px;z-index:2147483647;padding:16px;background:white;color:black;font-size:18px'.toJS);
  button.callMethod('addEventListener'.toJS, 'click'.toJS,
      ((JSAny? _) { unawaited(_play(theme, speed)); }).toJS);
  final body = _document.getProperty<JSObject>('body'.toJS);
  body.callMethod('appendChild'.toJS, button);
}

Future<void> _play(int theme, double speed) async {
  final exercise = DictationOriginalPractice.exercises[theme];
  final asset = DictationOriginalPractice.assetFor(exercise, exercise.sentences.first)!;
  final player = AudioPlayer();
  final completed = Completer<void>();
  final states = <PlayerState>[];
  final listener = player.onPlayerComplete.listen((_) {
    if (!completed.isCompleted) completed.complete();
  });
  final stateListener = player.onPlayerStateChanged.listen(states.add);
  var step = 'releaseMode';
  void status(String phase) =>
      _report({'phase': phase, 'step': step, 'theme': theme, 'speed': speed, 'asset': asset});
  try {
    status('running');
    await player.setReleaseMode(ReleaseMode.stop).timeout(const Duration(seconds: 6));
    step = 'setSource';
    status('running');
    await player.setSource(AssetSource(asset)).timeout(const Duration(seconds: 10));
    step = 'playbackRate';
    status('running');
    await player.setPlaybackRate(speed).timeout(const Duration(seconds: 6));
    step = 'resume';
    status('running');
    final clock = Stopwatch()..start();
    await player.resume().timeout(const Duration(seconds: 6));
    if (completed.isCompleted) throw StateError('completion before media played');
    step = 'nativeCompletion';
    status('running');
    await completed.future.timeout(const Duration(seconds: 20));
    final elapsed = clock.elapsedMilliseconds;
    if (elapsed < 1000 || !states.contains(PlayerState.playing)) {
      throw StateError('No nontrivial actual playback: $elapsed ms, $states');
    }
    _report({'phase': 'passed', 'theme': theme, 'speed': speed, 'asset': asset,
      'elapsed_ms': elapsed, 'states': states.map((state) => state.name).toList()});
  } catch (error) {
    _report({'phase': 'failed', 'step': step, 'theme': theme, 'speed': speed,
      'asset': asset, 'error': error.toString()});
  } finally {
    await listener.cancel();
    await stateListener.cancel();
    try {
      await player.dispose().timeout(const Duration(seconds: 2));
    } catch (_) {}
  }
}
