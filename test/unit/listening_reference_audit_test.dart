import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_mock_data.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';

import '../../tool/audit_listening_reference.dart';

const _syntheticAnswer = 'SYNTHETIC_PRIVATE_KEY';
const _syntheticTranscript =
    'Synthetic text for the metadata-only fixture. This is not an original '
    'recording or a transcript of any real exam. It deliberately exceeds the '
    'minimum transcript length used by the pending release audit, without '
    'claiming that the content is semantically verified or licensed media.';

ListeningTest _fixture({
  String id = 'fixture',
  bool placeholder = false,
  bool missingAudio = false,
  int? invalidQuestion,
  bool embeddedAudio = false,
  bool duplicateNumber = false,
}) {
  return ListeningTest(
    id: id,
    title: 'Synthetic exam',
    subtitle: '',
    bandTarget: '',
    durationMinutes: 30,
    sections: [
      for (var part = 1; part <= 4; part++)
        ListeningSection(
          partNumber: part,
          sectionTitle: 'Synthetic section',
          sectionInstruction: 'Synthetic instruction',
          fullTranscript: embeddedAudio
              ? 'Audio stream: https://fixture.invalid/$part'
              : placeholder
                  ? 'Audio recorded for Cambridge. Topics covered: fixture.'
                  : _syntheticTranscript,
          audioUrl: missingAudio || embeddedAudio
              ? null
              : 'https://fixture.invalid/$part',
          questions: [
            for (var number = (part - 1) * 10 + 1;
                number <= part * 10;
                number++)
              ListeningQuestion(
                questionNumber: duplicateNumber && number == 40 ? 39 : number,
                type: number.isOdd
                    ? QuestionType.gapFill
                    : number % 4 == 0
                        ? QuestionType.matching
                        : QuestionType.multipleChoice,
                questionText: 'Synthetic prompt',
                options: number.isOdd
                    ? null
                    : invalidQuestion == number && number == 4
                        ? ['A. First', 'A. Duplicate']
                        : ['A. First', 'B. Second'],
                correctAnswer: number.isOdd
                    ? invalidQuestion == number && number == 1
                        ? 'Z'
                        : _syntheticAnswer
                    : invalidQuestion == number && number == 2
                        ? 'C'
                        : 'A',
                alternativeAnswers: invalidQuestion == number && number == 6
                    ? ['B']
                    : const [],
                explanation: 'Synthetic explanation',
                audioTimestampSeconds: 0,
                transcriptEvidence: 'Synthetic evidence',
              ),
          ],
        ),
    ],
  );
}

void main() {
  test('complete metadata is not release or media verification', () {
    final report = auditListeningReference([_fixture()]);
    expect(report['exam_count'], 1);
    expect(report['section_count'], 4);
    expect(report['question_count'], 40);
    expect(report['complete_numbered_exams'], 1);
    expect(report['forty_structural_candidates'], [
      {
        'id': 'fixture',
        'structural_questions': 40,
        'https_reference_count': 4,
        'substantial_transcript_count': 4,
      },
    ]);
    expect(report['complete_structural_media_metadata_candidates'], 1);
    expect(report['semantic_review_performed'], isFalse);
    expect(report['audio_playback_verified'], isFalse);
    expect(report['live_database_checked'], isFalse);
    expect(report['release_approval_asserted'], isFalse);
    final encoded = jsonEncode(report);
    expect(encoded, isNot(contains(_syntheticAnswer)));
    expect(encoded, isNot(contains('https://')));
    expect(encoded, isNot(contains(_syntheticTranscript)));
  });

  test('reference URL and substantial transcript are independent gates', () {
    final report = auditListeningReference([
      _fixture(id: 'embedded-reference', embeddedAudio: true),
      _fixture(id: 'placeholder-reference', placeholder: true),
      _fixture(id: 'only-transcript', missingAudio: true),
    ]);
    expect(report['complete_numbered_exams'], 3);
    expect(report['four_https_reference_exams'], 2);
    expect(report['four_substantial_transcript_exams'], 1);
    expect(report['four_https_and_four_transcript_exams'], 0);
    expect(report['complete_structural_media_metadata_candidates'], 0);
    expect(report['forty_structural_candidates'], hasLength(3));
  });

  test('ambiguous response shape and duplicate numbering reject candidates', () {
    final report = auditListeningReference([
      // Each invalid response is isolated into its own otherwise-valid exam.
      for (final invalid in [1, 2, 4, 6])
        _fixture(id: 'invalid-$invalid', invalidQuestion: invalid),
      _fixture(id: 'duplicate', duplicateNumber: true),
    ]);
    expect(report['question_count'], 200);
    expect(report['complete_numbered_exams'], 4);
    expect(report['forty_structural_candidates'], isEmpty);
    expect(report['complete_structural_media_metadata_candidates'], 0);
  });

  test('repository Listening aggregate, no candidate clears both media gates', () {
    final report = auditListeningReference(ListeningMockData.allTests);
    expect(report, {
      'scope': 'repository_source_metadata_only',
      'exam_count': 41,
      'section_count': 164,
      'question_count': 1636,
      'complete_numbered_exams': 40,
      'four_https_reference_exams': 31,
      'complete_four_https_reference_exams': 30,
      'four_substantial_transcript_exams': 10,
      'four_https_and_four_transcript_exams': 0,
      'forty_structural_candidates': [
        {
          'id': 'cam17_test3',
          'structural_questions': 40,
          'https_reference_count': 4,
          'substantial_transcript_count': 0,
        },
      ],
      'complete_structural_media_metadata_candidates': 0,
      'semantic_review_performed': false,
      'audio_playback_verified': false,
      'live_database_checked': false,
      'release_approval_asserted': false,
    });
    // Evidence in CI is the aggregate only, never a key, URL or transcript.
    final encoded = jsonEncode(report);
    expect(encoded, isNot(contains('https://')));
    debugPrint(encoded);
  });
}
