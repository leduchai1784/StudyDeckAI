import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/storage/user_scope.dart';
import '../features/skills/reading/models/reading_cam15_three_pin.dart';

/// Dedicated pending exam transport: never call a v1/general scorer fallback.
/// Owner and exact release are checked before a result can be displayed.
class ReadingCam15ThreeService {
  ReadingCam15ThreeService(this._client, {UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture();

  final SupabaseClient _client;
  final UserLease _lease;

  Future<Map<String, dynamic>> getContent() async {
    final response = await _rpc('get_reading_cam15_3_exam', {
      'p_test_id': ReadingCam15ThreePin.testId,
    });
    final dto = _map(response);
    ReadingCam15ThreePin.validateDto(dto);
    return dto;
  }

  Future<String> begin(String submissionKey) async {
    final value = await _rpc('begin_reading_cam15_3_exam', {
      'p_test_id': ReadingCam15ThreePin.testId,
      'p_submission_key': submissionKey,
    });
    if (value is! String ||
        !RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
            .hasMatch(value)) {
      throw const FormatException('Invalid Reading candidate attempt');
    }
    return value;
  }

  Future<Map<String, dynamic>> submit(
      String attemptId, Map<String, String> answers) async {
    final result = _map(await _rpc('submit_reading_cam15_3_exam', {
      'p_attempt_id': attemptId,
      'p_answers': answers,
    }));
    if (!ReadingCam15ThreePin.exactFields(result, {
          'result_id',
          'score',
          'total_questions',
          'band_score',
          'score_origin',
          'release_sha'
        }) ||
        result['result_id'] != attemptId ||
        result['release_sha'] != ReadingCam15ThreePin.releaseSha ||
        result['score_origin'] != 'server_exact_cam15_3_pending_v1' ||
        result['total_questions'] != 40 ||
        result['band_score'] != null ||
        result['score'] is! int ||
        (result['score'] as int) < 0 ||
        (result['score'] as int) > answers.length ||
        (result['score'] as int) > 40) {
      throw const FormatException('Invalid Reading candidate result');
    }
    return result;
  }

  Future<Map<String, dynamic>> review(String attemptId) async {
    final result = _map(await _rpc('get_reading_cam15_3_exam_review', {
      'p_attempt_id': attemptId,
    }));
    if (!ReadingCam15ThreePin.exactFields(result, {
          'attempt_id',
          'release_sha',
          'submitted_answers',
          'transcripts',
          'questions'
        }) ||
        result['attempt_id'] != attemptId ||
        result['release_sha'] != ReadingCam15ThreePin.releaseSha ||
        result['submitted_answers'] is! Map ||
        result['transcripts'] is! Map ||
        (result['transcripts'] as Map).isNotEmpty ||
        result['questions'] is! Map ||
        (result['questions'] as Map).length != 40) {
      throw const FormatException('Invalid Reading candidate review');
    }
    for (final row in (result['questions'] as Map).values) {
      if (row is! Map ||
          !ReadingCam15ThreePin.exactFields(
              row, {'answer', 'alternatives', 'explanation'}) ||
          row['answer'] is! String ||
          row['explanation'] is! String ||
          row['alternatives'] is! List ||
          (row['alternatives'] as List).isNotEmpty) {
        throw const FormatException('Invalid Reading candidate review row');
      }
    }
    return result;
  }

  Future<Object?> _rpc(String name, Map<String, dynamic> params) async {
    _lease.validate(writing: true);
    final value = await _client.rpc(name, params: params);
    _lease.validate(writing: true);
    return value;
  }

  static Map<String, dynamic> _map(Object? value) {
    if (value is! Map) {
      throw const FormatException('Invalid Reading candidate response');
    }
    return Map<String, dynamic>.from(value);
  }
}
