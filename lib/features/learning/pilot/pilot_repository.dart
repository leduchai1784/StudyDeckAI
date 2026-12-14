import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Only the reviewed projection of the pinned Git tree can open.
class PilotRepository {
  PilotRepository._(this.units);

  static const fingerprint =
      '6d138b049bdce4a552917ac845cb9041778263ef607c65af188f5144161f6278';
  final Map<String, Map<String, List<String>>> units;

  factory PilotRepository.decode(String payload) {
    if (sha256.convert(utf8.encode(payload)).toString() != fingerprint) {
      throw const FormatException('Gói Phase 4 thiếu hoặc sai phiên bản.');
    }
    final decoded = jsonDecode(payload) as Map<String, dynamic>;
    return PilotRepository._({
      for (final unit in decoded.entries)
        unit.key: {
          for (final lesson in (unit.value as Map<String, dynamic>).entries)
            lesson.key: List<String>.from(lesson.value as List),
        },
    });
  }
}
