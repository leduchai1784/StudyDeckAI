import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/grammar/controllers/grammar_quiz_controller.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/services/assessment_service.dart';

GrammarQuestion question(String id, int answer) => GrammarQuestion(
      id: id,
      questionText: id,
      options: const ['a', 'b'],
      correctIndex: answer,
      explanation: 'local',
    );

class _Assessment extends Fake implements AssessmentService {
  final begin = Completer<String>();
  final keys = <String>[];
  final submissions = <Map<String, String>>[];
  int reviews = 0;

  @override
  Future<String> beginAttempt(
    String kind,
    String resourceId,
    String key, {
    String? unitId,
  }) {
    keys.add(key);
    return begin.future;
  }

  @override
  Future<Map<String, dynamic>> submitAnswers(
    String attemptId,
    Map<String, String> answers,
  ) async {
    expect(attemptId, 'attempt');
    submissions.add(answers);
    if (submissions.length == 1) throw TimeoutException('lost acknowledgement');
    return {};
  }

  @override
  Future<Map<String, dynamic>> getReview(String attemptId) async {
    reviews++;
    return {
      'questions': {
        'one': {'answer': '0'},
        'two': {'answer': reviews == 1 ? '2' : '1'},
      },
    };
  }
}

void main() {
  test(
    'local drafts survive jumps, only checks count and practice is independent',
    () {
      final quiz = GrammarQuizController([
        question('one', 0),
        question('two', 1),
      ], cloud: false);
      expect(quiz.check(), isFalse);
      quiz.select(0);
      quiz.select(1);
      quiz.goTo(1);
      quiz.select(1);
      expect(quiz.filled, isTrue);
      expect(quiz.progress, 0);
      expect(quiz.feedback(0), isNull);
      expect(quiz.check(), isTrue);
      expect(quiz.progress, .5);
      expect(quiz.firstMissing, 0);
      quiz.goTo(0);
      expect(quiz.answers[0], 1);
      expect(quiz.check(), isTrue);
      expect(quiz.check(), isFalse);
      quiz.select(0);
      expect(quiz.complete, isTrue);
      final practice = GrammarQuizController([quiz.feedback(0)!], cloud: false);
      practice.select(0);
      practice.check();
      expect(practice.correctCount, 1);
      expect(quiz.correctCount, 1);
      expect(quiz.answers[0], 1);
      expect(() => quiz.answers[0] = 0, throwsUnsupportedError);
    },
  );

  test(
    'missing keys, empty quizzes and duplicate Cloud IDs never score',
    () async {
      final local = GrammarQuizController([question('one', -1)], cloud: false);
      local.select(0);
      expect(local.check(), isFalse);
      expect(GrammarQuizController([], cloud: false).complete, isFalse);
      final service = _Assessment();
      final quiz = GrammarQuizController([
        question('one', -1),
        question('one', -1),
      ], cloud: true);
      quiz.select(0);
      quiz.goTo(1);
      quiz.select(1);
      await expectLater(
        quiz.submit(service, 'lesson', 'unit'),
        throwsFormatException,
      );
      expect(service.keys, isEmpty);
    },
  );

  test(
      'Cloud locks before await, replays lost ack and retries invalid review atomically',
      () async {
    final service = _Assessment();
    final quiz = GrammarQuizController([
      question('one', 0),
      question('two', -1),
    ], cloud: true);
    Future<bool> submit() => quiz.submit(service, 'lesson', 'unit');
    quiz.select(1);
    expect(quiz.check(), isFalse);
    expect(await submit(), isFalse);
    quiz.goTo(1);
    quiz.select(1);
    final pending = submit();
    expect(await submit(), isFalse);
    quiz.select(0);
    service.begin.complete('attempt');
    await expectLater(pending, throwsA(isA<TimeoutException>()));
    quiz.select(0);
    await expectLater(submit(), throwsFormatException);
    expect(quiz.checkedCount, 0);
    expect(quiz.attemptId, isNull);
    expect(quiz.feedback(0), isNull);
    expect(await submit(), isTrue);
    expect(await submit(), isFalse);
    expect(service.keys, hasLength(1));
    expect(service.submissions, [
      for (int i = 0; i < 2; i++) {'one': '1', 'two': '1'},
    ]);
    expect(service.reviews, 2);
    expect(quiz.attemptId, "attempt");
    expect(quiz.index, 0);
    expect(quiz.correctCount, 1);
    expect(quiz.complete, isTrue);
  });
}
