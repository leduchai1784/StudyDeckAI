import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';

IpaPracticeAttempt attempt(String id, int day,
        {bool completed = true, bool zero = false, String? parentId}) =>
    IpaPracticeAttempt(
      id: id,
      categoryId: 'pair',
      questionIds: const ['q1', 'q2'],
      answers: completed
          ? {'q1': zero ? 'bed' : 'bad', 'q2': 'bad'}
          : const {'q1': 'bad'},
      targetWords: const {'q1': 'bad', 'q2': 'bed'},
      cursor: completed ? 1 : 0,
      startedAt: DateTime.utc(2026, 12, day),
      completedAt: completed ? DateTime.utc(2026, 12, day, 1) : null,
      parentId: parentId,
    );

Map<String, dynamic> entry(IpaPracticeAttempt attempt,
        {bool conflict = false}) =>
    {
      'state': attempt.toJson(),
      'revision': 0,
      'operation_id': 'op-${attempt.id}',
      'pending': true,
      'conflict': conflict,
    };
