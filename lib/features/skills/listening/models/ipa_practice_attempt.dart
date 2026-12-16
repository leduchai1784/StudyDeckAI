import 'dart:math';

import 'dictation_model.dart';

String newIpaPracticeId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// Practice responses retain the target snapshot from the start of the attempt.
class IpaPracticeAttempt {
  IpaPracticeAttempt({
    required this.id,
    required this.categoryId,
    required List<String> questionIds,
    required Map<String, String> answers,
    required Map<String, String> targetWords,
    required this.cursor,
    required this.startedAt,
    this.completedAt,
    this.parentId,
  })  : questionIds = List.unmodifiable(questionIds),
        answers = Map.unmodifiable(answers),
        targetWords = Map.unmodifiable(targetWords) {
    if (id.isEmpty ||
        categoryId.isEmpty ||
        questionIds.isEmpty ||
        questionIds.length > 100 ||
        questionIds.toSet().length != questionIds.length ||
        questionIds.any((id) => id.isEmpty) ||
        cursor < 0 ||
        cursor >= questionIds.length ||
        targetWords.length != questionIds.length ||
        questionIds.any((id) => targetWords[id]?.isNotEmpty != true) ||
        answers.keys.any((id) => !questionIds.contains(id)) ||
        answers.values.any((word) => word.isEmpty) ||
        answers.length < cursor ||
        answers.length > cursor + 1 ||
        questionIds.take(cursor).any((id) => !answers.containsKey(id)) ||
        (answers.length == cursor + 1 &&
            !answers.containsKey(questionIds[cursor])) ||
        (completedAt != null &&
            (answers.length != questionIds.length ||
                cursor != questionIds.length - 1))) {
      throw const FormatException('Invalid IPA practice state');
    }
  }

  factory IpaPracticeAttempt.start(IpaMinimalPairCategory pair,
          {List<String>? questionIds, String? parentId}) =>
      IpaPracticeAttempt(
        id: newIpaPracticeId(),
        categoryId: pair.id,
        questionIds: questionIds ?? pair.questions.map((q) => q.id).toList(),
        answers: const {},
        targetWords: {
          for (final q in pair.questions)
            if (questionIds == null || questionIds.contains(q.id))
              q.id: q.targetWord
        },
        cursor: 0,
        startedAt: DateTime.now().toUtc(),
        parentId: parentId,
      );

  final String id, categoryId;
  final List<String> questionIds;
  final Map<String, String> answers;
  final Map<String, String> targetWords;
  final int cursor;
  final DateTime startedAt;
  final DateTime? completedAt;
  final String? parentId;
  bool get completed => completedAt != null;
  String get currentId => questionIds[cursor];
  String? get selectedWord => answers[currentId];

  bool matches(IpaMinimalPairCategory pair) =>
      pair.id == categoryId &&
      questionIds.every((id) => pair.questions.any((q) =>
          q.id == id &&
          q.targetWord == targetWords[id] &&
          (answers[id] == null ||
              answers[id] == q.wordA ||
              answers[id] == q.wordB)));

  List<IpaQuestion> missed(IpaMinimalPairCategory pair) => pair.questions
      .where((q) =>
          answers.containsKey(q.id) && answers[q.id] != targetWords[q.id])
      .toList();
  int correct(IpaMinimalPairCategory pair) => answers.entries
      .where((answer) => answer.value == targetWords[answer.key])
      .length;

  IpaPracticeAttempt answer(IpaQuestion question, String word) {
    if (completed ||
        selectedWord != null ||
        question.id != currentId ||
        (word != question.wordA && word != question.wordB)) {
      throw StateError('IPA answer is locked or invalid');
    }
    return _copy(answers: {...answers, question.id: word});
  }

  IpaPracticeAttempt next() {
    if (completed || selectedWord == null) {
      throw StateError('Answer before continuing');
    }
    return cursor + 1 == questionIds.length
        ? _copy(completedAt: DateTime.now().toUtc())
        : _copy(cursor: cursor + 1);
  }

  IpaPracticeAttempt fork() => IpaPracticeAttempt(
      id: newIpaPracticeId(),
      categoryId: categoryId,
      questionIds: questionIds,
      answers: answers,
      targetWords: targetWords,
      cursor: cursor,
      startedAt: startedAt,
      completedAt: completedAt,
      parentId: parentId);

  IpaPracticeAttempt _copy(
          {Map<String, String>? answers, int? cursor, DateTime? completedAt}) =>
      IpaPracticeAttempt(
          id: id,
          categoryId: categoryId,
          questionIds: questionIds,
          answers: answers ?? this.answers,
          cursor: cursor ?? this.cursor,
          targetWords: targetWords,
          startedAt: startedAt,
          completedAt: completedAt ?? this.completedAt,
          parentId: parentId);

  Map<String, Object?> toJson() => {
        'schemaVersion': 1,
        'id': id,
        'categoryId': categoryId,
        'questionIds': questionIds,
        'answers': answers,
        'targetWords': targetWords,
        'cursor': cursor,
        'startedAt': startedAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
        'parentId': parentId,
      };

  factory IpaPracticeAttempt.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != 1) {
      throw const FormatException('Unknown IPA version');
    }
    return IpaPracticeAttempt(
      id: json['id'] as String,
      categoryId: json['categoryId'] as String,
      questionIds: (json['questionIds'] as List).cast<String>(),
      answers: Map<String, String>.from(json['answers'] as Map),
      targetWords: Map<String, String>.from(json['targetWords'] as Map),
      cursor: json['cursor'] as int,
      startedAt: DateTime.parse(json['startedAt'] as String).toUtc(),
      completedAt: json['completedAt'] == null
          ? null
          : DateTime.parse(json['completedAt'] as String).toUtc(),
      parentId: json['parentId'] as String?,
    );
  }
}
