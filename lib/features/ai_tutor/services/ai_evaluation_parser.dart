import '../../skills/writing/models/writing_model.dart';
import '../../skills/speaking/models/speaking_model.dart';
import 'ai_error.dart';
import 'ai_response.dart';

class AiEvaluationParser {
  static double _band(Map<String, dynamic> data, String key) {
    final value = AiResponse.score(data, key, min: 1, max: 9);
    if (value * 2 != (value * 2).roundToDouble()) {
      throw const AiException(AiErrorCode.invalidResponse);
    }
    return value;
  }

  static WritingEvaluationResult writing(Map<String, dynamic> data,
      {required String text, required int wordCount, required bool task1}) {
    final corrections =
        AiResponse.objects(data, 'line_corrections').map((item) {
      final original = AiResponse.text(item, 'original_sentence');
      if (!text.contains(original)) {
        throw const AiException(AiErrorCode.invalidResponse);
      }
      return WritingLineCorrection(
        originalSentence: original,
        correctedSentence: AiResponse.text(item, 'corrected_sentence'),
        explanation: AiResponse.text(item, 'explanation'),
      );
    }).toList();
    return WritingEvaluationResult(
      overallBand: _band(data, 'overall_band'),
      wordCount: wordCount,
      criteria: [
        for (final item in [
          (
            'task_response',
            task1 ? 'Task Achievement' : 'Task Response',
            'Đáp ứng đề bài'
          ),
          ('coherence', 'Coherence & Cohesion', 'Mạch lạc và liên kết'),
          ('lexical', 'Lexical Resource', 'Vốn từ vựng'),
          ('grammar', 'Grammatical Range & Accuracy', 'Ngữ pháp'),
        ])
          WritingCriterionScore(
            criterion: item.$2,
            criterionVi: item.$3,
            score: _band(data, '${item.$1}_score'),
            feedback: AiResponse.text(data, '${item.$1}_feedback'),
          ),
      ],
      lineCorrections: corrections,
      generalFeedback: AiResponse.text(data, 'general_feedback'),
      upgradedEssay: AiResponse.text(data, 'upgraded_essay'),
    );
  }

  static SpeakingEvaluationResult speaking(Map<String, dynamic> data,
      {required String text, required List<SpeakingVocabItem> vocabulary}) {
    return SpeakingEvaluationResult(
      overallBand: _band(data, 'overall_band'),
      criteria: [
        for (final item in [
          ('fluency', 'Fluency & Coherence', 'Trôi chảy và mạch lạc'),
          ('lexical', 'Lexical Resource', 'Vốn từ vựng'),
          ('grammar', 'Grammatical Range & Accuracy', 'Ngữ pháp'),
          ('pronunciation', 'Pronunciation', 'Phát âm'),
        ])
          SpeakingCriterionScore(
            criterion: item.$2,
            criterionVi: item.$3,
            score: _band(data, '${item.$1}_score'),
            feedback: AiResponse.text(data, '${item.$1}_feedback'),
          ),
      ],
      generalFeedback: AiResponse.text(data, 'general_feedback'),
      originalUserText: text,
      upgradedAnswer: AiResponse.text(data, 'upgraded_answer'),
      suggestedVocab: vocabulary,
    );
  }
}
