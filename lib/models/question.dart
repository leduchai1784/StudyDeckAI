class QuestionModel {
  final String id;
  final String quizId;
  final String? vocabularyId;
  final String? questionType; // multiple_choice, fill_blank, matching
  final String content;
  final dynamic options; // JSON object / List of options

  QuestionModel({
    required this.id,
    required this.quizId,
    this.vocabularyId,
    this.questionType,
    required this.content,
    this.options,
  });

  factory QuestionModel.fromJson(Map<String, dynamic> json) {
    PublicQuestionDto.validatePayload(json);
    return QuestionModel(
      id: json['id'] as String,
      quizId: json['quiz_id'] as String,
      vocabularyId: json['vocabulary_id'] as String?,
      questionType: json['question_type'] as String?,
      content: json['content'] as String,
      options: json['options'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'quiz_id': quizId,
      'vocabulary_id': vocabularyId,
      'question_type': questionType,
      'content': content,
      'options': options,
    };
  }
}

/// Safe wire contract for public.public_questions. Never carries scorer data.
class PublicQuestionDto {
  final String questionId;
  final String questionType;
  final String questionText;
  final Object? questionOptions;
  final Map<String, dynamic> displayMetadata;

  PublicQuestionDto._(this.questionId, this.questionType, this.questionText,
      this.questionOptions, this.displayMetadata);

  static void validatePayload(Object? value) {
    const forbidden = {
      'correct_answer',
      'correctanswer',
      'answer_key',
      'answerkey',
      'accepted_answers',
      'alternative_answers',
      'is_correct',
      'iscorrect',
      'correct',
      'answer_evidence',
      'scoring_rules',
      'private_rubric',
      'transcript_evidence',
      'correct_option_ids',
      'correct_answers',
      'answer_explanation',
      'private_transcript',
      'full_transcript',
      'transcript',
      'rubric',
    };
    if (value is Map) {
      for (final entry in value.entries) {
        if (forbidden.contains(entry.key.toString().toLowerCase())) {
          throw const FormatException('Scorer-only payload rejected');
        }
        validatePayload(entry.value);
      }
    } else if (value == 'SCORER_ONLY') {
      throw const FormatException('Scorer-only payload rejected');
    } else if (value is List) {
      for (final item in value) {
        validatePayload(item);
      }
    }
  }

  factory PublicQuestionDto.fromJson(Map<String, dynamic> json) {
    const fields = {
      'question_id',
      'question_type',
      'question_text',
      'question_options',
      'display_metadata',
    };
    if (json.length != fields.length || !fields.containsAll(json.keys)) {
      throw const FormatException('Invalid public question fields');
    }
    validatePayload(json);
    return PublicQuestionDto._(
      json['question_id'] as String,
      json['question_type'] as String,
      json['question_text'] as String,
      json['question_options'],
      Map<String, dynamic>.from(json['display_metadata'] as Map),
    );
  }

  Map<String, dynamic> toJson() => {
        'question_id': questionId,
        'question_type': questionType,
        'question_text': questionText,
        'question_options': questionOptions,
        'display_metadata': displayMetadata,
      };
}
