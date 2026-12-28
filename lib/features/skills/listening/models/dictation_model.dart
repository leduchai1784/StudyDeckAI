class DictationSentence {
  final int sentenceNumber;
  final String targetText;
  final String hint;
  final String translationVi;
  final String? audioUrl;
  final double? timeStart;
  final double? timeEnd;
  // Optional server row identity. Legacy/archive payloads retain nulls;
  // these fields alone never authorize a current source-bound receipt.
  final int? sourceRowId;
  final String? sourceExerciseId;

  const DictationSentence({
    required this.sentenceNumber,
    required this.targetText,
    this.hint = '',
    this.translationVi = '',
    this.audioUrl,
    this.timeStart,
    this.timeEnd,
    this.sourceRowId,
    this.sourceExerciseId,
  });

  /// Gợi ý câu: Nếu hint rỗng, tự động tạo chữ cái đầu kèm gạch dưới (VD: "Good morning" -> "G___ m______")
  String get effectiveHint {
    if (hint.isNotEmpty) return hint;
    return generateHint(targetText);
  }

  static String generateHint(String text) {
    return text.split(' ').map((w) {
      if (w.length <= 1) return w;
      return '${w[0]}${'_' * (w.length - 1)}';
    }).join(' ');
  }

  factory DictationSentence.fromJson(Map<String, dynamic> json) {
    final text = json['targetText'] as String? ??
        json['target_text'] as String? ??
        json['text'] as String? ??
        '';
    final hintVal = json['hint'] as String?;
    return DictationSentence(
      sentenceNumber: (json['sentenceNumber'] as num?)?.toInt() ??
          (json['sentence_number'] as num?)?.toInt() ??
          (json['num'] as num?)?.toInt() ??
          1,
      targetText: text,
      sourceRowId: json['id'] is int ? json['id'] as int : null,
      sourceExerciseId: json['exercise_id'] is String
          ? json['exercise_id'] as String : null,
      hint: (hintVal != null && hintVal.isNotEmpty)
          ? hintVal
          : generateHint(text),
      translationVi: json['translationVi'] as String? ??
          json['translation_vi'] as String? ??
          '',
      audioUrl: json['audioUrl'] as String? ??
          json['audio_url'] as String? ??
          json['audio'] as String?,
      timeStart: (json['timeStart'] as num?)?.toDouble() ??
          (json['time_start'] as num?)?.toDouble() ??
          (json['start'] as num?)?.toDouble(),
      timeEnd: (json['timeEnd'] as num?)?.toDouble() ??
          (json['time_end'] as num?)?.toDouble() ??
          (json['end'] as num?)?.toDouble(),
    );
  }

  /// Normalize and check user input against targetText
  bool isAccurate(String userInput) {
    final cleanUser = _normalize(userInput);
    final cleanTarget = _normalize(targetText);
    return cleanUser == cleanTarget;
  }

  /// Aligns the visible reference words with one deterministic longest common
  /// subsequence of the normalized response. Punctuation-only tokens are
  /// displayed but not scored, just as in the original coverage formula.
  List<DictationWordMatch> alignTargetWords(String userInput) {
    final userWords = _splitWords(_normalize(userInput));
    final originalWords = _splitWords(targetText);
    final normalizedWords = originalWords.map(_normalize).toList();
    final targetIndices = [
      for (var i = 0; i < normalizedWords.length; i++)
        if (normalizedWords[i].isNotEmpty) i,
    ];
    final targetWords = [
      for (final index in targetIndices) normalizedWords[index],
    ];
    final matchedIndices = <int>{};
    final m = userWords.length;
    final n = targetWords.length;

    if (m > 0 && n > 0) {
      // Suffix LCS lengths permit a forward walk. With repeated words, prefer
      // the earliest available target match, and on ties skip an input word
      // rather than a target word. The chosen alignment is stable and optimal.
      final dp = List.generate(m + 1, (_) => List<int>.filled(n + 1, 0));
      for (var i = m - 1; i >= 0; i--) {
        for (var j = n - 1; j >= 0; j--) {
          dp[i][j] = userWords[i] == targetWords[j]
              ? dp[i + 1][j + 1] + 1
              : dp[i + 1][j] >= dp[i][j + 1]
                  ? dp[i + 1][j]
                  : dp[i][j + 1];
        }
      }

      var i = 0, j = 0;
      while (i < m && j < n) {
        if (userWords[i] == targetWords[j]) {
          matchedIndices.add(targetIndices[j]);
          i++;
          j++;
        } else if (dp[i + 1][j] >= dp[i][j + 1]) {
          i++;
        } else {
          j++;
        }
      }
    }

    return [
      for (var i = 0; i < originalWords.length; i++)
        DictationWordMatch(
          originalWords[i],
          matched: normalizedWords[i].isEmpty
              ? null
              : matchedIndices.contains(i),
        ),
    ];
  }

  /// Existing LCS word-match ratio; unmatched extras do not increase coverage,
  /// and exact sentence correctness remains a separate comparison.
  double calculateAccuracy(String userInput) {
    var matched = 0;
    var total = 0;
    for (final word in alignTargetWords(userInput)) {
      if (word.matched == null) continue;
      total++;
      if (word.matched == true) matched++;
    }
    return total == 0 ? 1.0 : matched / total;
  }

  static List<String> _splitWords(String text) => text
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList();

  static String _normalize(String s) {
    return s.toLowerCase().replaceAll(RegExp(r'[^\w\s]'), '').trim();
  }
}

/// A displayed target token; null denotes punctuation-only, not a wrong word.
class DictationWordMatch {
  const DictationWordMatch(this.text, {required this.matched});

  final String text;
  final bool? matched;
}

class DictationExercise {
  final String id;
  final String title;
  final String bandLevel;
  final String sourceTopic;
  final String
      category; // 'ielts_speaking', 'ted_ed', 'bbc_english', 'easy_english', 'conversations', 'numbers', 'spelling', 'general_tasks'
  final String description;
  final int durationMinutes;
  final int? declaredTotalSentences;
  final String? declaredDifficultyTier;
  final List<DictationSentence> sentences;

  const DictationExercise({
    required this.id,
    required this.title,
    required this.bandLevel,
    required this.sourceTopic,
    this.category = 'ielts_speaking',
    this.description = '',
    required this.durationMinutes,
    this.declaredTotalSentences,
    this.declaredDifficultyTier,
    required this.sentences,
  });

  factory DictationExercise.fromJson(
    Map<String, dynamic> json, {
    List<DictationSentence>? sentencesOverride,
  }) {
    final parsedSentences = sentencesOverride ??
        (json['sentences'] as List<dynamic>? ?? [])
            .map((s) => DictationSentence.fromJson(s as Map<String, dynamic>))
            .toList();
    return DictationExercise(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      bandLevel: json['bandLevel'] as String? ??
          json['band_level'] as String? ??
          'Band 6.0 - 7.5',
      sourceTopic: json['sourceTopic'] as String? ??
          json['source_topic'] as String? ??
          json['topic'] as String? ??
          '',
      category: json['category'] as String? ?? 'general_tasks',
      description: json['description'] as String? ?? '',
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ??
          (json['duration_minutes'] as num?)?.toInt() ??
          5,
      declaredTotalSentences: (json['total_sentences'] as num?)?.toInt() ??
          (json['totalSentences'] as num?)?.toInt(),
      declaredDifficultyTier: json['difficulty_tier'] as String?,
      sentences: parsedSentences,
    );
  }

  DictationExercise copyWithSentences(List<DictationSentence> nextSentences) {
    return DictationExercise(
      id: id,
      title: title,
      bandLevel: bandLevel,
      sourceTopic: sourceTopic,
      category: category,
      description: description,
      durationMinutes: durationMinutes,
      declaredTotalSentences: nextSentences.length,
      declaredDifficultyTier: declaredDifficultyTier,
      sentences: nextSentences,
    );
  }

  int get totalSentences =>
      sentences.isNotEmpty ? sentences.length : (declaredTotalSentences ?? 0);

  /// Badge thời lượng và số câu chuẩn: "⏱ ~4p · 35 câu"
  String get badgeTimeAndCount =>
      '⏱ ~${durationMinutes}p · $totalSentences câu';

  /// Phân cấp độ: Dễ (<= 20), Vừa (21-35), Khó (36-50)
  String get difficultyTier {
    if (sentences.isEmpty &&
        declaredDifficultyTier != null &&
        declaredDifficultyTier!.trim().isNotEmpty) {
      return declaredDifficultyTier!.trim();
    }
    if (totalSentences <= 20) return 'Dễ';
    if (totalSentences <= 35) return 'Vừa';
    return 'Thử thách';
  }
}

class IpaQuestion {
  final String id;
  final String wordA;
  final String ipaA;
  final String meaningA;
  final String wordB;
  final String ipaB;
  final String meaningB;
  final String targetWord; // Must be wordA or wordB
  final String exampleSentence;

  const IpaQuestion({
    required this.id,
    required this.wordA,
    required this.ipaA,
    this.meaningA = '',
    required this.wordB,
    required this.ipaB,
    this.meaningB = '',
    required this.targetWord,
    this.exampleSentence = '',
  });

  factory IpaQuestion.fromRow(Map<String, dynamic> row) {
    return IpaQuestion(
      id: row['id']?.toString() ?? '',
      wordA: row['word_a']?.toString() ?? '',
      ipaA: row['ipa_a']?.toString() ?? '',
      meaningA: row['meaning_a']?.toString() ?? '',
      wordB: row['word_b']?.toString() ?? '',
      ipaB: row['ipa_b']?.toString() ?? '',
      meaningB: row['meaning_b']?.toString() ?? '',
      targetWord: row['target_word']?.toString() ?? '',
      exampleSentence: row['example_sentence']?.toString() ?? '',
    );
  }

  bool isTargetWordA() => targetWord == wordA;
}

enum IpaSoundType { vowel, consonant }

class IpaMinimalPairCategory {
  final String id;
  final String soundPairTitle; // e.g. "/æ/ – /e/"
  final String wordPairLabel; // e.g. "bad / bed"
  final IpaSoundType soundType;
  final String description;
  final List<IpaQuestion> questions;

  // Only directly constructed local pairs may infer their size.
  final int? declaredTotalQuestions;

  const IpaMinimalPairCategory({
    this.declaredTotalQuestions,
    required this.id,
    required this.soundPairTitle,
    required this.wordPairLabel,
    this.soundType = IpaSoundType.vowel,
    required this.description,
    required this.questions,
  });

  factory IpaMinimalPairCategory.fromRow(
    Map<String, dynamic> row, {
    List<IpaQuestion> questions = const [],
  }) {
    final count = row['total_questions'];
    final typeStr = row['sound_type']?.toString().toLowerCase();
    return IpaMinimalPairCategory(
      declaredTotalQuestions: count is int ? count : 0,
      id: row['id']?.toString() ?? '',
      soundPairTitle: row['sound_pair_title']?.toString() ?? '',
      wordPairLabel: row['word_pair_label']?.toString() ?? '',
      soundType:
          typeStr == 'consonant' ? IpaSoundType.consonant : IpaSoundType.vowel,
      description: row['description']?.toString() ?? '',
      questions: questions,
    );
  }
}
