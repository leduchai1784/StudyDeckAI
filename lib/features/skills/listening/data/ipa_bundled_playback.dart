import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

import 'ipa_bundled_catalog.dart';

abstract class IpaBundledPlayer {
  Future<void> play(IpaBundledClip clip);
  Future<void> stop();
  Future<void> dispose();
}

/// Dedicated one-clip transport. The player that emits completion must be the
/// same instance that accepted the verified bytes.
abstract class IpaClipTransport {
  Stream<void> get completed;
  Future<void> start(Uint8List bytes);
  Future<void> stop();
  Future<void> dispose();
}

class _AudioPlayersClipTransport implements IpaClipTransport {
  final _player = AudioPlayer();

  @override
  Stream<void> get completed => _player.onPlayerComplete;

  @override
  Future<void> start(Uint8List bytes) =>
      _player.play(BytesSource(bytes, mimeType: 'audio/mpeg'));

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}

class _ClipSession {
  _ClipSession(this.transport);
  final IpaClipTransport transport;
  final completed = Completer<bool>();

  void finish(bool played) {
    if (!completed.isCompleted) completed.complete(played);
  }
}

/// The play Future resolves successfully only after the specific native/HTML
/// player completes the exact verified byte clip. Start alone, cancellation,
/// timeout, failed decode, or a stale player event cannot unlock an answer.
class IpaBundledPlayback implements IpaBundledPlayer {
  IpaBundledPlayback()
      : _bytes = IpaBundledAssets().verifiedBytes,
        _factory = _AudioPlayersClipTransport.new;

  IpaBundledPlayback.forTesting({
    required Future<Uint8List> Function(IpaBundledClip) bytes,
    required IpaClipTransport Function() transport,
  })  : _bytes = bytes,
        _factory = transport;

  final Future<Uint8List> Function(IpaBundledClip) _bytes;
  final IpaClipTransport Function() _factory;
  _ClipSession? _active;
  int _generation = 0;
  bool _disposed = false;

  @override
  Future<void> play(IpaBundledClip clip) async {
    final generation = ++_generation;
    await _cancelActive();
    if (_disposed || generation != _generation) {
      throw StateError('IPA audio interrupted');
    }
    final bytes = await _bytes(clip).timeout(const Duration(seconds: 8));
    if (_disposed || generation != _generation || bytes.isEmpty) {
      throw StateError('IPA audio unavailable');
    }
    final session = _ClipSession(_factory());
    _active = session;
    bool current() => !_disposed &&
        generation == _generation &&
        identical(_active, session);
    final subscription = session.transport.completed.listen((_) {
      if (current()) session.finish(true);
    }, onError: (Object _) {
      session.finish(false);
    });
    try {
      await session.transport.start(bytes).timeout(const Duration(seconds: 8));
      if (!current()) throw StateError('IPA audio interrupted');
      final completed = await session.completed.future.timeout(
          const Duration(seconds: 12), onTimeout: () => false);
      if (!completed || !current()) {
        throw StateError('IPA audio not completed');
      }
    } finally {
      if (identical(_active, session)) _active = null;
      await subscription.cancel();
      try {
        await session.transport.dispose().timeout(const Duration(seconds: 2));
      } catch (_) {
        // A dispose failure cannot turn an incomplete clip into a success.
      }
    }
  }

  @override
  Future<void> stop() async {
    ++_generation;
    await _cancelActive();
  }

  Future<void> _cancelActive() async {
    final session = _active;
    _active = null;
    if (session == null) return;
    session.finish(false);
    try {
      await session.transport.stop().timeout(const Duration(seconds: 2));
    } catch (_) {
      // play() still fails closed via the generation/completion guard.
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await stop();
  }
}
