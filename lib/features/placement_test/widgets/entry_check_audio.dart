import '../../../core/widgets/custom_loading.dart';
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

/// Bundled owner-provided dialogue; no transcript or generated fallback.
class EntryCheckAudio extends StatefulWidget {
  const EntryCheckAudio({super.key, required this.asset});
  final String asset;

  @override
  State<EntryCheckAudio> createState() => _EntryCheckAudioState();
}

class _EntryCheckAudioState extends State<EntryCheckAudio> {
  final _player = AudioPlayer();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  PlayerState _state = PlayerState.stopped;
  Duration _duration = Duration.zero, _position = Duration.zero;
  bool _busy = false, _failed = false;

  @override
  void initState() {
    super.initState();
    _subscriptions.addAll([
      _player.onPlayerStateChanged.listen((state) {
        if (mounted) setState(() => _state = state);
      }),
      _player.onDurationChanged.listen((duration) {
        if (mounted) setState(() => _duration = duration);
      }),
      _player.onPositionChanged.listen((position) {
        if (mounted) setState(() => _position = position);
      }),
    ]);
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_player.dispose());
    super.dispose();
  }

  Future<void> _play({bool replay = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      if (!replay && _state == PlayerState.playing) {
        await _player.pause();
      } else if (!replay && _state == PlayerState.paused) {
        await _player.resume();
      } else {
        await _player.stop();
        await _player.play(AssetSource(widget.asset));
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Nghe đoạn hội thoại. Bạn có thể phát lại.'),
            const Text('Giọng tổng hợp · Audio có sẵn trên thiết bị'),
            Wrap(spacing: 8, children: [
              TextButton.icon(
                onPressed: _busy ? null : () => _play(),
                icon: _busy
                    ? const CustomLoading()
                    : Icon(_state == PlayerState.playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded),
                label: _busy
                    ? const SizedBox.shrink()
                    : Text(_state == PlayerState.playing
                        ? 'Tạm dừng'
                        : 'Phát audio'),
              ),
              TextButton(
                  onPressed: _busy ? null : () => _play(replay: true),
                  child: const Text('Phát lại')),
            ]),
            LinearProgressIndicator(
                key: const ValueKey('entry-audio-progress'),
                value: _duration.inMilliseconds > 0
                    ? (_position.inMilliseconds / _duration.inMilliseconds)
                        .clamp(0.0, 1.0)
                    : 0),
            if (_failed)
              const Text(
                  'Chưa phát được audio. Hãy thử phát lại; câu trả lời được giữ nguyên.'),
          ]),
        ),
      );
}
