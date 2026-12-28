import 'dart:math';

import '../../../core/storage/user_scope.dart';
import '../../../core/utils/writing_practice_word_count.dart';
import '../../skills/writing/models/writing_model.dart';
import 'ai_error.dart';
import 'ai_gateway.dart';
import 'ai_response.dart';

class WritingRubricCriterion {
  const WritingRubricCriterion({
    required this.id,
    required this.label,
    required this.score,
    required this.evidence,
    required this.feedback,
  });
  final String id, label, evidence, feedback;
  final double score;
}

/// A formative Task 2 estimate, never an official IELTS result or saved
/// learner proficiency. Its average is derived only from all four validated
/// rubric scores, not asserted independently by a model.
class WritingRubricFeedback {
  WritingRubricFeedback({
    required this.promptId,
    required this.wordCount,
    required this.practiceEstimate,
    required List<WritingRubricCriterion> criteria,
    required List<WritingLineCorrection> corrections,
    required this.generalFeedback,
  })  : criteria = List.unmodifiable(criteria),
        corrections = List.unmodifiable(corrections);

  static const notice = 'Ước tính luyện tập theo tiêu chí, không phải điểm IELTS chính thức.';
  final String promptId, generalFeedback;
  final int wordCount;
  final double practiceEstimate;
  final List<WritingRubricCriterion> criteria;
  final List<WritingLineCorrection> corrections;
}

/// Task 2 contract. The normal adapter stays disabled; an explicitly gated
/// pilot routes to its dedicated endpoint, never to existing chat.
class WritingRubricAdapter {
  WritingRubricAdapter({UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture(),
        _gateway = const AiGateway.disabled();

  WritingRubricAdapter.pilot({UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture(),
        _gateway = AiGateway.supabaseWritingRubric();

  WritingRubricAdapter.forTesting({
    required AiGateway gateway,
    UserScope? scope,
  })  : _lease = (scope ?? UserScope.instance).capture(),
        _gateway = gateway;

  static const operation = 'writing_rubric_v1';
  static const rubricVersion = 'studydeck-writing-task2-v1';
  static const _labels = {
    'task_response': 'Task Response',
    'coherence': 'Coherence & Cohesion',
    'lexical': 'Lexical Resource',
    'grammar': 'Grammatical Range & Accuracy',
  };
  final UserLease _lease;
  final AiGateway _gateway;
  bool _evaluating = false;
  bool get isAvailable => _gateway.isAvailable && _lease.isCurrent &&
      _lease.owner != null;

  Future<WritingRubricFeedback> evaluate({
    required WritingPrompt prompt,
    required String essay,
  }) async {
    _validateLease();
    if (_lease.owner == null) {
      throw const AiException(AiErrorCode.unauthorized);
    }
    if (!_gateway.isAvailable) {
      throw const AiException(AiErrorCode.serviceUnavailable);
    }
    if (_evaluating) {
      throw const AiException(AiErrorCode.cancelled);
    }
    final text = essay.trim();
    // Keep the published whitespace-token wire count unchanged, but only
    // letter-containing tokens may satisfy the minimum-text preflight.
    final words = text.isEmpty ? 0 : text.split(RegExp(r'\s+')).length;
    final practiceWords = countWritingPracticeWords(text);
    if (prompt.taskType != WritingTaskType.task2 ||
        prompt.imageUrl?.trim().isNotEmpty == true ||
        prompt.id.trim().isEmpty ||
        prompt.id.length > 160 ||
        prompt.promptText.trim().isEmpty ||
        prompt.promptText.length > 4000 ||
        prompt.minWords < 1 ||
        practiceWords < max(250, prompt.minWords) ||
        text.length > 16000) {
      throw const AiException(AiErrorCode.insufficientContext);
    }
    final requestId = _newRequestId();
    _evaluating = true;
    try {
      final output = await _gateway.request(operation, {
        'request_id': requestId,
        'rubric_version': rubricVersion,
        'prompt_id': prompt.id,
        'task_type': 'task2',
        'prompt_text': prompt.promptText,
        'essay_text': text,
        'word_count': words,
      });
      _validateLease();
      return _parse(output,
          promptId: prompt.id, requestId: requestId, text: text, words: words);
    } finally {
      _evaluating = false;
    }
  }

  void _validateLease() {
    if (!_lease.isCurrent) {
      throw const AiException(AiErrorCode.cancelled);
    }
  }

  static String _newRequestId() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256)
        .toRadixString(16).padLeft(2, '0')).join();
  }

  static void _require(bool valid) {
    if (!valid) throw const AiException(AiErrorCode.invalidResponse);
  }

  static String _boundedText(
      Map<String, dynamic> value, String key, int maxLength,
      {int minLength = 1}) {
    final text = AiResponse.text(value, key);
    // The server requires canonical strings. Never trim a provider quote
    // into a different string that happens to occur in the draft.
    _require(value[key] == text &&
        text.length >= minLength && text.length <= maxLength);
    return text;
  }

  static bool _keys(Map<String, dynamic> value, Set<String> expected) =>
      value.length == expected.length && expected.containsAll(value.keys);

  static WritingRubricFeedback _parse(
    Map<String, dynamic> data, {
    required String promptId,
    required String requestId,
    required String text,
    required int words,
  }) {
    _require(_keys(data, {
          'request_id',
          'prompt_id',
          'task_type',
          'rubric_version',
          'assessment_kind',
          'criteria',
          'line_corrections',
          'general_feedback',
        }) &&
        data['request_id'] == requestId &&
        data['prompt_id'] == promptId &&
        data['task_type'] == 'task2' &&
        data['rubric_version'] == rubricVersion &&
        data['assessment_kind'] == 'practice_estimate');
    final rows = AiResponse.objects(data, 'criteria');
    _require(rows.length == 4);
    final scores = <String, WritingRubricCriterion>{};
    for (final row in rows) {
      _require(_keys(row, {'id', 'score', 'evidence', 'feedback'}));
      final id = AiResponse.text(row, 'id');
      _require(row['id'] == id &&
          _labels.containsKey(id) && !scores.containsKey(id));
      final score = AiResponse.score(row, 'score', min: 1, max: 9);
      _require(score * 2 == (score * 2).roundToDouble());
      final excerpt = _boundedText(row, 'evidence', 300, minLength: 8);
      _require(text.contains(excerpt));
      scores[id] = WritingRubricCriterion(
          id: id,
          label: _labels[id]!,
          score: score,
          evidence: excerpt,
          feedback: _boundedText(row, 'feedback', 600));
    }
    _require(scores.length == _labels.length);
    final ordered = [for (final id in _labels.keys) scores[id]!];
    final mean = ordered.fold<double>(0, (sum, criterion) => sum + criterion.score) /
        ordered.length;
    final estimate = (mean * 2).round() / 2.0;

    final correctionRows = AiResponse.objects(data, 'line_corrections');
    _require(correctionRows.length <= 8);
    final corrected = <String>{};
    final corrections = <WritingLineCorrection>[];
    for (final row in correctionRows) {
      _require(_keys(row, {'original_sentence', 'corrected_sentence', 'explanation'}));
      final original = _boundedText(row, 'original_sentence', 300);
      final replacement = _boundedText(row, 'corrected_sentence', 400);
      _require(text.contains(original) &&
          corrected.add(original) && replacement != original);
      corrections.add(WritingLineCorrection(
          originalSentence: original,
          correctedSentence: replacement,
          explanation: _boundedText(row, 'explanation', 600)));
    }
    return WritingRubricFeedback(
        promptId: promptId,
        wordCount: words,
        practiceEstimate: estimate,
        criteria: ordered,
        corrections: corrections,
        generalFeedback: _boundedText(data, 'general_feedback', 1200));
  }
}
