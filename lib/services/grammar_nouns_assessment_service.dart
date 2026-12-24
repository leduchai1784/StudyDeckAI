import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/storage/user_scope.dart';
import '../features/grammar/models/grammar_lesson_model.dart';
import 'assessment_service.dart';

/// Transport for the exact, separately enabled Nouns practice release.
/// It never falls back to a generic RPC, local answer key, or another lesson.
class GrammarNounsAssessmentService {
  GrammarNounsAssessmentService(this._client, {UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture();

  static const lessonId = 'grm_02_nouns';
  static const backend = 'grammar_nouns_v1';
  static const sectionCounts = {
    'grm-nouns_sub_1': 49,
    'grm-nouns_sub_2': 54,
    'grm-nouns_sub_3': 45,
    'grm-nouns_sub_4': 49,
    'grm-nouns_sub_5': 43,
    'grm-nouns_sub_6': 100,
  };
  static final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}  final UserLease _lease;

  static bool supports(String lesson, String section) =>
      lesson == lessonId && sectionCounts.containsKey(section);

  static bool _clean(Object? value) {
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key.toString()
            .replaceAll(RegExp('[^a-zA-Z0-9]'), '').toLowerCase();
        if (const {
          'correctindex', 'correctanswer', 'correctanswers', 'answer',
          'answerkey', 'acceptedanswers', 'alternativeanswers', 'iscorrect',
          'explanation', 'answerexplanation', 'transcript', 'fulltranscript',
          'transcriptevidence', 'targettext', 'targetword', 'rubric',
          'scoringrules',
        }.contains(key) || !_clean(entry.value)) {
          return false;
        }
      }
    } else if (value is List) {
      return value.every(_clean);
    }
    return true;
  }

  static String _questionSnapshot(List<GrammarQuestion> questions) =>
      jsonEncode([
        for (final q in questions) [q.id, q.questionText, q.options],
      ]);

  static void _requireExact(String lesson, GrammarSubTopic section) {
    if (!supports(lesson, section.id) ||
        section.questions.length != sectionCounts[section.id] ||
        section.questions.map((q) => q.id).toSet().length !=
            section.questions.length ||
        section.questions.any((q) =>
            q.id.isEmpty || q.options.length < 2 || q.hasAnswerKey)) {
      throw const FormatException('Invalid reference Grammar section');
    }
  }

  Future<Object?> _rpc(String rpc, Map<String, dynamic> params) async {
    _lease.validate(writing: true);
    final response = await _client.rpc(rpc, params: params);
    _lease.validate(writing: true);
    return response;
  }

  /// No credit for a lesson if the exact server release is unavailable or
  /// differs from the displayed public question IDs, text, options or order.
  Future<void> checkSection(String lesson, GrammarSubTopic section) async {
    _requireExact(lesson, section);
    final data = await _rpc('get_grammar_nouns_section', {
      'p_section': section.id,
    });
    if (data is! Map || data['id'] != section.id || !_clean(data)) {
      throw const FormatException('Invalid Grammar release projection');
    }
    final server = GrammarSubTopic.fromJson(Map<String, dynamic>.from(data));
    _requireExact(lesson, server);
    if (_questionSnapshot(server.questions) !=
        _questionSnapshot(section.questions)) {
      throw const FormatException('Grammar release content mismatch');
    }
  }

  Future<String> begin(String lesson, GrammarSubTopic section, String key) async {
    _requireExact(lesson, section);
    if (!_uuid.hasMatch(key)) {
      throw const FormatException('Invalid exact Grammar submission key');
    }
    final data = await _rpc('begin_grammar_nouns_attempt', {
      'p_section': section.id,
      'p_submission_key': key,
    });
    if (data is! Map || data.length != 2 ||
        data['attempt_id'] is! String ||
        !_uuid.hasMatch(data['attempt_id'] as String) ||
        data['total_questions'] != section.questions.length) {
      throw const FormatException('Invalid exact Grammar attempt');
    }
    return data['attempt_id'] as String;
  }

  Future<Map<String, dynamic>> submit(String lesson, GrammarSubTopic section,
      String attemptId, Map<String, String> answers) async {
    _requireExact(lesson, section);
    if (!_uuid.hasMatch(attemptId) ||
        answers.length != section.questions.length ||
        section.questions.any((q) {
          final value = answers[q.id];
          final index = value == null ? null : int.tryParse(value);
          return index == null || index < 0 || index >= q.options.length ||
              value != index.toString();
        })) {
      throw const FormatException('Incomplete Grammar answers');
    }
    final result = AssessmentService.validateOutcome(
      await _rpc('submit_grammar_nouns_answers', {
        'p_attempt_id': attemptId,
        'p_answers': answers,
      }),
    );
    if (result['result_id'] != attemptId ||
        result['total_questions'] != section.questions.length) {
      throw const FormatException('Mismatched exact Grammar score');
    }
    return result;
  }

  Future<Map<String, dynamic>> review(String lesson, GrammarSubTopic section,
      String attemptId, Map<String, String> answers) async {
    _requireExact(lesson, section);
    if (!_uuid.hasMatch(attemptId)) {
      throw const FormatException('Invalid exact Grammar attempt');
    }
    final data = await _rpc('get_grammar_nouns_review', {
      'p_attempt_id': attemptId,
    });
    if (data is! Map || data.length != 4 ||
        data['attempt_id'] != attemptId ||
        data['questions'] is! Map || data['transcripts'] is! Map ||
        (data['transcripts'] as Map).isNotEmpty ||
        data['submitted_answers'] is! Map) {
      throw const FormatException('Invalid exact Grammar review');
    }
    final reviewed = data['questions'] as Map;
    final submitted = data['submitted_answers'] as Map;
    if (reviewed.length != section.questions.length ||
        submitted.length != answers.length ||
        answers.length != section.questions.length ||
        section.questions.any((q) {
          final item = reviewed[q.id];
          if (item is! Map || item.length != 2 ||
              item['answer'] is! String || item['explanation'] is! String ||
              submitted[q.id] != answers[q.id]) {
            return true;
          }
          final raw = item['answer'] as String;
          final index = int.tryParse(raw);
          return index == null || index < 0 || index >= q.options.length ||
              raw != index.toString();
        })) {
      throw const FormatException('Mismatched Grammar review');
    }
    return Map<String, dynamic>.from(data);
  }
}
);
  final SupabaseClient _client;
  final UserLease _lease;

  static bool supports(String lesson, String section) =>
      lesson == lessonId && sectionCounts.containsKey(section);

  static bool _clean(Object? value) {
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key.toString()
            .replaceAll(RegExp('[^a-zA-Z0-9]'), '').toLowerCase();
        if (const {
          'correctindex', 'correctanswer', 'correctanswers', 'answer',
          'answerkey', 'acceptedanswers', 'alternativeanswers', 'iscorrect',
          'explanation', 'answerexplanation', 'transcript', 'fulltranscript',
          'transcriptevidence', 'targettext', 'targetword', 'rubric',
          'scoringrules',
        }.contains(key) || !_clean(entry.value)) {
          return false;
        }
      }
    } else if (value is List) {
      return value.every(_clean);
    }
    return true;
  }

  static String _questionSnapshot(List<GrammarQuestion> questions) =>
      jsonEncode([
        for (final q in questions) [q.id, q.questionText, q.options],
      ]);

  static void _requireExact(String lesson, GrammarSubTopic section) {
    if (!supports(lesson, section.id) ||
        section.questions.length != sectionCounts[section.id] ||
        section.questions.map((q) => q.id).toSet().length !=
            section.questions.length ||
        section.questions.any((q) =>
            q.id.isEmpty || q.options.length < 2 || q.hasAnswerKey)) {
      throw const FormatException('Invalid reference Grammar section');
    }
  }

  Future<Object?> _rpc(String rpc, Map<String, dynamic> params) async {
    _lease.validate(writing: true);
    final response = await _client.rpc(rpc, params: params);
    _lease.validate(writing: true);
    return response;
  }

  /// No credit for a lesson if the exact server release is unavailable or
  /// differs from the displayed public question IDs, text, options or order.
  Future<void> checkSection(String lesson, GrammarSubTopic section) async {
    _requireExact(lesson, section);
    final data = await _rpc('get_grammar_nouns_section', {
      'p_section': section.id,
    });
    if (data is! Map || data['id'] != section.id || !_clean(data)) {
      throw const FormatException('Invalid Grammar release projection');
    }
    final server = GrammarSubTopic.fromJson(Map<String, dynamic>.from(data));
    _requireExact(lesson, server);
    if (_questionSnapshot(server.questions) !=
        _questionSnapshot(section.questions)) {
      throw const FormatException('Grammar release content mismatch');
    }
  }

  Future<String> begin(String lesson, GrammarSubTopic section, String key) async {
    _requireExact(lesson, section);
    final data = await _rpc('begin_grammar_nouns_attempt', {
      'p_section': section.id,
      'p_submission_key': key,
    });
    if (data is! Map || data.length != 2 ||
        data['attempt_id'] is! String ||
        (data['attempt_id'] as String).isEmpty ||
        data['total_questions'] != section.questions.length) {
      throw const FormatException('Invalid exact Grammar attempt');
    }
    return data['attempt_id'] as String;
  }

  Future<Map<String, dynamic>> submit(String lesson, GrammarSubTopic section,
      String attemptId, Map<String, String> answers) async {
    _requireExact(lesson, section);
    if (answers.length != section.questions.length ||
        section.questions.any((q) {
          final value = answers[q.id];
          final index = value == null ? null : int.tryParse(value);
          return index == null || index < 0 || index >= q.options.length ||
              value != index.toString();
        })) {
      throw const FormatException('Incomplete Grammar answers');
    }
    final result = AssessmentService.validateOutcome(
      await _rpc('submit_grammar_nouns_answers', {
        'p_attempt_id': attemptId,
        'p_answers': answers,
      }),
    );
    if (result['result_id'] != attemptId ||
        result['total_questions'] != section.questions.length) {
      throw const FormatException('Mismatched exact Grammar score');
    }
    return result;
  }

  Future<Map<String, dynamic>> review(String lesson, GrammarSubTopic section,
      String attemptId, Map<String, String> answers) async {
    _requireExact(lesson, section);
    final data = await _rpc('get_grammar_nouns_review', {
      'p_attempt_id': attemptId,
    });
    if (data is! Map || data.length != 4 ||
        data['attempt_id'] != attemptId ||
        data['questions'] is! Map || data['transcripts'] is! Map ||
        (data['transcripts'] as Map).isNotEmpty ||
        data['submitted_answers'] is! Map) {
      throw const FormatException('Invalid exact Grammar review');
    }
    final reviewed = data['questions'] as Map;
    final submitted = data['submitted_answers'] as Map;
    if (reviewed.length != section.questions.length ||
        submitted.length != answers.length ||
        answers.length != section.questions.length ||
        section.questions.any((q) {
          final item = reviewed[q.id];
          if (item is! Map || item.length != 2 ||
              item['answer'] is! String || item['explanation'] is! String ||
              submitted[q.id] != answers[q.id]) {
            return true;
          }
          final raw = item['answer'] as String;
          final index = int.tryParse(raw);
          return index == null || index < 0 || index >= q.options.length ||
              raw != index.toString();
        })) {
      throw const FormatException('Mismatched Grammar review');
    }
    return Map<String, dynamic>.from(data);
  }
}
