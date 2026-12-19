import 'dart:collection';

import '../../../services/assessment_service.dart';
import '../models/grammar_lesson_model.dart';

/// One instance per lesson subtopic. Review practice gets its own local instance.
class GrammarQuizController {
  GrammarQuizController(List<GrammarQuestion> questions, {required this.cloud})
      : _questions = List.unmodifiable(questions);

  final List<GrammarQuestion> _questions;
  final bool cloud;
  final _answers = <int, int>{};
  final _checked = <int, GrammarQuestion>{};
  int _index = 0;
  int get index => _index;
  Map<int, int> get answers => UnmodifiableMapView(_answers);
  int get checkedCount => _checked.length;
  bool get complete =>
      _questions.isNotEmpty && checkedCount == _questions.length;
  bool get filled =>
      _questions.isNotEmpty && _answers.length == _questions.length;
  int get correctCount => _checked.entries
      .where((e) => _answers[e.key] == e.value.correctIndex)
      .length;
  double get progress => _questions.isEmpty
      ? 0
      : (cloud ? _answers.length : checkedCount) / _questions.length;
  GrammarQuestion? feedback(int i) => _checked[i];
  int get firstMissing => _questions.asMap().keys.firstWhere(
        (i) => cloud ? !_answers.containsKey(i) : !_checked.containsKey(i),
        orElse: () => _questions.length,
      );

  bool _busy = false;
  bool get busy => _busy;
  String? _key;
  String? _attempt;
  String? get attemptId => complete ? _attempt : null;
  bool _submitted = false;
  bool get locked => _key != null;
  bool get canSelect =>
      _questions.isNotEmpty &&
      !locked &&
      !_checked.containsKey(index) &&
      (cloud || _questions[index].hasAnswerKey);

  void goTo(int i) {
    if (!busy && i >= 0 && i < _questions.length) _index = i;
  }

  void select(int option) {
    if (canSelect && option >= 0 && option < _questions[index].options.length) {
      _answers[index] = option;
    }
  }

  bool check() {
    if (cloud || !canSelect || !_answers.containsKey(index)) return false;
    _checked[index] = _questions[index];
    return true;
  }

  /// Freeze selections before the first await. Reuse the same key and payload
  /// on ambiguous transport failures. Once acknowledged, only retry review.
  Future<bool> submit(
    AssessmentService service,
    String lessonId,
    String unitId,
  ) async {
    if (!cloud || busy || complete || !filled) return false;
    final payload = <String, String>{
      for (final e in _answers.entries)
        _questions[e.key].id: e.value.toString(),
    };
    if (payload.length != _questions.length ||
        payload.keys.any((id) => id.trim().isEmpty)) {
      throw const FormatException('Invalid grammar question IDs');
    }
    _busy = true;
    try {
      final key = _key ??= AssessmentService.submissionKey();
      final attempt = _attempt ??= await service.beginAttempt(
        'grammar',
        lessonId,
        key,
        unitId: unitId,
      );
      if (!_submitted) {
        await service.submitAnswers(attempt, payload);
        _submitted = true;
      }
      final review = await service.getReview(attempt);
      final items = review['questions'];
      final validated = <int, GrammarQuestion>{};
      for (final (i, q) in _questions.indexed) {
        final item = items is Map ? items[q.id] : null;
        final answer =
            item is Map ? int.tryParse(item['answer'].toString()) : null;
        if (item is! Map ||
            answer == null ||
            answer < 0 ||
            answer >= q.options.length) {
          throw const FormatException('Invalid grammar review');
        }
        validated[i] = GrammarQuestion(
          id: q.id,
          questionText: q.questionText,
          options: q.options,
          correctIndex: answer,
          explanation: item['explanation'] as String? ?? '',
        );
      }
      _checked.addAll(validated);
      _index = 0;
      return true;
    } finally {
      _busy = false;
    }
  }
}
