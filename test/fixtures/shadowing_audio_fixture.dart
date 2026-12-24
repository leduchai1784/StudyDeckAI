import 'dart:typed_data';

import 'package:studydeck_ai/features/skills/speaking/services/shadowing_audio_pilot.dart';

/// Hand-built metadata for the bounded ISO BMFF parser. Not a recording or
/// decodable speech. Tests separately mock platform decoding and transport.
Uint8List fixtureContainer({
  int marker = 1,
  int profile = 0x12,
  String track = 'soun',
  String codec = 'mp4a',
  bool extraTrack = false,
}) {
  List<int> zeros(int n) => List.filled(n, 0);
  List<int> box(String tag, List<int> data) => [
        ...(ByteData(4)..setUint32(0, data.length + 8)).buffer.asUint8List(),
        ...tag.codeUnits,
        ...data,
      ];
  final config = [0x40, 0x15, ...zeros(11), 5, 2, profile, 0x10];
  final es = [0, 1, 0, 4, config.length, ...config];
  final esds = box('esds', [...zeros(4), 3, es.length, ...es]);
  final entry = box(codec, [...zeros(16), 0, 2, ...zeros(10), ...esds]);
  final table = box('stbl', box('stsd', [...zeros(7), 1, ...entry]));
  final audio = box(
    'trak',
    box('mdia', [
      ...box('hdlr', [...zeros(8), ...track.codeUnits]),
      ...box('minf', table),
    ]),
  );
  return Uint8List.fromList([
    ...box('ftyp', [...'M4A '.codeUnits, ...zeros(4)]),
    ...box('moov', [...audio, if (extraTrack) ...audio]),
    ...box('mdat', [marker, ...zeros(31)]),
  ]);
}

/// Synthetic annotations mirror the first catalog prompt for protocol tests.
Map<String, dynamic> fixtureReview(ShadowingRequest request) => {
      'requestId': request.requestId,
      'digest': request.digest,
      'version': request.version,
      'promptId': request.prompt.id,
      'modality': 'audio',
      'speech': true,
      'transcript': 'I was born and raised in a bustling coastal city',
      'observations': <String, dynamic>{
        'fidelity': {
          'signal': 'alignment',
          'finding': 'aligned',
          'excerpt': 'I was born',
          'startMs': 0,
          'endMs': 500,
        },
        'clarity': {
          'signal': 'articulation',
          'finding': 'unclear_ending',
          'excerpt': 'raised',
          'startMs': 610,
          'endMs': 820,
        },
        'rhythm': {
          'signal': 'pause',
          'finding': 'break',
          'excerpt': 'in a',
          'startMs': 850,
          'endMs': 1100,
        },
        'stress': {
          'signal': 'pitch',
          'finding': 'fall',
          'excerpt': 'coastal city',
          'startMs': 1300,
          'endMs': 1850,
        },
      },
    };
