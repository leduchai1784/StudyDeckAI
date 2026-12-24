import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/storage/user_scope.dart';
import '../features/grammar/models/grammar_lesson_model.dart';
import 'assessment_service.dart';

/// Transport for the exact, separately enabled remaining Grammar practice release.
/// It never falls back to a generic RPC, local answer key, or another lesson.
class GrammarRemainingAssessmentService {
  GrammarRemainingAssessmentService(this._client, {UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture();

  static const backend = 'grammar_remaining_v1';
  // Public identifiers and counts only: no source answer keys or hashes.
  static const sectionCounts = <String, Map<String, int>>{
    'grm_01_word_forms': {
      'grm-word-forms_sub_1': 50,
      'grm-word-forms_sub_2': 52,
      'grm-word-forms_sub_3': 51,
      'grm-word-forms_sub_4': 50,
      'grm-word-forms_sub_5': 100,
    },
    'grm_03_pronouns': {
      'grm-pronouns_sub_1': 34,
      'grm-pronouns_sub_2': 33,
      'grm-pronouns_sub_3': 31,
      'grm-pronouns_sub_4': 98,
    },
    'grm_04_determiners': {
      'grm-determiners_sub_1': 30,
      'grm-determiners_sub_2': 31,
      'grm-determiners_sub_3': 29,
      'grm-determiners_sub_4': 90,
    },
    'grm_05_collocations': {
      'grm-collocations_sub_1': 29,
      'grm-collocations_sub_2': 29,
      'grm-collocations_sub_3': 29,
      'grm-collocations_sub_4': 102,
    },
    'grm_06_tenses': {
      'grm-tenses_sub_1': 30,
      'grm-tenses_sub_2': 30,
      'grm-tenses_sub_3': 30,
      'grm-tenses_sub_4': 30,
      'grm-tenses_sub_5': 30,
      'grm-tenses_sub_6': 30,
      'grm-tenses_sub_7': 30,
      'grm-tenses_sub_8': 30,
      'grm-tenses_sub_9': 30,
      'grm-tenses_sub_10': 30,
      'grm-tenses_sub_11': 30,
      'grm-tenses_sub_12': 30,
      'grm-tenses_sub_13': 200,
    },
    'grm_07_passive': {
      'grm-passive_sub_1': 50,
      'grm-passive_sub_2': 50,
      'grm-passive_sub_3': 49,
      'grm-passive_sub_4': 49,
      'grm-passive_sub_5': 100,
    },
    'grm_08_modals': {
      'grm-modals_sub_1': 44,
      'grm-modals_sub_2': 43,
      'grm-modals_sub_3': 43,
      'grm-modals_sub_4': 42,
      'grm-modals_sub_5': 100,
    },
    'grm_09_sv_agreement': {
      'grm-sv-agreement_sub_1': 29,
      'grm-sv-agreement_sub_2': 29,
      'grm-sv-agreement_sub_3': 29,
      'grm-sv-agreement_sub_4': 87,
    },
    'grm_10_imperatives': {
      'grm-imperatives_sub_1': 28,
      'grm-imperatives_sub_2': 28,
      'grm-imperatives_sub_3': 29,
      'grm-imperatives_sub_4': 85,
    },
    'grm_11_relative_clauses': {
      'grm-relative-clauses_sub_1': 49,
      'grm-relative-clauses_sub_2': 49,
      'grm-relative-clauses_sub_3': 48,
      'grm-relative-clauses_sub_4': 49,
      'grm-relative-clauses_sub_5': 100,
    },
    'grm_12_complex_sentences': {
      'grm-complex-sentences_sub_1': 40,
      'grm-complex-sentences_sub_2': 39,
      'grm-complex-sentences_sub_3': 39,
      'grm-complex-sentences_sub_4': 39,
      'grm-complex-sentences_sub_5': 39,
      'grm-complex-sentences_sub_6': 39,
      'grm-complex-sentences_sub_7': 39,
      'grm-complex-sentences_sub_8': 39,
      'grm-complex-sentences_sub_9': 100,
    },
    'grm_13_conditionals': {
      'grm-conditionals_sub_1': 39,
      'grm-conditionals_sub_2': 40,
      'grm-conditionals_sub_3': 39,
      'grm-conditionals_sub_4': 57,
      'grm-conditionals_sub_5': 100,
    },
    'grm_14_participle_clauses': {
      'grm-participle-clauses_sub_1': 38,
      'grm-participle-clauses_sub_2': 37,
      'grm-participle-clauses_sub_3': 30,
      'grm-participle-clauses_sub_4': 100,
    },
    'grm_15_reported_speech': {
      'grm-reported-speech_sub_1': 49,
      'grm-reported-speech_sub_2': 45,
      'grm-reported-speech_sub_3': 46,
      'grm-reported-speech_sub_4': 49,
      'grm-reported-speech_sub_5': 100,
    },
    'grm_16_comparatives': {
      'grm-comparatives_sub_1': 49,
      'grm-comparatives_sub_2': 49,
      'grm-comparatives_sub_3': 49,
      'grm-comparatives_sub_4': 48,
      'grm-comparatives_sub_5': 49,
      'grm-comparatives_sub_6': 100,
    },
    'grm_17_questions': {
      'grm-questions_sub_1': 49,
      'grm-questions_sub_2': 44,
      'grm-questions_sub_3': 44,
      'grm-questions_sub_4': 39,
      'grm-questions_sub_5': 100,
    },
    'grm_18_cleft_emphasis': {
      'grm-cleft-emphasis_sub_1': 29,
      'grm-cleft-emphasis_sub_2': 27,
      'grm-cleft-emphasis_sub_3': 26,
      'grm-cleft-emphasis_sub_4': 82,
    },
    'grm_19_parallelism_ellipsis': {
      'grm-parallelism-ellipsis_sub_1': 29,
      'grm-parallelism-ellipsis_sub_2': 29,
      'grm-parallelism-ellipsis_sub_3': 29,
      'grm-parallelism-ellipsis_sub_4': 87,
    },
    'grm_20_sentence_transformation': {
      'grm-sentence-transformation_sub_1': 28,
      'grm-sentence-transformation_sub_2': 27,
      'grm-sentence-transformation_sub_3': 26,
      'grm-sentence-transformation_sub_4': 27,
      'grm-sentence-transformation_sub_5': 100,
    },
    'grm_21_linking_words': {
      'grm-linking-words_sub_1': 29,
      'grm-linking-words_sub_2': 29,
      'grm-linking-words_sub_3': 29,
      'grm-linking-words_sub_4': 30,
      'grm-linking-words_sub_5': 100,
    },
    'grm_22_punctuation': {
      'grm-punctuation_sub_1': 29,
      'grm-punctuation_sub_2': 29,
      'grm-punctuation_sub_3': 29,
      'grm-punctuation_sub_4': 87,
    },
    'grm_23_advanced': {
      'grm-advanced_sub_1': 43,
      'grm-advanced_sub_2': 43,
      'grm-advanced_sub_3': 43,
      'grm-advanced_sub_4': 43,
      'grm-advanced_sub_5': 41,
      'grm-advanced_sub_6': 42,
      'grm-advanced_sub_7': 100,
    },
    'grm_24_common_mistakes': {
      'grm-common-mistakes_sub_1': 29,
      'grm-common-mistakes_sub_2': 29,
      'grm-common-mistakes_sub_3': 26,
      'grm-common-mistakes_sub_4': 84,
    },
    'grm_25_ielts_structures': {
      'grm-ielts-structures_sub_1': 50,
      'grm-ielts-structures_sub_2': 51,
      'grm-ielts-structures_sub_3': 50,
      'grm-ielts-structures_sub_4': 50,
      'grm-ielts-structures_sub_5': 106,
    },
    'b2_tenses_v2': {
      'b2-tenses-v2_sub_1': 20,
      'b2-tenses-v2_sub_2': 20,
      'b2-tenses-v2_sub_3': 20,
      'b2-tenses-v2_sub_4': 20,
      'b2-tenses-v2_sub_5': 20,
      'b2-tenses-v2_sub_6': 20,
      'b2-tenses-v2_sub_7': 20,
      'b2-tenses-v2_sub_8': 20,
      'b2-tenses-v2_sub_9': 20,
      'b2-tenses-v2_sub_10': 20,
    },
    'b7_gerund_infinitive': {
      'b7-gerund-infinitive_sub_1': 20,
      'b7-gerund-infinitive_sub_2': 20,
      'b7-gerund-infinitive_sub_3': 15,
      'b7-gerund-infinitive_sub_4': 15,
      'b7-gerund-infinitive_sub_5': 15,
      'b7-gerund-infinitive_sub_6': 15,
    },
    'b8_inversion': {
      'b8-inversion_sub_1': 20,
      'b8-inversion_sub_2': 20,
      'b8-inversion_sub_3': 20,
      'b8-inversion_sub_4': 20,
      'b8-inversion_sub_5': 20,
    },
    'b9_quantifiers': {
      'b9-quantifiers_sub_1': 20,
      'b9-quantifiers_sub_2': 20,
      'b9-quantifiers_sub_3': 20,
      'b9-quantifiers_sub_4': 20,
      'b9-quantifiers_sub_5': 20,
    },
    'b10_nominalization': {
      'b10-nominalization_sub_1': 20,
      'b10-nominalization_sub_2': 20,
      'b10-nominalization_sub_3': 20,
      'b10-nominalization_sub_4': 20,
      'b10-nominalization_sub_5': 20,
    },
    'b11_prepositions': {
      'b11-prepositions_sub_1': 18,
      'b11-prepositions_sub_2': 12,
      'b11-prepositions_sub_3': 12,
      'b11-prepositions_sub_4': 22,
      'b11-prepositions_sub_5': 16,
      'b11-prepositions_sub_6': 20,
    },
  };
  static final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
  final SupabaseClient _client;
  final UserLease _lease;

  static bool supportsLesson(String lesson) => sectionCounts.containsKey(lesson);

  static bool supports(String lesson, String section) =>
      sectionCounts[lesson]?.containsKey(section) ?? false;

  static bool _clean(Object? value) {
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key.toString()
            .replaceAll(RegExp('[^a-zA-Z0-9]'), '').toLowerCase();
        if (const {
          'correctindex', 'correctanswer', 'correctanswers', 'answer',
          'answerkey', 'acceptedanswers', 'alternativeanswers', 'iscorrect',
          'explanation', 'answerexplanation', 'transcript', 'fulltranscript',
          'transcriptevidence', 'targettext', 'targetword', 'rubric',
          'scoringrules',
        }.contains(key) || !_clean(entry.value)) {
          return false;
        }
      }
    } else if (value is List) {
      return value.every(_clean);
    }
    return true;
  }

  static String _questionSnapshot(List<GrammarQuestion> questions) =>
      jsonEncode([
        for (final q in questions) [q.id, q.questionText, q.options],
      ]);

  static void _requireExact(String lesson, GrammarSubTopic section) {
    if (!supports(lesson, section.id) ||
        section.questions.length != sectionCounts[lesson]?[section.id] ||
        section.questions.map((q) => q.id).toSet().length !=
            section.questions.length ||
        section.questions.any((q) =>
            q.id.isEmpty || q.options.length < 2 || q.hasAnswerKey)) {
      throw const FormatException('Invalid reference Grammar section');
    }
  }

  Future<Object?> _rpc(String rpc, Map<String, dynamic> params) async {
    _lease.validate(writing: true);
    final response = await _client.rpc(rpc, params: params);
    _lease.validate(writing: true);
    return response;
  }

  /// No credit for a lesson if the exact server release is unavailable or
  /// differs from the displayed public question IDs, text, options or order.
  Future<void> checkSection(String lesson, GrammarSubTopic section) async {
    _requireExact(lesson, section);
    final data = await _rpc('get_grammar_remaining_section', {
      'p_external': lesson,
      'p_section': section.id,
    });
    if (data is! Map || data['id'] != section.id || !_clean(data)) {
      throw const FormatException('Invalid Grammar release projection');
    }
    final server = GrammarSubTopic.fromJson(Map<String, dynamic>.from(data));
    _requireExact(lesson, server);
    if (_questionSnapshot(server.questions) !=
        _questionSnapshot(section.questions)) {
      throw const FormatException('Grammar release content mismatch');
    }
  }

  Future<String> begin(String lesson, GrammarSubTopic section, String key) async {
    _requireExact(lesson, section);
    if (!_uuid.hasMatch(key)) {
      throw const FormatException('Invalid exact Grammar submission key');
    }
    final data = await _rpc('begin_grammar_remaining_attempt', {
      'p_external': lesson,
      'p_section': section.id,
      'p_submission_key': key,
    });
    if (data is! Map || data.length != 2 ||
        data['attempt_id'] is! String ||
        !_uuid.hasMatch(data['attempt_id'] as String) ||
        data['total_questions'] != section.questions.length) {
      throw const FormatException('Invalid exact Grammar attempt');
    }
    return data['attempt_id'] as String;
  }

  Future<Map<String, dynamic>> submit(String lesson, GrammarSubTopic section,
      String attemptId, Map<String, String> answers) async {
    _requireExact(lesson, section);
    if (!_uuid.hasMatch(attemptId) ||
        answers.length != section.questions.length ||
        section.questions.any((q) {
          final value = answers[q.id];
          final index = value == null ? null : int.tryParse(value);
          return index == null || index < 0 || index >= q.options.length ||
              value != index.toString();
        })) {
      throw const FormatException('Incomplete Grammar answers');
    }
    final result = AssessmentService.validateOutcome(
      await _rpc('submit_grammar_remaining_answers', {
        'p_attempt_id': attemptId,
        'p_answers': answers,
      }),
    );
    if (result['result_id'] != attemptId ||
        result['total_questions'] != section.questions.length) {
      throw const FormatException('Mismatched exact Grammar score');
    }
    return result;
  }

  Future<Map<String, dynamic>> review(String lesson, GrammarSubTopic section,
      String attemptId, Map<String, String> answers) async {
    _requireExact(lesson, section);
    if (!_uuid.hasMatch(attemptId)) {
      throw const FormatException('Invalid exact Grammar attempt');
    }
    final data = await _rpc('get_grammar_remaining_review', {
      'p_attempt_id': attemptId,
    });
    if (data is! Map || data.length != 4 ||
        data['attempt_id'] != attemptId ||
        data['questions'] is! Map || data['transcripts'] is! Map ||
        (data['transcripts'] as Map).isNotEmpty ||
        data['submitted_answers'] is! Map) {
      throw const FormatException('Invalid exact Grammar review');
    }
    final reviewed = data['questions'] as Map;
    final submitted = data['submitted_answers'] as Map;
    if (reviewed.length != section.questions.length ||
        submitted.length != answers.length ||
        answers.length != section.questions.length ||
        section.questions.any((q) {
          final item = reviewed[q.id];
          if (item is! Map || item.length != 2 ||
              item['answer'] is! String || item['explanation'] is! String ||
              submitted[q.id] != answers[q.id]) {
            return true;
          }
          final raw = item['answer'] as String;
          final index = int.tryParse(raw);
          return index == null || index < 0 || index >= q.options.length ||
              raw != index.toString();
        })) {
      throw const FormatException('Mismatched Grammar review');
    }
    return Map<String, dynamic>.from(data);
  }
}
