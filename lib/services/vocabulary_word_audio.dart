import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

class WordAudioException implements Exception {
  const WordAudioException(this.message);
  final String message;
  @override
  String toString() => message;
}

class WordAudioClip {
  const WordAudioClip({required this.bytes, required this.durationMs});
  final Uint8List bytes;
  final int durationMs;
}

typedef WordAudioAssetReader = Future<Uint8List> Function(String asset);

class _ClipEntry {
  const _ClipEntry(this.shard, this.digest, this.durationMs, this.bytes);
  final String shard;
  final String digest;
  final int durationMs;
  final int bytes;
}

class _ShardEntry {
  const _ShardEntry(this.digest, this.count, this.bytes);
  final String digest;
  final int count;
  final int bytes;
}

class _WordManifest {
  const _WordManifest(this.entries, this.shards);
  final Map<String, _ClipEntry> entries;
  final Map<String, _ShardEntry> shards;
}

/// Read-only, exact individual-word bank. The manifest itself is pinned to a
/// reviewed release; each shard and decoded audio clip is independently bound
/// to its SHA-256. Unknown words, phrases, and private text are never generated
/// or sent to a provider by this bank.
class WordAudioBank {
  static const manifestAsset = 'assets/audio/vocab_sd_v1_manifest.json';
  static const manifestSha256 = '0630d8ca1261e0566d83a8f93631f7a91fb938156119b6cbd738ddb38ee0a902';
  static const voiceLabel = 'Giọng tổng hợp Mỹ (StudyDeck)';
  static final instance = WordAudioBank();

  WordAudioBank({WordAudioAssetReader? reader,
      String expectedManifestDigest = manifestSha256})
      : _reader = reader ?? _readRootAsset,
        _expectedManifestDigest = expectedManifestDigest;

  final WordAudioAssetReader _reader;
  final String _expectedManifestDigest;
  _WordManifest? _manifest;
  Future<_WordManifest>? _loadingManifest;
  String? _lastShard;
  Map<String, String>? _lastClips;

  static final _wordPattern = RegExp(r'^[a-z]{2,24}$');
  static final _digestPattern = RegExp(r'^[0-9a-f]{64}$');
  static final _shardPattern =
      RegExp(r'^assets/audio/vocab_sd_v1_shard_[0-9]{2}\.json$');

  static String? normalizeWord(String raw) {
    final text = raw.trim().toLowerCase();
    return _wordPattern.hasMatch(text) ? text : null;
  }

  static Future<Uint8List> _readRootAsset(String asset) async {
    final data = await rootBundle.load(asset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static String _digest(Uint8List bytes) => sha256.convert(bytes).toString();
  static Map<String, dynamic> _object(Uint8List bytes) =>
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;

  Future<_WordManifest> _getManifest() {
    if (_manifest != null) return Future.value(_manifest!);
    return _loadingManifest ??= _loadManifest()
        .then((value) { _manifest = value; return value; })
        .whenComplete(() => _loadingManifest = null);
  }

  Future<_WordManifest> _loadManifest() async {
    final bytes = await _reader(manifestAsset);
    if (bytes.length > 500000 ||
        _digest(bytes) != _expectedManifestDigest) {
      throw const WordAudioException('Chưa xác minh được bản đọc StudyDeck.');
    }
    final raw = _object(bytes);
    if (raw['schema'] != 1 || raw['voice_label'] != voiceLabel ||
        raw['entries'] is! List || raw['shards'] is! List) {
      throw const WordAudioException('Danh sách bản đọc StudyDeck không hợp lệ.');
    }
    final entries = <String, _ClipEntry>{};
    final shards = <String, _ShardEntry>{};
    for (final item in raw['shards'] as List) {
      if (item is! Map || item['asset'] is! String || item['sha256'] is! String ||
          item['count'] is! int || item['bytes'] is! int) {
        throw const FormatException('Invalid word audio shard');
      }
      final asset = item['asset'] as String;
      final digest = item['sha256'] as String;
      final count = item['count'] as int;
      final size = item['bytes'] as int;
      if (!_shardPattern.hasMatch(asset) || !_digestPattern.hasMatch(digest) ||
          count < 1 || count > 40 || size < 1 || size > 1000000 ||
          shards.containsKey(asset)) {
        throw const FormatException('Invalid word audio shard identity');
      }
      shards[asset] = _ShardEntry(digest, count, size);
    }
    for (final item in raw['entries'] as List) {
      if (item is! Map || item['word'] is! String || item['shard'] is! String ||
          item['audio_sha256'] is! String || item['duration_ms'] is! int ||
          item['bytes'] is! int) {
        throw const FormatException('Invalid word audio clip');
      }
      final word = item['word'] as String;
      final shard = item['shard'] as String;
      final digest = item['audio_sha256'] as String;
      final duration = item['duration_ms'] as int;
      final size = item['bytes'] as int;
      if (normalizeWord(word) != word || !shards.containsKey(shard) ||
          !_digestPattern.hasMatch(digest) || duration < 100 ||
          duration > 6000 || size < 1 || size > 100000 ||
          entries.containsKey(word)) {
        throw const FormatException('Invalid word audio clip identity');
      }
      entries[word] = _ClipEntry(shard, digest, duration, size);
    }
    if (entries.length != 413 || shards.length != 11 ||
        shards.entries.any((shard) => entries.values
            .where((value) => value.shard == shard.key).length != shard.value.count)) {
      throw const FormatException('Invalid word audio counts');
    }
    return _WordManifest(Map.unmodifiable(entries), Map.unmodifiable(shards));
  }

  Future<bool> contains(String raw) async {
    final word = normalizeWord(raw);
    if (word == null) return false;
    return (await _getManifest()).entries.containsKey(word);
  }

  Future<Map<String, String>> _loadShard(_WordManifest manifest, String asset) async {
    if (_lastShard == asset && _lastClips != null) return _lastClips!;
    final descriptor = manifest.shards[asset]!;
    final bytes = await _reader(asset);
    if (bytes.length != descriptor.bytes || _digest(bytes) != descriptor.digest) {
      throw const WordAudioException('Bản đọc StudyDeck chưa tải đúng.');
    }
    final raw = _object(bytes);
    if (raw['schema'] != 1 || raw['clips'] is! Map ||
        (raw['clips'] as Map).length != descriptor.count) {
      throw const FormatException('Invalid word audio shard payload');
    }
    final clips = Map<String, String>.from(raw['clips'] as Map);
    if (clips.keys.any((word) => manifest.entries[word]?.shard != asset)) {
      throw const FormatException('Unexpected word audio identity');
    }
    final value = Map<String, String>.unmodifiable(clips);
    _lastShard = asset;
    _lastClips = value; // bounded to one immutable shard
    return value;
  }

  Future<WordAudioClip?> lookup(String raw) async {
    final word = normalizeWord(raw);
    if (word == null) return null;
    final manifest = await _getManifest();
    final entry = manifest.entries[word];
    if (entry == null) return null;
    final clips = await _loadShard(manifest, entry.shard);
    final encoded = clips[word];
    if (encoded == null || encoded.length > 140000) {
      throw const FormatException('Missing word audio clip');
    }
    final bytes = base64Decode(encoded);
    if (bytes.length != entry.bytes || _digest(bytes) != entry.digest) {
      throw const WordAudioException('Bản đọc StudyDeck chưa tải đúng.');
    }
    return WordAudioClip(bytes: bytes, durationMs: entry.durationMs);
  }
}

/// Narrow platform media boundary to prove checked playback without claiming
/// the learner's speech was scored or a native voice exists.
abstract interface class WordAudioTransport {
  Stream<void> get completed;
  Future<void> prepare(Uint8List bytes);
  Future<void> setRate(double rate);
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

class _PluginWordAudioTransport implements WordAudioTransport {
  final AudioPlayer _player = AudioPlayer();
  @override Stream<void> get completed => _player.onPlayerComplete;
  @override Future<void> prepare(Uint8List bytes) =>
      _player.setSource(BytesSource(bytes, mimeType: 'audio/mpeg'));
  @override Future<void> setRate(double rate) => _player.setPlaybackRate(rate);
  @override Future<void> resume() => _player.resume();
  @override Future<void> stop() => _player.stop();
  @override Future<void> dispose() => _player.dispose();
}

/// One playback only. Actual completion after a requested and successfully
/// acknowledged resume is required; a duration or timeout is never success.
/// Cancellation synchronously retires the request before stopping the plugin.
class BundledWordPlayback {
  BundledWordPlayback({WordAudioTransport? transport})
      : _transport = transport ?? _PluginWordAudioTransport();
  final WordAudioTransport _transport;
  Completer<bool>? _completion;
  final _cancelSignal = Completer<void>();
  bool _cancelled = false;
  bool _disposed = false;

  Future<void> _phase(Future<void> operation, Duration timeout) =>
      Future.any<void>([
        operation,
        _cancelSignal.future.then<void>((_) =>
            throw const WordAudioException('Đã hủy phát âm thanh.')),
      ]).timeout(timeout);

  Future<void> playAndWait(WordAudioClip clip, double rate,
      bool Function() isCurrent, {void Function()? onStarted}) async {
    if (_completion != null || _disposed || _cancelled) {
      throw const WordAudioException('Phiên phát âm đã kết thúc.');
    }
    void check() {
      if (_cancelled || _disposed || !isCurrent()) {
        throw const WordAudioException('Đã hủy phát âm thanh.');
      }
    }
    check();
    final completion = _completion = Completer<bool>();
    var resumeIssued = false, resumeAccepted = false, ended = false;
    final subscription = _transport.completed.listen((_) {
      if (_cancelled || !isCurrent() || !resumeIssued) return;
      ended = true;
      if (resumeAccepted && !completion.isCompleted) completion.complete(true);
    });
    try {
      await _phase(_transport.prepare(clip.bytes), const Duration(seconds: 5));
      check();
      await _phase(_transport.setRate(rate), const Duration(seconds: 3));
      check();
      resumeIssued = true;
      await _phase(_transport.resume(), const Duration(seconds: 5));
      check();
      resumeAccepted = true;
      onStarted?.call();
      // A short word may finish while resume is still resolving. Buffer the
      // real end event, but only consume it after the resume request succeeds.
      if (ended && !completion.isCompleted) completion.complete(true);
      final timeoutMs = ((clip.durationMs / rate).ceil() + 3000).clamp(3000, 15000).toInt();
      final heard = await completion.future.timeout(Duration(milliseconds: timeoutMs));
      check();
      if (!heard) throw const WordAudioException('Đã hủy phát âm thanh.');
    } on TimeoutException {
      throw const WordAudioException('Bản đọc StudyDeck không phản hồi. Vui lòng thử lại.');
    } finally {
      await subscription.cancel();
    }
  }

  Future<void> cancel() async {
    if (_disposed) return;
    _cancelled = true;
    _disposed = true;
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
    final completion = _completion;
    if (completion != null && !completion.isCompleted) completion.complete(false);
    try { await _transport.stop().timeout(const Duration(seconds: 2)); } catch (_) {}
    try { await _transport.dispose().timeout(const Duration(seconds: 2)); } catch (_) {}
  }
}
