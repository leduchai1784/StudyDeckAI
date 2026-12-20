import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/storage/user_scope.dart';

/// Answers-only transport. The server derives owner, score and review eligibility.
class AssessmentService {
  AssessmentService(this._client, {UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture();

  final SupabaseClient _client;
  final UserLease _lease;

  Future<List<Map<String, dynamic>>> listAssessments(String kind,
      {int offset = 0}) async {
    _lease.validate();
    final response = await _client.rpc('list_server_assessments', params: {
      'p_kind': kind,
      'p_offset': offset,
      'p_limit': 20,
    });
    _lease.validate();
    if (response is! List) {
      throw const FormatException('Invalid assessment catalog');
    }
    return response.map((r) => Map<String, dynamic>.from(r as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> listReadingQaAssessments({
    int offset = 0,
  }) async {
    _lease.validate(writing: true);
    final response = await _client.rpc('list_reading_qa_assessments', params: {
      'p_offset': offset,
      'p_limit': 20,
    });
    _lease.validate(writing: true);
    if (response is! List ||
        response.any((row) =>
            row is! Map ||
            row.length != 3 ||
            row['id'] is! String ||
            row['title'] is! String ||
            row['total_questions'] is! int ||
            (row['total_questions'] as int) < 1)) {
      throw const FormatException('Invalid Reading QA catalog');
    }
    return response.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Future<Map<String, dynamic>> getContent(String kind, String resourceId) =>
      _loadContent('get_server_assessment', kind, resourceId, {
        'p_kind': kind,
        'p_resource_id': resourceId,
      });

  Future<Map<String, dynamic>> getFullReadingContent(String testId) =>
      _loadContent('get_reading_full_exam', 'reading', testId, {
        'p_test_id': testId,
      }, writing: true);

  Future<Map<String, dynamic>> _loadContent(
      String rpc, String kind, String resourceId, Map<String, dynamic> params,
      {bool writing = false}) async {
    _lease.validate(writing: writing);
    final response = await _client.rpc(rpc, params: params);
    _lease.validate(writing: writing);
    if (response is! Map ||
        response['resource_id'] != resourceId ||
        response['kind'] != kind ||
        response['questions'] is! List ||
        response['sections'] is! List ||
        !_publicContent(response)) {
      throw const FormatException('Invalid public assessment');
    }
    return Map<String, dynamic>.from(response);
  }

  static bool _publicContent(Object? value) {
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key
            .toString()
            .replaceAll(RegExp('[^a-zA-Z0-9]'), '')
            .toLowerCase();
        if (const {
              'answer',
              'correctanswer',
              'correctindex',
              'answerkey',
              'alternatives',
              'alternativeanswers',
              'explanation',
              'transcript',
              'fulltranscript',
              'transcriptevidence',
              'targettext',
              'targetword'
            }.contains(key) ||
            !_publicContent(entry.value)) {
          return false;
        }
      }
    } else if (value is List) {
      return value.every(_publicContent);
    }
    return true;
  }

  static String submissionKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<String> beginAttempt(String kind, String resourceId, String key,
          {String? unitId}) =>
      _begin('begin_assessment_attempt', {
        'p_kind': kind,
        'p_resource_id': resourceId,
        'p_submission_key': key,
        'p_unit_id': unitId,
      });

  Future<String> beginFullReading(String testId, String key) =>
      _begin('begin_reading_full_exam', {
        'p_test_id': testId,
        'p_submission_key': key,
      });

  Future<String> _begin(String rpc, Map<String, dynamic> params) async {
    _lease.validate(writing: true);
    final response = await _client.rpc(rpc, params: params);
    _lease.validate();
    if (response is! String || response.isEmpty) {
      throw const FormatException('Invalid assessment attempt');
    }
    return response;
  }

  Future<Map<String, dynamic>> submitAnswers(
          String attemptId, Map<String, String> answers) =>
      _submit('submit_assessment_answers', attemptId, answers);

  Future<Map<String, dynamic>> submitFullReading(
          String attemptId, Map<String, String> answers) =>
      _submit('submit_reading_full_exam', attemptId, answers);

  Future<Map<String, dynamic>> _submit(String rpc, String attemptId,
      Map<String, String> answers) async {
    _lease.validate(writing: true);
    final response = await _client.rpc(rpc, params: {
      'p_attempt_id': attemptId,
      'p_answers': answers,
    });
    _lease.validate();
    return validateOutcome(response);
  }

  static Map<String, dynamic> validateOutcome(Object? response) {
    if (response is! Map) {
      throw const FormatException('Invalid assessment result');
    }
    final data = Map<String, dynamic>.from(response);
    const fields = {
      'result_id',
      'score',
      'total_questions',
      'band_score',
      'score_origin',
    };
    if (data.length != fields.length ||
        !fields.containsAll(data.keys) ||
        data['result_id'] is! String ||
        data['score'] is! int ||
        data['total_questions'] is! int ||
        data['band_score'] != null ||
        data['score_origin'] != 'server_exact_v1' ||
        (data['total_questions'] as int) < 1 ||
        (data['score'] as int) < 0 ||
        (data['score'] as int) > (data['total_questions'] as int)) {
      throw const FormatException('Invalid assessment result');
    }
    return data;
  }

  Future<Map<String, dynamic>> getReview(String attemptId) =>
      _review('get_assessment_review', attemptId);

  Future<Map<String, dynamic>> getFullReadingReview(String attemptId) =>
      _review('get_reading_full_exam_review', attemptId);

  Future<Map<String, dynamic>> _review(String rpc, String attemptId) async {
    _lease.validate(writing: true);
    final response = await _client.rpc(rpc, params: {
      'p_attempt_id': attemptId,
    });
    _lease.validate();
    if (response is! Map ||
        response['attempt_id'] != attemptId ||
        response['questions'] is! Map ||
        response['transcripts'] is! Map ||
        response['submitted_answers'] is! Map) {
      throw const FormatException('Invalid assessment review');
    }
    return Map<String, dynamic>.from(response);
  }
}
