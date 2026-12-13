// Offline compatibility observations; no Flutter widgets, credentials or HTTP.
import 'dart:convert';
import 'dart:io';
import 'package:studydeck_ai/models/course.dart';
import 'package:studydeck_ai/models/lesson.dart';
import 'package:studydeck_ai/models/question.dart';

void main() {
  final timer = Stopwatch()..start();
  final root = Directory('scratch/worktrees/dataset/studydeck-data');
  final checks = <Map<String, dynamic>>[];
  void rejects(String name, void Function() parse) {
    try {
      parse();
      checks.add({'name': name, 'expected': 'adapter required', 'pass': false});
    } on TypeError {
      checks.add({'name': name, 'expected': 'adapter required', 'pass': true});
    }
  }

  final courses = jsonDecode(
      File('${root.path}/curriculum/courses.json').readAsStringSync()) as List;
  final lessons = jsonDecode(
      File('${root.path}/curriculum/lessons.json').readAsStringSync()) as List;
  final cases = jsonDecode(
      File('${root.path}/examples/valid/contract_cases.json')
          .readAsStringSync()) as List;
  final questions = cases.firstWhere(
      (c) => c['case_id'] == 'public-private-answer-split')['records'] as List;
  rejects(
      'CourseModel raw dataset rejected',
      () => CourseModel.fromJson(
          Map<String, dynamic>.from(courses.first as Map)));
  rejects(
      'LessonModel raw dataset rejected',
      () => LessonModel.fromJson(
          Map<String, dynamic>.from(lessons.first as Map)));
  rejects(
      'QuestionModel cannot consume safe public question',
      () => QuestionModel.fromJson(
          Map<String, dynamic>.from(questions.first['record'] as Map)));
  final value = CourseModel.fromJson({
    'id': 'internal-uuid',
    'title': 'Synthetic',
    'level': null,
    'created_at': '2026-12-13T08:30:00Z'
  });
  checks.add({
    'name': 'existing course null/time roundtrip',
    'pass': value.level == null &&
        value.toJson()['created_at'] == '2026-12-13T08:30:00.000Z'
  });
  final report = {
    'seconds': timer.elapsedMilliseconds / 1000,
    'checks': checks,
    'limits':
        'Rejections establish adapter requirement, not completed adapter or schema serialization support.'
  };
  File('docs/dataset-integration/evidence/flutter-model-probe.json')
      .writeAsStringSync(
          '${const JsonEncoder.withIndent('  ').convert(report)}\n');
  stdout.writeln(jsonEncode(report));
  if (checks.any((c) => c['pass'] != true)) exitCode = 1;
}
