import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_quiz_view.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_cloze_view.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_card.dart';

void main() {
  testWidgets('Vietnamese example translation survives storage and appears on the card', (tester) async {
    final entry = EduWord.fromJson({'id': 1, 'title': 'chapter', 'viword': 'chương', 'description': 'A section of a book.', 'videscription': 'Một phần của sách.', 'example': 'Read this chapter.', 'example_vi': 'Hãy đọc chương này.', 'level': 'IELTS'});
    final restored = EduWord.fromJson(entry.toJson());
    expect(restored.exampleVi, 'Hãy đọc chương này.');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FlashcardStudyCard(word: restored, isStarred: false, isFlipped: true, flipAnimation: const AlwaysStoppedAnimation(1), onFlip: () {}, onSpeak: () {}, onToggleStar: () {}))));
    expect(find.text('Hãy đọc chương này.'), findsOneWidget);
    expect(find.text('Một phần của sách.'), findsOneWidget);
  });

  EduWord word(int id, String title, String meaning, {String example = ''}) => EduWord(
    id: id, title: title, viword: '', description: meaning, videscription: '',
    transcription: '', example: example, level: 'IELTS',
  );

  testWidgets('English definition quiz uses real distractors', (tester) async {
    final words = [word(1, 'chapter', 'A section of a book.'), word(2, 'summary', 'A short account of the main points.'), word(3, 'fluent', 'Able to speak smoothly.'), word(4, 'absent', 'Not present.')];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FlashcardQuizView(currentWord: words.first, allWords: words, onAnswer: (_) {}, onSpeak: () {}))));
    for (final entry in words) {
      expect(find.text(entry.description), findsOneWidget);
    }
    expect(find.textContaining('Nghĩa khác'), findsNothing);
  });

  testWidgets('cloze preserves other words containing the target as a substring', (tester) async {
    final entry = word(1, 'unit', 'One part of a whole.', example: 'The community has one unit.');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FlashcardClozeView(word: entry, onAnswer: (_) {}, onSpeak: () {}))));
    expect(find.textContaining('community'), findsOneWidget);
    expect(find.textContaining('comm['), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
