/// Offline metadata audit of the existing repository Listening source only.
///
/// No network, Supabase access, answer text, source transcript, or media URL
/// is emitted. A structural candidate is not a reviewed or playable release.
import 'dart:convert';
import 'dart:io';

import 'package:studydeck_ai/features/skills/listening/data/listening_mock_data.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';

final _httpsReference = RegExp(r'^https://[^/?#@\s]+(?:/[^#\s]*)?$');
final _placeholderTranscript = RegExp(
  r'audio recorded for Cambridge|follow the audio carefully|topics covered:|audio stream:',
  caseSensitive: false,
);
final _singleLetter = RegExp(r'^[A-Za-z]$');
final _choiceCode = RegExp(r'^[A-Z]$');
final _optionLabel = RegExp(r'^[A-Z][.)]\s+\S');

/// Matches the response-shape constraints shared with the pending exact
/// Listening release. This does not prove the semantic answer is correct.
bool _structuralQuestion(ListeningQuestion question) {
  final answer = question.correctAnswer.trim();
  final alternatives = question.alternativeAnswers;
  if (question.questionText.trim().isEmpty ||
      answer.isEmpty ||
      answer.length > 120 ||
      alternatives.length > 20 ||
      alternatives.any((value) =>
          value.trim().isEmpty || value.trim().length > 120)) {
    return false;
  }
  final options = question.options;
  if (question.type == QuestionType.gapFill) {
    return options == null && !_singleLetter.hasMatch(answer);
  }
  // The two choice formats share the strict label/one-code shape. This
  // deliberately does not certify that a matching group is semantically valid.
  if (options == null ||
      options.length < 2 ||
      options.length > 26 ||
      !_choiceCode.hasMatch(answer)) {
    return false;
  }
  final codes = <String>{};
  for (final label in options) {
    if (label.length > 512 ||
        !_optionLabel.hasMatch(label) ||
        !codes.add(label.substring(0, 1))) {
      return false;
    }
  }
  return codes.contains(answer) &&
      alternatives.every(
          (value) => value.trim().toLowerCase() == answer.toLowerCase());
}

class _ExamMetadata {
  _ExamMetadata(ListeningTest test)
      : id = test.id,
        sections = test.sections.length,
        questions = test.sections
            .fold<int>(0, (sum, section) => sum + section.questions.length),
        structural = test.sections.fold<int>(
            0,
            (sum, section) =>
                sum + section.questions.where(_structuralQuestion).length),
        httpsReferences = test.sections.where((section) {
          final url = section.resolvedAudioUrl;
          return url != null && _httpsReference.hasMatch(url);
        }).length,
        substantialTranscripts = test.sections.where((section) {
          final transcript = section.fullTranscript.trim();
          return transcript.length >= 200 &&
              !_placeholderTranscript.hasMatch(transcript);
        }).length,
        complete = _completeNumbering(test);

  final String id;
  final int sections, questions, structural, httpsReferences;
  final int substantialTranscripts;
  final bool complete;

  static bool _completeNumbering(ListeningTest test) {
    if (test.sections.length != 4) return false;
    for (var part = 0; part < test.sections.length; part++) {
      final section = test.sections[part];
      if (section.partNumber != part + 1 || section.questions.length != 10) {
        return false;
      }
      for (var offset = 0; offset < section.questions.length; offset++) {
        if (section.questions[offset].questionNumber != part * 10 + offset + 1) {
          return false;
        }
      }
    }
    return true;
  }

  bool get fourHttpsReferences => sections == 4 && httpsReferences == 4;
  bool get fourSubstantialTranscripts =>
      sections == 4 && substantialTranscripts == 4;
  bool get allFortyStructural => complete && structural == 40;
  bool get completeMetadata =>
      allFortyStructural && fourHttpsReferences && fourSubstantialTranscripts;

  Map<String, Object> get structuralCandidate => {
        'id': id,
        'structural_questions': structural,
        'https_reference_count': httpsReferences,
        'substantial_transcript_count': substantialTranscripts,
      };
}

/// The returned values are deliberately restricted to counts and source exam
/// identifiers. No learner data, question text, keys, transcripts or URLs.
Map<String, Object> auditListeningReference(Iterable<ListeningTest> tests) {
  final exams = tests.map(_ExamMetadata.new).toList(growable: false);
  int count(bool Function(_ExamMetadata) predicate) =>
      exams.where(predicate).length;
  return {
    'scope': 'repository_source_metadata_only',
    'exam_count': exams.length,
    'section_count': exams.fold<int>(0, (sum, exam) => sum + exam.sections),
    'question_count': exams.fold<int>(0, (sum, exam) => sum + exam.questions),
    'complete_numbered_exams': count((exam) => exam.complete),
    'four_https_reference_exams': count((exam) => exam.fourHttpsReferences),
    'complete_four_https_reference_exams':
        count((exam) => exam.complete && exam.fourHttpsReferences),
    'four_substantial_transcript_exams':
        count((exam) => exam.fourSubstantialTranscripts),
    'four_https_and_four_transcript_exams': count(
        (exam) => exam.fourHttpsReferences && exam.fourSubstantialTranscripts),
    'forty_structural_candidates': exams
        .where((exam) => exam.allFortyStructural)
        .map((exam) => exam.structuralCandidate)
        .toList(growable: false),
    'complete_structural_media_metadata_candidates':
        count((exam) => exam.completeMetadata),
    'semantic_review_performed': false,
    'audio_playback_verified': false,
    'live_database_checked': false,
    'release_approval_asserted': false,
  };
}

void main() {
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(
    auditListeningReference(ListeningMockData.allTests),
  ));
}
