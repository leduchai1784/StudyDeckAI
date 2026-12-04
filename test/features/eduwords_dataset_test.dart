import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/models/edu_word.dart';

void main() {
  group('EduWord Offline Dataset (assets/data/eduwords.json) Tests', () {
    late Map<String, dynamic> rawJson;
    late List<dynamic> wordsList;

    setUpAll(() {
      final file = File('assets/data/eduwords.json');
      expect(file.existsSync(), isTrue, reason: 'assets/data/eduwords.json must exist');
      final content = file.readAsStringSync();
      rawJson = jsonDecode(content) as Map<String, dynamic>;
      wordsList = rawJson['data'] as List<dynamic>;
    });

    test('Loads exactly 180 total vocabulary words across 6 CEFR levels', () {
      expect(rawJson['total'], 180);
      expect(wordsList.length, 180);
    });

    test('Validates exactly 30 vocabulary words for each CEFR level from A1 to C2', () {
      final levels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
      for (final lvl in levels) {
        final count = wordsList.where((item) => (item['level'] as String).toUpperCase() == lvl).length;
        expect(count, 30, reason: 'Level $lvl must contain exactly 30 words');
      }
    });

    test('Validates EduWord model mapping and non-empty required fields', () {
      for (final raw in wordsList) {
        final map = raw as Map<String, dynamic>;
        final word = EduWord.fromJson(map);

        expect(word.id, greaterThan(0));
        expect(word.title.trim().isNotEmpty, isTrue, reason: 'Word title cannot be empty (ID: ${word.id})');
        expect(word.viword.trim().isNotEmpty, isTrue, reason: 'Vietnamese meaning cannot be empty (ID: ${word.id})');
        expect(word.description.trim().isNotEmpty, isTrue, reason: 'English definition cannot be empty (ID: ${word.id})');
        expect(word.videscription.trim().isNotEmpty, isTrue, reason: 'Vietnamese definition cannot be empty (ID: ${word.id})');
        expect(word.transcription.trim().isNotEmpty, isTrue, reason: 'IPA transcription cannot be empty (ID: ${word.id})');
        expect(word.example.trim().isNotEmpty, isTrue, reason: 'Example sentence cannot be empty (ID: ${word.id})');
        expect(word.formattedPartOfSpeech.isNotEmpty, isTrue, reason: 'Dictionary part_of_speech cannot be empty (ID: ${word.id})');
        expect(
          ['n.', 'v.', 'adj.', 'adv.', 'prep.', 'conj.', 'pron.', 'det.', 'interj.'].contains(word.formattedPartOfSpeech),
          isTrue,
          reason: 'Invalid part_of_speech "${word.formattedPartOfSpeech}" for ID ${word.id}',
        );
        expect(['A1', 'A2', 'B1', 'B2', 'C1', 'C2'].contains(word.level.toUpperCase()), isTrue);
        expect(word.formattedTranscription.startsWith('/'), isTrue);
        expect(word.formattedTranscription.endsWith('/'), isTrue);
      }
    });

    test('Ensures all word IDs are unique across the dataset', () {
      final ids = wordsList.map((item) => item['id'] as int).toList();
      final uniqueIds = ids.toSet();
      expect(uniqueIds.length, ids.length, reason: 'All word IDs must be distinct');
    });
  });
}
