import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/storage/user_scope.dart';
import '../data/speaking_shadowing_data.dart';
import '../models/speaking_shadowing_model.dart';

enum ShadowingCriterion {
  fidelity('Độ khớp lời mẫu', 'alignment', {
    'aligned': 'Cụm từ khớp lời mẫu. Đọc nối với cụm tiếp theo.',
    'repeat': 'Có từ lặp. Thử đọc liền cụm này.',
  }),
  clarity('Độ dễ hiểu', 'articulation', {
    'clear': 'Nghe rõ cụm từ. Giữ cách phát âm khi tăng tốc.',
    'unclear_ending': 'Âm cuối chưa rõ. Nghe lại và đọc chậm hơn.',
  }),
  rhythm('Nhịp và ngắt', 'pause', {
    'break': 'Có khoảng ngắt giữa cụm. Thử đọc liền hơi.',
    'joined': 'Cụm được đọc liền hơi. Giữ nhịp khi đọc cả câu.',
  }),
  stress('Trọng âm và ngữ điệu', 'pitch', {
    'rise': 'Giọng lên ở cụm này. So sánh với giọng mẫu.',
    'fall': 'Giọng xuống ở cụm này. So sánh với giọng mẫu.',
  });

  const ShadowingCriterion(this.label, this.signal, this.findings);
  final String label, signal;
  final Map<String, String> findings;
}

typedef AudioObservation = ({
  ShadowingCriterion criterion,
  int startMs,
  int endMs,
  String excerpt,
  String observation,
});

enum PilotStatus { unavailable, declined, quota, unassessed, reviewed }

class ShadowingReview {
  const ShadowingReview._(this.status, [this.observations = const []]);
  final PilotStatus status;
  final List<AudioObservation> observations;
}

/// In-memory fixture boundary only. No path, user identity or typed answer
/// crosses it. A real backend must authenticate the caller independently.
class ShadowingRequest {
  ShadowingRequest._(
    this.requestId,
    this.prompt,
    this.durationMs,
    this._audio,
    this.digest,
  );
  final String requestId, digest;
  final ShadowingSentence prompt;
  final int durationMs;
  final Uint8List _audio;
  Uint8List get audio => Uint8List.fromList(_audio);
  String get consentVersion => 'local-fixture-v1';
  String get mime => 'audio/m4a';
  String get version => 'shadowing-read-aloud-v1';
}

typedef ShadowingTransport = Future<({int status, Object? body})> Function(
  ShadowingRequest,
);

class ShadowingAudioPilot {
  ShadowingAudioPilot.disabled() : _send = null;

  @visibleForTesting
  ShadowingAudioPilot.fixture(ShadowingTransport send)
      : _send = kDebugMode ? send : null;

  final ShadowingTransport? _send;
  // One dispatch per recording per session, including timeouts and denials.
  final _sent = <String>{};
  bool get available => _send != null;
  static const maxBytes = 2 * 1024 * 1024;

  /// Only call after successful local preparation and decoder duration lookup.
  /// Keep a bounded snapshot so the file cannot be substituted during consent.
  ShadowingAttempt? prepare({
    required UserLease lease,
    required ShadowingSentence sentence,
    required Duration decodedDuration,
    required Uint8List bytes,
  }) {
    if (!available ||
        !lease.isCurrent ||
        lease.owner == null ||
        decodedDuration < const Duration(milliseconds: 1500) ||
        decodedDuration > const Duration(seconds: 30) ||
        bytes.isEmpty ||
        bytes.length > maxBytes ||
        !_aacM4a(bytes)) {
      return null;
    }
    final matches = SpeakingShadowingData.allExercises
        .expand((exercise) => exercise.sentences)
        .where((s) => s.id == sentence.id);
    if (matches.length != 1 ||
        matches.single.englishText != sentence.englishText) {
      return null;
    }
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final snapshot = Uint8List.fromList(bytes);
    final digest = sha256.convert(snapshot).toString();
    final request = ShadowingRequest._(
      id,
      matches.single,
      decodedDuration.inMilliseconds,
      snapshot,
      digest,
    );
    final key = '${lease.generation}/${request.digest}';
    if (_sent.contains(key)) return null;
    return ShadowingAttempt._(lease, request, () => _sent.add(key), _send!);
  }
}

class ShadowingAttempt {
  ShadowingAttempt._(this._lease, this._request, this._reserve, this._send);
  final UserLease _lease;
  final ShadowingRequest _request;
  final bool Function() _reserve;
  final ShadowingTransport _send;
  bool _used = false;

  bool matches(Uint8List bytes) => listEquals(bytes, _request._audio);

  Future<ShadowingReview> review({
    required Future<bool> Function() askConsent,
    required bool Function() stillCurrent,
  }) async {
    const unavailable = ShadowingReview._(PilotStatus.unavailable);
    const missing = ShadowingReview._(PilotStatus.unassessed);
    bool valid() => _lease.isCurrent && stillCurrent();
    if (_used || !valid()) return unavailable;
    _used = true;
    try {
      if (!await askConsent()) {
        _used = false;
        return const ShadowingReview._(PilotStatus.declined);
      }
      if (!valid() || !_reserve()) return unavailable;
      final reply = await _send(_request).timeout(const Duration(seconds: 15));
      if (!valid()) return unavailable;
      if (reply.status == 429) {
        return const ShadowingReview._(PilotStatus.quota);
      }
      if (reply.status != 200) return unavailable;
      final evidence = _parse(_request, reply.body);
      if (evidence == null) return missing;
      return ShadowingReview._(
        PilotStatus.reviewed,
        List.unmodifiable(evidence),
      );
    } catch (_) {
      return unavailable;
    }
  }
}

// No model-generated prose or numeric grades reach the UI. Each observation
// must select a transcript span with an aligned acoustic event for this clip.
List<AudioObservation>? _parse(ShadowingRequest request, Object? body) {
  if (body is! Map<String, dynamic> ||
      body.length != 8 ||
      body['version'] != request.version ||
      body['requestId'] != request.requestId ||
      body['digest'] != request.digest ||
      body['promptId'] != request.prompt.id ||
      body['modality'] != 'audio' ||
      body['speech'] != true) {
    return null;
  }
  final transcript = body['transcript'];
  final items = body['observations'];
  if (transcript is! String ||
      transcript.length > 1000 ||
      items is! Map<String, dynamic> ||
      items.length != 4) {
    return null;
  }
  final results = <AudioObservation>[];
  for (final criterion in ShadowingCriterion.values) {
    final item = items[criterion.name];
    if (item is! Map<String, dynamic> ||
        item.length != 5 ||
        item['signal'] != criterion.signal) {
      return null;
    }
    final observation = criterion.findings[item['finding']];
    if (observation == null) return null;
    final start = item['startMs'];
    final end = item['endMs'];
    final excerpt = item['excerpt'];
    if (start is! int ||
        end is! int ||
        start < 0 ||
        start >= end ||
        end > request.durationMs ||
        excerpt is! String ||
        excerpt.length > 100 ||
        excerpt.trim() != excerpt ||
        !RegExp(r'[a-zA-Z]{2}').hasMatch(excerpt) ||
        !_wholeSpan(transcript, excerpt) ||
        !_wholeSpan(request.prompt.englishText, excerpt)) {
      return null;
    }
    results.add((
      criterion: criterion,
      startMs: start,
      endMs: end,
      excerpt: excerpt,
      observation: observation,
    ));
  }
  return results;
}

bool _wholeSpan(String text, String excerpt) =>
    RegExp(r'\b' + RegExp.escape(excerpt) + r'\b').hasMatch(text);

// Narrow ISO BMFF preflight for the recorder's single unencrypted AAC-LC
// track. This is NOT a decoder or speech detector. Reject other layouts.
// A future server must independently decode and verify speech before review.
bool _aacM4a(Uint8List file) {
  try {
    final root = ByteData.sublistView(file);
    final top = _boxes(root);
    final brand = top['ftyp']!;
    final media = top['mdat']!;
    if (brand.lengthInBytes < 8 ||
        !const {'M4A ', 'isom', 'mp42'}.contains(_tag(brand, 0)) ||
        media.lengthInBytes < 16) {
      return false;
    }
    final track = _boxes(top['moov']!)['trak']!;
    final mdia = _boxes(_boxes(track)['mdia']!);
    if (_tag(mdia['hdlr']!, 8) != 'soun') return false;
    final table = _boxes(_boxes(mdia['minf']!)['stbl']!);
    final stsd = table['stsd']!;
    if (stsd.getUint32(4) != 1) return false;
    final entry = _boxes(stsd, 8)['mp4a']!;
    if (entry.getUint16(8) != 0 ||
        !const {1, 2}.contains(entry.getUint16(16))) {
      return false;
    }
    final esds = _boxes(entry, 28)['esds']!;
    // MPEG-4 ES_Descriptor -> DecoderConfigDescriptor -> AudioSpecificConfig.
    final es = _descriptor(esds, 4, 3);
    if (es.getUint8(2) != 0) return false;
    final config = _descriptor(es, 3, 4);
    if (config.getUint8(0) != 0x40 || config.getUint8(1) >> 2 != 5) {
      return false;
    }
    final asc = _descriptor(config, 13, 5).getUint16(0);
    return asc >> 11 == 2 &&
        (asc >> 7 & 15) <= 12 &&
        (asc >> 3 & 15) == entry.getUint16(16);
  } catch (_) {
    return false;
  }
}

String _tag(ByteData data, int offset) =>
    String.fromCharCodes(Uint8List.sublistView(data, offset, offset + 4));

Map<String, ByteData> _boxes(ByteData data, [int offset = 0]) {
  final result = <String, ByteData>{};
  while (offset < data.lengthInBytes) {
    final length = data.getUint32(offset);
    final type = _tag(data, offset + 4);
    if (length < 8 ||
        length > data.lengthInBytes - offset ||
        result.length >= 64 ||
        result.containsKey(type)) {
      throw const FormatException();
    }
    result[type] = ByteData.sublistView(data, offset + 8, offset + length);
    offset += length;
  }
  return result;
}

ByteData _descriptor(ByteData data, int offset, int tag) {
  if (data.getUint8(offset++) != tag) throw const FormatException();
  var size = 0;
  for (var i = 0; i < 4; i++) {
    final byte = data.getUint8(offset++);
    size = (size << 7) | (byte & 127);
    if (byte < 128) return ByteData.sublistView(data, offset, offset + size);
  }
  throw const FormatException();
}
