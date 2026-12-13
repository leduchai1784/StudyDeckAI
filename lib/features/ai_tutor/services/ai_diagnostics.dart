class ListeningPhoneticItem {
  final String word;
  final String ipa;
  final String auditoryPhenomenon;
  final String explanation;

  const ListeningPhoneticItem({
    required this.word,
    this.ipa = '',
    required this.auditoryPhenomenon,
    required this.explanation,
  });
}

class ReadingTypeAccuracy {
  final String type;
  final int correct;
  final int total;
  final int percentage;

  const ReadingTypeAccuracy({
    required this.type,
    required this.correct,
    required this.total,
    required this.percentage,
  });
}

class ReadingParaphraseItem {
  final String questionSnippet;
  final String passageSnippet;
  final String meaning;

  const ReadingParaphraseItem({
    required this.questionSnippet,
    required this.passageSnippet,
    required this.meaning,
  });
}

class ListeningDiagnosticResult {
  final double accuracyRate;
  final List<String> missedEndings;
  final List<String> connectedSpeechTraps;
  final List<String> weakFormsMissed;
  final List<String> homophoneConfusions;
  final String earTrainingTip;
  final String keyPhoneticFocus;

  const ListeningDiagnosticResult({
    required this.accuracyRate,
    this.missedEndings = const [],
    this.connectedSpeechTraps = const [],
    this.weakFormsMissed = const [],
    this.homophoneConfusions = const [],
    required this.earTrainingTip,
    required this.keyPhoneticFocus,
  });

  String get diagnosticReason => missedEndings.isNotEmpty ||
          connectedSpeechTraps.isNotEmpty
      ? 'Bạn có thể đã bị lướt qua các âm đuôi hoặc hiện tượng nối âm nhanh trong câu.'
      : 'Khả năng nhận diện âm thanh khá tốt, hãy tập trung vào các từ ngữ âm yếu hoặc từ đồng âm.';

  List<ListeningPhoneticItem> get phoneticBreakdown {
    final list = <ListeningPhoneticItem>[];
    for (final e in missedEndings) {
      list.add(ListeningPhoneticItem(
          word: 'Âm cuối', auditoryPhenomenon: 'Nuốt âm đuôi', explanation: e));
    }
    for (final e in connectedSpeechTraps) {
      list.add(ListeningPhoneticItem(
          word: 'Nối âm', auditoryPhenomenon: 'Linking sound', explanation: e));
    }
    for (final e in weakFormsMissed) {
      list.add(ListeningPhoneticItem(
          word: 'Âm yếu', auditoryPhenomenon: 'Weak form', explanation: e));
    }
    for (final e in homophoneConfusions) {
      list.add(ListeningPhoneticItem(
          word: 'Đồng âm', auditoryPhenomenon: 'Homophone', explanation: e));
    }
    return list;
  }

  List<String> get earTrainingTips => [
        earTrainingTip,
        'Nghe lặp lại ở tốc độ 0.75x để xác định chính xác vị trí nối âm.',
        'Đối chiếu mặt chữ và nhại lại (shadowing) để rèn phản xạ cho tai.',
      ];

  String get encouragement => accuracyRate >= 80
      ? 'Kỹ năng nghe của bạn rất sắc bén! Tiếp tục duy trì phong độ nhé.'
      : 'Đừng lo lắng! Luyện nghe chép chính tả mỗi ngày 15 phút sẽ giúp tai bạn bắt nhịp cực nhanh.';
}

class ReadingDiagnosticResult {
  final String overallAssessment;
  final List<Map<String, String>> questionTypeAnalysis;
  final List<String> cognitivePitfalls;
  final List<Map<String, String>> valuableParaphrases;
  final String personalizedStrategy;

  const ReadingDiagnosticResult({
    required this.overallAssessment,
    required this.questionTypeAnalysis,
    required this.cognitivePitfalls,
    required this.valuableParaphrases,
    required this.personalizedStrategy,
  });

  List<ReadingTypeAccuracy> get accuracyByType => questionTypeAnalysis.map((m) {
        final correct = int.parse(m['correct']!);
        final total = int.parse(m['total']!);
        return ReadingTypeAccuracy(
          type: m['type']!,
          correct: correct,
          total: total,
          percentage: total == 0 ? 0 : (correct * 100 / total).round(),
        );
      }).toList();

  List<ReadingParaphraseItem> get valuableParaphrasesItems =>
      valuableParaphrases.map((m) {
        return ReadingParaphraseItem(
          questionSnippet: m['keyword'] ?? '',
          passageSnippet: m['evidence'] ?? '',
          meaning: m['meaning'] ?? '',
        );
      }).toList();

  List<String> get actionableAdvice => [
        personalizedStrategy,
        'Luôn gạch chân từ khóa trong câu hỏi trước khi rà soát bài đọc.',
        'Cảnh giác với các từ chỉ mức độ tuyệt đối (always, never, only).',
      ];
}
