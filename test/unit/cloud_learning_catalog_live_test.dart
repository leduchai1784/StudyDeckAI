// Explicit opt-in, read-only Cloud verification. No account or provider requests.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/config/supabase_config.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';

Object? publicGrammar(Object? value) {
  if (value is Map) {
    return {
      for (final e in value.entries)
        if (!{'correctIndex', 'explanation'}.contains(e.key))
          e.key: publicGrammar(e.value)
    };
  }
  if (value is List) {
    return value.map(publicGrammar).toList();
  }
  return value;
}

void main() {
  test('live public DTO retains 860 words and 31 answer-free grammar lessons',
      () async {
    final client = SupabaseClient(SupabaseConfig.url, SupabaseConfig.anonKey);
    final catalog = CloudLearningCatalog(client: client);
    try {
      final cefr = await catalog.load('cefr');
      final cefrWords = [for (final t in cefr) ...t['words'] as List];
      final localCefr = jsonDecode(
          File('assets/data/eduwords.json').readAsStringSync())['data'];
      expect(cefrWords, localCefr);
      final legacy = await catalog.load('ielts_legacy');
      final open = await catalog.load('ielts_open');
      expect(legacy,
          jsonDecode(File('assets/data/ielts_topics.json').readAsStringSync()));
      expect(
          open,
          jsonDecode(
              File('assets/data/ielts_open_topics.json').readAsStringSync()));
      final words = [
        ...cefrWords,
        for (final t in [...legacy, ...open]) ...t['words'] as List
      ];
      final models = words
          .map((w) => EduWord.fromJson(w as Map<String, dynamic>))
          .toList();
      expect(models.length, 860);
      expect(models.map((w) => w.id).toSet().length, 860);
      expect(models.where((w) => w.id > 2147483647).length, 380);
      final grammar = await catalog.load('grammar');
      expect(
          grammar,
          publicGrammar(jsonDecode(
              File('assets/data/grammar_lessons.json').readAsStringSync())));
      final lessons = grammar.map(GrammarLessonModel.fromJson).toList();
      expect(lessons.length, 31);
      expect(lessons.expand((l) => l.questions).every((q) => !q.hasAnswerKey),
          isTrue);
      expect(
          lessons.expand((l) => l.subtopics).expand((s) => s.questions).length,
          7246);
    } finally {
      await client.dispose();
    }
  },
      skip: !const bool.fromEnvironment('LIVE_CATALOG_READ'),
      timeout: const Timeout(Duration(minutes: 2)));
}
