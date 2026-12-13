import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:studydeck_ai/services/setup_error.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  for (final code in ['PGRST205', '404', 'PGRST202', '42P01', '42883']) {
    test('Schema/API $code is configuration with safe copy', () {
      final failure = SetupError.classify(
          PostgrestException(message: 'secret SQL', code: code));
      expect(failure.kind, SetupErrorKind.configuration);
      expect(failure.title, 'Hệ thống chưa sẵn sàng');
      expect(failure.description, isNot(contains('secret SQL')));
    });
  }
  test('Permission, session, unavailable and unknown remain distinct', () {
    for (final entry in {
      '42501': SetupErrorKind.permission,
      '401': SetupErrorKind.session,
      '503': SetupErrorKind.unavailable,
      'other': SetupErrorKind.unknown
    }.entries) {
      expect(
          SetupError.classify(
                  PostgrestException(message: 'private', code: entry.key))
              .kind,
          entry.value);
    }
  });
  test('Timeout and network remain distinct', () {
    expect(SetupError.classify(TimeoutException('private')).kind,
        SetupErrorKind.timeout);
    expect(SetupError.classify(http.ClientException('private')).kind,
        SetupErrorKind.network);
  });
}
