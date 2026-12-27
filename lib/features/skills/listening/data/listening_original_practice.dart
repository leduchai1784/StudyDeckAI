import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../../core/storage/user_scope.dart';
import '../../../../core/storage/user_scoped_storage.dart';
import '../models/listening_test_model.dart';
import 'listening_original_practice_second.dart';

/// Original StudyDeck exercises, written for local practice. Not a Cambridge
/// release, official IELTS exam, validated band scale, or licensed recording.
/// The four scripts are the only machine-read source, with exact evidence for
/// all forty questions. No server/catalog fallback.
class ListeningOriginalPractice {
  static const id = 'studydeck-listening-original-v1';
  static const total = 40;
  static const secondId = 'studydeck-listening-original-02-v1';
  static const sourceTotals = {id: total, secondId: total};
  static const sourceTitles = {
    id: 'Luyện nghe StudyDeck',
    secondId: 'Luyện nghe StudyDeck 2',
  };
  static const test = ListeningTest(
    id: id,
    title: 'Luyện nghe StudyDeck',
    subtitle: '4 Part · 40 câu · Bản đọc máy',
    bandTarget: '',
    durationMinutes: 0,
    declaredTotalQuestions: total,
    sections: [
    ListeningSection(
      partNumber: 1,
      sectionTitle: "Part 1 · Community bicycle workshop",
      sectionInstruction: "Complete the registration notes. Write ONE WORD AND/OR A NUMBER.",
      fullTranscript: "Welcome to the bicycle workshop. Here are the details for your registration and travel. The workshop coordinator is Nora, and she will meet new visitors at the door. The next workshop is on Saturday; the weekday sessions are already full. We start at ten thirty in the morning, not at ten as some older leaflets say. Please go to room twelve, just beyond the main entrance. The registration fee is eight pounds, and this includes the use of tools. Please bring gloves; we provide all the other protective equipment. The first demonstration shows how to repair a puncture; cleaning comes later. You may eat lunch in the garden if the weather is fine. The number twenty-four bus stops directly outside the building. Before leaving, each visitor gets a printed repair guide to take home.",
      questions: [
        ListeningQuestion(
          questionNumber: 1,
          type: QuestionType.gapFill,
          questionText: "Workshop coordinator: [1]",
          correctAnswer: "Nora",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "The workshop coordinator is Nora, and she will meet new visitors at the door.",
        ),
        ListeningQuestion(
          questionNumber: 2,
          type: QuestionType.gapFill,
          questionText: "Day of workshop: [2]",
          correctAnswer: "Saturday",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "The next workshop is on Saturday; the weekday sessions are already full.",
        ),
        ListeningQuestion(
          questionNumber: 3,
          type: QuestionType.gapFill,
          questionText: "Starting time: [3]",
          correctAnswer: "10:30",
          alternativeAnswers: ["10.30", "1030", "ten thirty"],
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "We start at ten thirty in the morning, not at ten as some older leaflets say.",
        ),
        ListeningQuestion(
          questionNumber: 4,
          type: QuestionType.gapFill,
          questionText: "Room number: [4]",
          correctAnswer: "12",
          alternativeAnswers: ["twelve"],
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Please go to room twelve, just beyond the main entrance.",
        ),
        ListeningQuestion(
          questionNumber: 5,
          type: QuestionType.gapFill,
          questionText: "Registration fee (£): [5]",
          correctAnswer: "8",
          alternativeAnswers: ["eight"],
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "The registration fee is eight pounds, and this includes the use of tools.",
        ),
        ListeningQuestion(
          questionNumber: 6,
          type: QuestionType.gapFill,
          questionText: "Bring a pair of [6]",
          correctAnswer: "gloves",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Please bring gloves; we provide all the other protective equipment.",
        ),
        ListeningQuestion(
          questionNumber: 7,
          type: QuestionType.gapFill,
          questionText: "First skill taught: repairing a [7]",
          correctAnswer: "puncture",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "The first demonstration shows how to repair a puncture; cleaning comes later.",
        ),
        ListeningQuestion(
          questionNumber: 8,
          type: QuestionType.gapFill,
          questionText: "Lunch area: the [8]",
          correctAnswer: "garden",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "You may eat lunch in the garden if the weather is fine.",
        ),
        ListeningQuestion(
          questionNumber: 9,
          type: QuestionType.gapFill,
          questionText: "Bus number: [9]",
          correctAnswer: "24",
          alternativeAnswers: ["twenty-four", "twenty four"],
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "The number twenty-four bus stops directly outside the building.",
        ),
        ListeningQuestion(
          questionNumber: 10,
          type: QuestionType.gapFill,
          questionText: "Take home a repair [10]",
          correctAnswer: "guide",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Before leaving, each visitor gets a printed repair guide to take home.",
        ),
      ],
    ),
    ListeningSection(
      partNumber: 2,
      sectionTitle: "Part 2 · A walk through the riverside museum",
      sectionInstruction: "Choose A, B or C for each question.",
      fullTranscript: "Before we begin the tour, I will explain the history, facilities and visitor arrangements for our riverside museum. Although it now contains exhibitions, the building was originally used to store fruit for the market. The main entrance is being repaired, so visitors should use the entrance beside the river. The ordinary ticket includes an audio guide, but guided tours cost extra. Photography is permitted in the upstairs gallery, but not inside the conservation room. We rotate the temporary display every three months so that local artists can take turns. Please show your admission ticket at the café counter before you order. The quiet room offers a place to rest away from crowds; it is not available for private meetings. Our weekend workshop welcomes adults and children accompanied by an adult. If the river path floods, we put signs near the bridge directing people along the road instead. If you would like to support the next exhibition, you can vote for a theme on the board by the exit.",
      questions: [
        ListeningQuestion(
          questionNumber: 11,
          type: QuestionType.multipleChoice,
          questionText: "Why was the museum building originally constructed?",
          options: ["A. To house a school", "B. To store fruit", "C. To display paintings"],
          correctAnswer: "B",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Although it now contains exhibitions, the building was originally used to store fruit for the market.",
        ),
        ListeningQuestion(
          questionNumber: 12,
          type: QuestionType.multipleChoice,
          questionText: "Which entrance should visitors use today?",
          options: ["A. Main entrance", "B. Car park entrance", "C. Riverside entrance"],
          correctAnswer: "C",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "The main entrance is being repaired, so visitors should use the entrance beside the river.",
        ),
        ListeningQuestion(
          questionNumber: 13,
          type: QuestionType.multipleChoice,
          questionText: "What is included in the ordinary admission price?",
          options: ["A. An audio guide", "B. A guided tour", "C. A souvenir"],
          correctAnswer: "A",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "The ordinary ticket includes an audio guide, but guided tours cost extra.",
        ),
        ListeningQuestion(
          questionNumber: 14,
          type: QuestionType.multipleChoice,
          questionText: "Where may visitors take photographs?",
          options: ["A. The conservation room", "B. The upstairs gallery", "C. Neither area"],
          correctAnswer: "B",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Photography is permitted in the upstairs gallery, but not inside the conservation room.",
        ),
        ListeningQuestion(
          questionNumber: 15,
          type: QuestionType.multipleChoice,
          questionText: "How often does the museum change the temporary display?",
          options: ["A. Every week", "B. Every month", "C. Every three months"],
          correctAnswer: "C",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "We rotate the temporary display every three months so that local artists can take turns.",
        ),
        ListeningQuestion(
          questionNumber: 16,
          type: QuestionType.multipleChoice,
          questionText: "What should visitors do before using the café?",
          options: ["A. Show their ticket", "B. Reserve a table", "C. Leave their bags"],
          correctAnswer: "A",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Please show your admission ticket at the café counter before you order.",
        ),
        ListeningQuestion(
          questionNumber: 17,
          type: QuestionType.multipleChoice,
          questionText: "What is the purpose of the quiet room?",
          options: ["A. To hold meetings", "B. To store bags", "C. To rest away from crowds"],
          correctAnswer: "C",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "The quiet room offers a place to rest away from crowds; it is not available for private meetings.",
        ),
        ListeningQuestion(
          questionNumber: 18,
          type: QuestionType.multipleChoice,
          questionText: "Who can join the weekend workshop?",
          options: ["A. Adults only", "B. Adults and accompanied children", "C. Unaccompanied children only"],
          correctAnswer: "B",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Our weekend workshop welcomes adults and children accompanied by an adult.",
        ),
        ListeningQuestion(
          questionNumber: 19,
          type: QuestionType.multipleChoice,
          questionText: "What happens when the river path floods?",
          options: ["A. Signs direct visitors along the road", "B. The museum closes", "C. A boat carries visitors"],
          correctAnswer: "A",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "If the river path floods, we put signs near the bridge directing people along the road instead.",
        ),
        ListeningQuestion(
          questionNumber: 20,
          type: QuestionType.multipleChoice,
          questionText: "How can visitors support the next exhibition?",
          options: ["A. Buy a premium ticket", "B. Submit a painting", "C. Vote for a theme"],
          correctAnswer: "C",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "If you would like to support the next exhibition, you can vote for a theme on the board by the exit.",
        ),
      ],
    ),
    ListeningSection(
      partNumber: 3,
      sectionTitle: "Part 3 · Student project planning",
      sectionInstruction: "Match each task to the person responsible. Each letter may be used more than once.",
      fullTranscript: "At our student project meeting, we agreed which team member would lead each task. Let me summarize the final allocation so everyone knows their responsibility. Priya will arrange permission to interview students before any recordings begin. Maya will design the short questionnaire because she has experience writing neutral questions. Sam will check the library opening hours for the days we plan to visit. Oliver will test the recording device in a quiet classroom. Sam will create the project calendar and mark the deadlines. Priya will review the first draft of the introduction for accuracy. Maya will make the simple charts after the responses are counted. Oliver will back up the interview files on the approved shared drive. Priya will book the presentation room after checking its capacity. Sam will print the handouts once the group agrees on the final version.",
      questions: [
        ListeningQuestion(
          questionNumber: 21,
          type: QuestionType.matching,
          questionText: "Arrange permission to interview students",
          options: ["A. Maya", "B. Oliver", "C. Priya", "D. Sam"],
          correctAnswer: "C",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Priya will arrange permission to interview students before any recordings begin.",
        ),
        ListeningQuestion(
          questionNumber: 22,
          type: QuestionType.matching,
          questionText: "Design the short questionnaire",
          options: ["A. Maya", "B. Oliver", "C. Priya", "D. Sam"],
          correctAnswer: "A",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Maya will design the short questionnaire because she has experience writing neutral questions.",
        ),
        ListeningQuestion(
          questionNumber: 23,
          type: QuestionType.matching,
          questionText: "Check the library opening hours",
          options: ["A. Maya", "B. Oliver", "C. Priya", "D. Sam"],
          correctAnswer: "D",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Sam will check the library opening hours for the days we plan to visit.",
        ),
        ListeningQuestion(
          questionNumber: 24,
          type: QuestionType.matching,
          questionText: "Test the recording device",
          options: ["A. Maya", "B. Oliver", "C. Priya", "D. Sam"],
          correctAnswer: "B",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Oliver will test the recording device in a quiet classroom.",
        ),
        ListeningQuestion(
          questionNumber: 25,
          type: QuestionType.matching,
          questionText: "Create the project calendar",
          options: ["A. Maya", "B. Oliver", "C. Priya", "D. Sam"],
          correctAnswer: "D",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Sam will create the project calendar and mark the deadlines.",
        ),
        ListeningQuestion(
          questionNumber: 26,
          type: QuestionType.matching,
          questionText: "Review the first draft of the introduction",
          options: ["A. Maya", "B. Oliver", "C. Priya", "D. Sam"],
          correctAnswer: "C",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Priya will review the first draft of the introduction for accuracy.",
        ),
        ListeningQuestion(
          questionNumber: 27,
          type: QuestionType.matching,
          questionText: "Make the simple charts",
          options: ["A. Maya", "B. Oliver", "C. Priya", "D. Sam"],
          correctAnswer: "A",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Maya will make the simple charts after the responses are counted.",
        ),
        ListeningQuestion(
          questionNumber: 28,
          type: QuestionType.matching,
          questionText: "Back up the interview files",
          options: ["A. Maya", "B. Oliver", "C. Priya", "D. Sam"],
          correctAnswer: "B",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Oliver will back up the interview files on the approved shared drive.",
        ),
        ListeningQuestion(
          questionNumber: 29,
          type: QuestionType.matching,
          questionText: "Book the presentation room",
          options: ["A. Maya", "B. Oliver", "C. Priya", "D. Sam"],
          correctAnswer: "C",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Priya will book the presentation room after checking its capacity.",
        ),
        ListeningQuestion(
          questionNumber: 30,
          type: QuestionType.matching,
          questionText: "Print the handouts",
          options: ["A. Maya", "B. Oliver", "C. Priya", "D. Sam"],
          correctAnswer: "D",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Sam will print the handouts once the group agrees on the final version.",
        ),
      ],
    ),
    ListeningSection(
      partNumber: 4,
      sectionTitle: "Part 4 · Urban gardens and local wildlife",
      sectionInstruction: "Complete the lecture notes. Write ONE WORD ONLY.",
      fullTranscript: "Today we are exploring how small urban gardens can contribute to wildlife conservation and how residents can keep useful records. Small urban gardens offer insects food and shelter, even when surrounded by buildings. Planting native flowers can support local pollinators, such as bees and butterflies. A layer of mulch on the soil reduces evaporation during warm weather. Gardeners should avoid disturbing places where birds build their nests. During a drought, a shallow water dish can provide a useful source of drinking water for wildlife. Compost improves soil structure by adding organic matter rather than artificial nutrients alone. Paths made of gravel allow water to drain into the ground more easily than solid concrete. Observations at different times of day can reduce bias in your records. A simple notebook can record weather, temperature and the plants where insects were observed. Finally, sharing results with the local community can encourage other residents to improve their gardens.",
      questions: [
        ListeningQuestion(
          questionNumber: 31,
          type: QuestionType.gapFill,
          questionText: "Gardens provide insects with food and [31].",
          correctAnswer: "shelter",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Small urban gardens offer insects food and shelter, even when surrounded by buildings.",
        ),
        ListeningQuestion(
          questionNumber: 32,
          type: QuestionType.gapFill,
          questionText: "Planting native species supports local [32].",
          correctAnswer: "pollinators",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Planting native flowers can support local pollinators, such as bees and butterflies.",
        ),
        ListeningQuestion(
          questionNumber: 33,
          type: QuestionType.gapFill,
          questionText: "A simple way to retain water is to use [33].",
          correctAnswer: "mulch",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "A layer of mulch on the soil reduces evaporation during warm weather.",
        ),
        ListeningQuestion(
          questionNumber: 34,
          type: QuestionType.gapFill,
          questionText: "Avoid disturbing areas where birds build their [34].",
          correctAnswer: "nests",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Gardeners should avoid disturbing places where birds build their nests.",
        ),
        ListeningQuestion(
          questionNumber: 35,
          type: QuestionType.gapFill,
          questionText: "A shallow water dish can help wildlife during a [35].",
          correctAnswer: "drought",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "During a drought, a shallow water dish can provide a useful source of drinking water for wildlife.",
        ),
        ListeningQuestion(
          questionNumber: 36,
          type: QuestionType.gapFill,
          questionText: "Compost improves soil by adding organic [36].",
          correctAnswer: "matter",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Compost improves soil structure by adding organic matter rather than artificial nutrients alone.",
        ),
        ListeningQuestion(
          questionNumber: 37,
          type: QuestionType.gapFill,
          questionText: "Garden paths can allow water to drain if made of [37].",
          correctAnswer: "gravel",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Paths made of gravel allow water to drain into the ground more easily than solid concrete.",
        ),
        ListeningQuestion(
          questionNumber: 38,
          type: QuestionType.gapFill,
          questionText: "Observe insects at different times to reduce [38].",
          correctAnswer: "bias",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Observations at different times of day can reduce bias in your records.",
        ),
        ListeningQuestion(
          questionNumber: 39,
          type: QuestionType.gapFill,
          questionText: "Use a notebook to record weather and [39].",
          correctAnswer: "temperature",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "A simple notebook can record weather, temperature and the plants where insects were observed.",
        ),
        ListeningQuestion(
          questionNumber: 40,
          type: QuestionType.gapFill,
          questionText: "Results should be shared with the local [40].",
          correctAnswer: "community",
          explanation: "Listen for the information in this sentence.",
          audioTimestampSeconds: 0,
          transcriptEvidence: "Finally, sharing results with the local community can encourage other residents to improve their gardens.",
        ),
      ],
    ),
    ],
  );

  static final machineTranscripts = Map<int, String>.unmodifiable({
    for (final section in test.sections)
      section.partNumber: section.fullTranscript,
  });

  static const secondTest = studyDeckListeningSecond;
  static final secondMachineTranscripts = Map<int, String>.unmodifiable({
    for (final section in secondTest.sections)
      section.partNumber: section.fullTranscript,
  });

  /// Never infer a source from a similar title, question number, or remote ID.
  static ListeningTest requireSource(String sourceId) {
    if (sourceId == id) return test;
    if (sourceId == secondId) return secondTest;
    throw ArgumentError.value(sourceId, 'sourceId', 'Unknown original practice');
  }

  static Map<int, String> transcriptsForSource(String sourceId) {
    final source = requireSource(sourceId);
    return identical(source, test) ? machineTranscripts : secondMachineTranscripts;
  }

  static bool isCanonical(ListeningTest source) =>
      identical(source, test) || identical(source, secondTest);

  // Actual bundled MP3 identities. The existing media test independently
  // verifies every exact manifest digest against the shipped MP3 bytes and
  // full authored transcript; this also binds review evidence to that audio.
  static const _bundleAudioDigests = <String, List<String>>{
    id: [
      '63866a1a43c6b43d9b314c73939204fd6c5624781416255f2760f3faf645d412',
      '2c7303ca593f827f8a59daaf96ba8a12e64560e33a66cc915ec84474d820e997',
      '920690f416579892a4fad41e71a76cee10624bd5f358f0ec27df36a70fad4061',
      '60cb3ddd5fcb03e84f6ee81998e72b52963bd3d2fe337a84c461dc0f50cfa0a3',
    ],
    secondId: [
      'a63126d4e8cc9e85d0f27e38fd9f7bb8f0e7b907b064eabb4e0b9a70fb919dcf',
      '7c358066f3ad4c2ab6f0f59fe9b151f90c64d6a80bcf09f8e3d720b6f30f808f',
      'adb4575623269be6f341f2da7f23ab506f59d8d8d0c5ab8a6b7e6206ff6ff4c7',
      '6ca25561ef58b2d690156910e9ea7ff315e08aafdb3f9a18433f23f45531f92e',
    ],
  };

  static String? bundledAudioDigest(String sourceId, int partNumber) {
    final hashes = _bundleAudioDigests[sourceId];
    if (hashes == null || partNumber < 1 || partNumber > hashes.length) {
      return null;
    }
    return hashes[partNumber - 1];
  }

  /// Canonical, ordered identity of the entire authored exercise. Any change
  /// in the exact questions, choices, answer keys, instructions, transcripts,
  /// supporting evidence or media identities invalidates a previous review.
  static String contentFingerprint(String sourceId) {
    final source = requireSource(sourceId);
    final identity = [
      'studydeck-listening-content-v1',
      source.id, source.title, source.subtitle, source.bookSeries,
      source.bandTarget, source.durationMinutes, source.totalQuestions,
      for (final section in source.sections) [
        section.partNumber, section.sectionTitle, section.sectionInstruction,
        section.fullTranscript, section.audioUrl, 'slt-us-studydeck',
        bundledAudioDigest(sourceId, section.partNumber),
        for (final q in section.questions) [
          q.questionNumber, q.type.name, q.questionText, q.options,
          q.correctAnswer, q.alternativeAnswers, q.explanation,
          q.audioTimestampSeconds, q.transcriptEvidence,
        ],
      ],
    ];
    return sha256.convert(utf8.encode(jsonEncode(identity))).toString();
  }

  static String answerText(ListeningQuestion question, String answer) {
    for (final option in question.options ?? const <String>[]) {
      if (option.startsWith('$answer. ')) return option;
    }
    return answer;
  }

  static List<ListeningOriginalItem> grade(
      Map<String, String> answers, {String sourceId = id}) {
    final source = requireSource(sourceId);
    return List.unmodifiable([
      for (var part = 0; part < source.sections.length; part++)
        for (var index = 0; index < source.sections[part].questions.length; index++)
          ListeningOriginalItem(
            question: source.sections[part].questions[index],
            answer: answers['$part:$index']?.trim() ?? '',
          ),
    ]);
  }
}

class ListeningOriginalItem {
  const ListeningOriginalItem({required this.question, required this.answer});
  final ListeningQuestion question;
  final String answer;
  bool get blank => answer.isEmpty;
  bool get correct => !blank && question.checkAnswer(answer);
}

/// An exact submitted score, on this device and within the learner lease.
/// The immutable first receipt and latest explicit submission are separate.
/// Neither is authenticated Cambridge evidence or an official band score.
class ListeningOriginalReceipt {
  const ListeningOriginalReceipt._({
    required this.sourceId,
    required this.correct, required this.wrong, required this.blank,
    required this.submittedAt,
  });
  final String sourceId;
  final int correct;
  final int wrong;
  final int blank;
  final DateTime submittedAt;
  int get total => ListeningOriginalPractice.requireSource(sourceId).totalQuestions;
  static String _key(String sourceId) => 'listening:$sourceId:first:v1';
  static String _latestKey(String sourceId) => 'listening:$sourceId:latest:v1';
  static const _latestKind = 'studydeck-listening-latest-v1';

  static ListeningOriginalReceipt fromItems(List<ListeningOriginalItem> items,
      {String sourceId = ListeningOriginalPractice.id, DateTime Function()? now}) {
    final source = ListeningOriginalPractice.requireSource(sourceId);
    final questions = source.sections
        .expand((section) => section.questions).toList(growable: false);
    if (items.length != source.totalQuestions ||
        items.asMap().entries.any((entry) =>
            !identical(entry.value.question, questions[entry.key]))) {
      throw const FormatException('Invalid original practice result');
    }
    final correct = items.where((item) => item.correct).length;
    final blank = items.where((item) => item.blank).length;
    return ListeningOriginalReceipt._(
      sourceId: sourceId, correct: correct, wrong: items.length - correct - blank, blank: blank,
      submittedAt: (now ?? DateTime.now)().toUtc(),
    );
  }

  static ListeningOriginalReceipt? _parse(String? raw, String sourceId) {
    final total = ListeningOriginalPractice.requireSource(sourceId).totalQuestions;
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map || decoded['source'] != sourceId ||
        decoded['total'] is! int || decoded['total'] != total) {
      throw const FormatException('Invalid original Listening receipt');
    }
    final correct = decoded['correct'];
    final wrong = decoded['wrong'];
    final blank = decoded['blank'];
    final timestamp = decoded['submittedAt'];
    if (correct is! int || wrong is! int || blank is! int ||
        correct < 0 || wrong < 0 || blank < 0 ||
        correct + wrong + blank != total ||
        timestamp is! String) {
      throw const FormatException('Invalid original Listening receipt counts');
    }
    final submitted = DateTime.tryParse(timestamp);
    if (submitted == null || !submitted.isUtc ||
        submitted.toIso8601String() != timestamp) {
      throw const FormatException('Invalid original Listening receipt time');
    }
    return ListeningOriginalReceipt._(
      sourceId: sourceId, correct: correct, wrong: wrong, blank: blank, submittedAt: submitted,
    );
  }

  static bool same(ListeningOriginalReceipt? a, ListeningOriginalReceipt b) =>
      a != null && a.sourceId == b.sourceId &&
      a.correct == b.correct && a.wrong == b.wrong && a.blank == b.blank &&
      a.submittedAt == b.submittedAt;

  Map<String, Object> _json() => {
    'source': sourceId, 'correct': correct, 'wrong': wrong, 'blank': blank,
    'total': total, 'submittedAt': submittedAt.toIso8601String(),
  };

  // An equal timestamp with conflicting counts cannot identify the newest
  // submission. Retain the time fence (without any score) so an old retry
  // cannot resurrect stale review evidence.
  static ({DateTime time, String fingerprint, ListeningOriginalReceipt? receipt})? _parseLatest(
      String? raw, String sourceId) {
    final total = ListeningOriginalPractice.requireSource(sourceId).totalQuestions;
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map || decoded['kind'] != _latestKind ||
        decoded['source'] != sourceId || decoded['total'] is! int ||
        decoded['total'] != total || decoded['submittedAt'] is! String ||
        decoded['fingerprint'] is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(decoded['fingerprint'] as String)) {
      throw const FormatException('Invalid latest original Listening receipt');
    }
    final time = DateTime.tryParse(decoded['submittedAt'] as String);
    if (time == null || !time.isUtc ||
        time.toIso8601String() != decoded['submittedAt']) {
      throw const FormatException('Invalid latest original Listening time');
    }
    final fingerprint = decoded['fingerprint'] as String;
    if (decoded['ambiguous'] == true) {
      if (decoded.length != 6 || decoded.containsKey('correct') ||
          decoded.containsKey('wrong') || decoded.containsKey('blank')) {
        throw const FormatException('Invalid ambiguous Listening receipt');
      }
      return (time: time, fingerprint: fingerprint, receipt: null);
    }
    if (decoded.containsKey('ambiguous') || decoded.length != 8) {
      throw const FormatException('Invalid latest original Listening fields');
    }
    final receipt = _parse(raw, sourceId);
    return (time: time, fingerprint: fingerprint,
      receipt: fingerprint == ListeningOriginalPractice.contentFingerprint(sourceId)
          ? receipt : null);
  }

  /// Exact latest receipts from the two fixed authored sets, one owner
  /// transaction. Never import first-only historical scores as recent evidence.
  static Future<List<ListeningOriginalReceipt>> loadLatestAll(UserScope scope) async {
    final storage = UserScopedStorage(scope: scope);
    if (storage.lease.owner == null) return const [];
    return storage.run(() async {
      final prefs = await storage.open();
      return List<ListeningOriginalReceipt>.unmodifiable([
        for (final id in [ListeningOriginalPractice.id, ListeningOriginalPractice.secondId])
          if (_parseLatest(prefs.getString(_latestKey(id)), id)?.receipt
              case final receipt?) receipt,
      ]);
    });
  }

  /// One source-specific latest receipt, with no fallback to the first key.
  static Future<ListeningOriginalReceipt?> loadLatest(UserScope scope,
      {String sourceId = ListeningOriginalPractice.id}) async {
    ListeningOriginalPractice.requireSource(sourceId);
    final storage = UserScopedStorage(scope: scope);
    if (storage.lease.owner == null) return null;
    return storage.run(() async =>
      _parseLatest((await storage.open()).getString(_latestKey(sourceId)), sourceId)?.receipt);
  }

  /// Called only when a learner explicitly submits an actual graded round.
  /// Keep the legacy first key byte-for-byte unchanged after its first write;
  /// write the latest key in the same owner envelope, not a separate partial
  /// transaction. A delayed retry cannot overwrite a newer submission.
  Future<bool> saveSubmission(UserLease lease) async {
    lease.validate();
    if (lease.owner == null) return false;
    final storage = UserScopedStorage(scope: lease.scope);
    lease.validate(writing: true);
    return storage.run(() async {
      lease.validate(writing: true);
      final prefs = await storage.open();
      final first = _parse(prefs.getString(_key(sourceId)), sourceId);
      final latest = _parseLatest(prefs.getString(_latestKey(sourceId)), sourceId);
      if (first == null) {
        await prefs.setString(_key(sourceId), jsonEncode(_json()));
      }
      final fingerprint = ListeningOriginalPractice.contentFingerprint(sourceId);
      if (latest == null || latest.fingerprint != fingerprint || submittedAt.isAfter(latest.time)) {
        await prefs.setString(_latestKey(sourceId), jsonEncode({
          ..._json(), 'kind': _latestKind, 'fingerprint': fingerprint,
        }));
      } else if (submittedAt == latest.time && latest.receipt != null &&
          !same(latest.receipt, this)) {
        await prefs.setString(_latestKey(sourceId), jsonEncode({
          'source': sourceId, 'total': total, 'kind': _latestKind,
          'fingerprint': fingerprint, 'submittedAt': submittedAt.toIso8601String(), 'ambiguous': true,
        }));
      }
      return true;
    });
  }

  static Future<ListeningOriginalReceipt?> loadFirst(UserScope scope,
      {String sourceId = ListeningOriginalPractice.id}) async {
    ListeningOriginalPractice.requireSource(sourceId);
    final storage = UserScopedStorage(scope: scope);
    if (storage.lease.owner == null) return null;
    return storage.run(() async =>
        _parse((await storage.open()).getString(_key(sourceId)), sourceId));
  }

  /// Saves only once. Returns false for guest sessions, never creates a guest
  /// receipt. A stale initiating lease cannot alias a newly signed-in owner.
  Future<bool> saveFirst(UserLease lease) async {
    lease.validate();
    if (lease.owner == null) return false;
    final storage = UserScopedStorage(scope: lease.scope);
    lease.validate(writing: true);
    return storage.run(() async {
      lease.validate(writing: true);
      final prefs = await storage.open();
      if (_parse(prefs.getString(_key(sourceId)), sourceId) != null) return true;
      return prefs.setString(_key(sourceId), jsonEncode({
        'source': sourceId,
        'correct': correct, 'wrong': wrong, 'blank': blank, 'total': total,
        'submittedAt': submittedAt.toIso8601String(),
      }));
    });
  }
}
