import 'dart:convert';
import 'dart:io';
import '../../../core/storage/user_scoped_storage.dart';
import '../../../core/storage/user_scope.dart';
import '../models/chat_message_model.dart';
import '../../skills/speaking/models/speaking_shadowing_model.dart';
import 'ai_diagnostics.dart';
import 'ai_error.dart';
import 'ai_gateway.dart';
import 'ai_response.dart';
export 'ai_diagnostics.dart';

class GeminiAiTutorService {
  factory GeminiAiTutorService() =>
      GeminiAiTutorService._(AiGateway.supabaseChat());
  GeminiAiTutorService._(this._gateway);
  GeminiAiTutorService.forTesting(AiGateway gateway) : _gateway = gateway;

  final AiGateway _gateway;
  bool get isAvailable => _gateway.isAvailable;
  final UserScopedStorage _storage = UserScopedStorage();
  static const _storageKey = 'studydeck_ai_tutor_chat_history_v1';
  static const _threadRevisionKey = 'studydeck_ai_tutor_thread_revision_v1';
  List<ChatMessageModel> _messages = [];
  bool _isLoaded = false;
  bool _sending = false;
  int _requestVersion = 0;
  List<ChatMessageModel> get messages =>
      _storage.lease.isCurrent ? List.unmodifiable(_messages) : const [];

  void cancelCurrentRequest() {
    ++_requestVersion;
  }

  Future<void> loadHistory() async {
    return _storage.run(() async {
      if (_isLoaded) return;
      final prefs = await _storage.open();
      _messages = _decodeHistory(prefs.getString(_storageKey)).messages;
      _storage.lease.validate();
      _isLoaded = true;
    });
  }

  static ({
    List<ChatMessageModel> messages,
    List<Map<String, dynamic>> storedRows
  }) _decodeHistory(String? raw) {
    if (raw == null) return (messages: [], storedRows: []);
    try {
      final rows = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      final messages = rows.map(ChatMessageModel.fromJson).toList();
      // Preserve saved materials rows byte-for-field on a later send. The
      // validated presentation is never a migration or a deletion of old
      // history. Ordinary chat keeps its normalized content, but retains the
      // exact historical timestamp (including an absent or invalid value).
      return (
        messages: messages,
        storedRows: [
          for (var i = 0; i < messages.length; i++)
            if (!messages[i].isUser &&
                messages[i].modeTag == 'studydeck_materials')
              rows[i]
            else
              (messages[i].toJson()..remove('timestamp'))
                ..addAll({
                  if (rows[i].containsKey('timestamp'))
                    'timestamp': rows[i]['timestamp'],
                }),
        ]
      );
    } catch (_) {
      // A malformed row or envelope must never become an empty snapshot.
      // A new send would otherwise replace every previously saved message.
      throw const AiHistoryReadException();
    }
  }

  Future<void> clearHistory() async {
    ++_requestVersion;
    await _storage.run(() async {
      final prefs = await _storage.open();
      await prefs.remove(_storageKey);
      final revision = prefs.getInt(_threadRevisionKey) ?? 0;
      await prefs.setInt(_threadRevisionKey, revision + 1);
    });
    _storage.lease.validate();
    _messages.clear();
  }

  /// Check readability before a paid document request. A cleared thread must
  /// not be revived by a late response.
  Future<int> prepareDocumentHistory() => _storage.run(() async {
        _storage.lease.validate(writing: true);
        final prefs = await _storage.open();
        _decodeHistory(prefs.getString(_storageKey));
        return prefs.getInt(_threadRevisionKey) ?? 0;
      });

  /// Only the completed exchange is retained, never document bytes or paths.
  /// Reusing its timestamp makes a save retry idempotent without another send.
  Future<void> saveDocumentExchange({
    required String question,
    required String answer,
    required String filename,
    required bool incomplete,
    required DateTime timestamp,
    required int revision,
  }) async {
    final messages = await _storage.run(() async {
      _storage.lease.validate(writing: true);
      final prefs = await _storage.open();
      if ((prefs.getInt(_threadRevisionKey) ?? 0) != revision) {
        throw const AiException(AiErrorCode.cancelled);
      }
      final history = _decodeHistory(prefs.getString(_storageKey));
      final id = 'document_${timestamp.microsecondsSinceEpoch}';
      final exchange = [
        ChatMessageModel(
            id: '${id}_user',
            text: question,
            isUser: true,
            timestamp: timestamp,
            modeTag: 'private_document',
            documentName: filename),
        ChatMessageModel(
            id: '${id}_ai',
            text: answer,
            isUser: false,
            timestamp: timestamp,
            modeTag: 'private_document',
            documentName: filename,
            incomplete: incomplete),
      ];
      final retained = history.messages
          .where((m) => m.id == exchange.first.id || m.id == exchange.last.id)
          .toList();
      if (retained.isNotEmpty) {
        if (jsonEncode(retained.map((m) => m.toJson()).toList()) !=
            jsonEncode(exchange.map((m) => m.toJson()).toList())) {
          throw const AiHistoryReadException();
        }
        return history.messages;
      }
      // Validate metadata through the same reader used after app restart.
      for (final message in exchange) {
        ChatMessageModel.fromJson(message.toJson());
      }
      await prefs.setString(
          _storageKey,
          jsonEncode([
            ...history.storedRows,
            ...exchange.map((message) => message.toJson()),
          ]));
      return [...history.messages, ...exchange];
    });
    _storage.lease.validate();
    _messages = messages;
    _isLoaded = true;
  }

  Future<String> sendMessage(
      {required String userText, String modeTag = 'general'}) async {
    if (_sending) throw const AiException(AiErrorCode.rateLimited);
    if (userText.trim().isEmpty) {
      throw const AiException(AiErrorCode.insufficientContext);
    }
    if (aiTutorPromptTooLong(userText)) {
      throw const AiChatPromptTooLongException();
    }
    _sending = true;
    final version = ++_requestVersion;
    try {
      void validateRequest() {
        _storage.lease.validate(writing: true);
        if (version != _requestVersion) {
          throw const AiException(AiErrorCode.cancelled);
        }
      }

      // Capture a private history snapshot under a short transaction. Never
      // hold the owner-wide storage queue while waiting for the network.
      final snapshot = await _storage.run(() async {
        validateRequest();
        final prefs = await _storage.open();
        return (
          raw: prefs.getString(_storageKey),
          revision: prefs.getInt(_threadRevisionKey) ?? 0,
        );
      });
      validateRequest();
      final history = _decodeHistory(snapshot.raw);
      final previous = history.messages;
      const materialsMode = 'studydeck_materials';
      final grounded = modeTag == materialsMode;
      final output = await _request(grounded ? 'rag_chat' : 'chat', {
        'text': userText.trim(),
        'mode': modeTag,
        'history': grounded
            ? const <Map<String, String>>[]
            : previous.reversed
                .where((m) =>
                    m.modeTag != materialsMode &&
                    m.modeTag != 'private_document')
                .take(16)
                .toList()
                .reversed
                .map((m) =>
                    {'role': m.isUser ? 'user' : 'assistant', 'text': m.text})
                .toList(),
      });
      validateRequest();
      final response =
          grounded ? TutorGroundedReply.fromResponse(output) : null;
      final reply = response?.text ?? AiResponse.text(output, 'text');

      final result = await _storage.run(() async {
        validateRequest();
        final prefs = await _storage.open();
        validateRequest();
        // A different screen/service may have cleared or updated the thread
        // during the request. Do not revive that history or overwrite it.
        if (prefs.getString(_storageKey) != snapshot.raw ||
            (prefs.getInt(_threadRevisionKey) ?? 0) != snapshot.revision) {
          throw const AiException(AiErrorCode.cancelled);
        }
        final now = DateTime.now();
        final next = [
          ...previous,
          ChatMessageModel(
              id: 'user_${now.microsecondsSinceEpoch}',
              text: userText.trim(),
              isUser: true,
              timestamp: now,
              modeTag: modeTag),
          ChatMessageModel(
              id: 'ai_${now.microsecondsSinceEpoch}',
              text: reply,
              citations: response?.citations ?? const [],
              isUser: false,
              timestamp: now,
              modeTag: modeTag),
        ];
        await prefs.setString(
            _storageKey,
            jsonEncode([
              ...history.storedRows,
              for (final message in next.skip(previous.length))
                message.toJson(),
            ]));
        return (reply: reply, messages: next);
      });
      validateRequest();
      _messages = result.messages;
      return result.reply;
    } on UserScopeException {
      throw const AiException(AiErrorCode.cancelled);
    } finally {
      _sending = false;
    }
  }

  Future<Map<String, dynamic>> _request(
      String operation, Map<String, dynamic> input) async {
    try {
      _storage.lease.validate();
      if (_storage.lease.owner == null) {
        throw const AiException(AiErrorCode.unauthorized);
      }
      final output = await _gateway.request(operation, input);
      _storage.lease.validate();
      return output;
    } on UserScopeException {
      throw const AiException(AiErrorCode.cancelled);
    }
  }

  Future<String> evaluatePromptDirect(String prompt) async =>
      AiResponse.text(await _request('feedback', {'text': prompt}), 'text');

  Future<Map<String, dynamic>> evaluateWriting(
          {required String prompt, required String text}) =>
      _request('writing', {'prompt': prompt, 'text': text});

  Future<Map<String, dynamic>> evaluateSpeaking(
      {required String question,
      required String text,
      String? audioFilePath}) async {
    if (audioFilePath == null) {
      throw const AiException(AiErrorCode.insufficientContext);
    }
    return _media(
        File(audioFilePath), 'speaking', {'question': question, 'text': text});
  }

  Future<Map<String, dynamic>> _media(
      File file, String operation, Map<String, dynamic> input) async {
    try {
      final size = await file.length();
      if (size == 0) throw const AiException(AiErrorCode.empty);
      if (size > 8 * 1024 * 1024) {
        throw const AiException(AiErrorCode.insufficientContext);
      }
      return await _request(operation, {
        ...input,
        'extension': file.path.split('.').last.toLowerCase(),
        'media': base64Encode(await file.readAsBytes()),
      });
    } on FileSystemException {
      throw const AiException(AiErrorCode.insufficientContext);
    }
  }

  Future<String?> extractTextFromImage(File file) async =>
      AiResponse.text(await _media(file, 'ocr', {}), 'text');

  Future<String?> transcribeAudio(File file) async =>
      AiResponse.text(await _media(file, 'transcription', {}), 'text');

  Future<ShadowingEvaluationResult> evaluateShadowingAudio({
    required String audioFilePath,
    required ShadowingSentence sentence,
    int durationSeconds = 0,
  }) async {
    final data = await _media(
        File(audioFilePath), 'shadowing', {'reference': sentence.englishText});
    final noSpeech = data['no_speech_detected'];
    if (noSpeech is! bool) throw const AiException(AiErrorCode.invalidResponse);
    final words = AiResponse.objects(data, 'words');
    final refWords = sentence.englishText
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (!noSpeech && words.length != refWords.length) {
      throw const AiException(AiErrorCode.invalidResponse);
    }
    final feedbacks = <ShadowingWordFeedback>[];
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      final status = switch (w['status']) {
        'correct' => ShadowingWordStatus.correct,
        'mispronounced' => ShadowingWordStatus.mispronounced,
        'missing' => ShadowingWordStatus.missing,
        _ => throw const AiException(AiErrorCode.invalidResponse),
      };
      final word = AiResponse.text(w, 'word');
      if (i >= refWords.length ||
          word.replaceAll(RegExp(r'[^a-zA-Z]'), '').toLowerCase() !=
              refWords[i].replaceAll(RegExp(r'[^a-zA-Z]'), '').toLowerCase()) {
        throw const AiException(AiErrorCode.invalidResponse);
      }
      feedbacks.add(ShadowingWordFeedback(
          word: refWords[i],
          isMatched: status == ShadowingWordStatus.correct,
          status: status,
          confidence: AiResponse.score(w, 'confidence', max: 1),
          phonetic: w['phonetic'] is String ? w['phonetic'] as String : null,
          tip: w['tip'] is String ? w['tip'] as String : null));
    }
    final accuracy = AiResponse.score(data, 'accuracy_score');
    final fluency = AiResponse.score(data, 'fluency_score');
    final completeness = AiResponse.score(data, 'completeness_score');
    if (noSpeech &&
        (accuracy != 0 ||
            fluency != 0 ||
            completeness != 0 ||
            words.isNotEmpty)) {
      throw const AiException(AiErrorCode.invalidResponse);
    }
    return ShadowingEvaluationResult(
        accuracyScore: accuracy,
        fluencyScore: fluency,
        completenessScore: completeness,
        wordFeedbacks: feedbacks,
        recordedAudioPath: audioFilePath,
        aiFeedback: AiResponse.text(data, 'ai_feedback'),
        noSpeechDetected: noSpeech,
        isLowMatch: accuracy < 40,
        audioDurationSeconds: durationSeconds);
  }

  Future<ListeningDiagnosticResult> evaluateListeningDiagnostic({
    required String targetText,
    required String userTranscription,
    String? topicTitle,
  }) async {
    final d = await _request('listening', {
      'reference': targetText,
      'transcription': userTranscription,
      'topic': topicTitle
    });
    return ListeningDiagnosticResult(
        accuracyRate: AiResponse.score(d, 'accuracy_rate'),
        missedEndings: AiResponse.strings(d, 'missed_endings'),
        connectedSpeechTraps: AiResponse.strings(d, 'connected_speech_traps'),
        weakFormsMissed: AiResponse.strings(d, 'weak_forms_missed'),
        homophoneConfusions: AiResponse.strings(d, 'homophone_confusions'),
        earTrainingTip: AiResponse.text(d, 'ear_training_tip'),
        keyPhoneticFocus: AiResponse.text(d, 'key_phonetic_focus'));
  }

  Future<ReadingDiagnosticResult> evaluateReadingDiagnostic({
    required String testTitle,
    required int correctCount,
    required int totalCount,
    required double bandScore,
    required List<Map<String, dynamic>> questionSummaries,
  }) async {
    final d = await _request(
        'reading', {'title': testTitle, 'questions': questionSummaries});
    final types = <Map<String, String>>[];
    // Accuracy counts come from submitted answers, never from model percentages.
    final counts = <String, List<int>>{};
    for (final q in questionSummaries) {
      final type = q['type'];
      if (type is! String || q['is_correct'] is! bool) {
        throw const AiException(AiErrorCode.insufficientContext);
      }
      final c = counts.putIfAbsent(type, () => [0, 0]);
      c[1]++;
      if (q['is_correct'] == true) c[0]++;
    }
    for (final item in AiResponse.objects(d, 'question_type_analysis')) {
      final type = AiResponse.text(item, 'type');
      final c = counts[type];
      if (c == null) throw const AiException(AiErrorCode.invalidResponse);
      types.add({
        'type': type,
        'correct': '${c[0]}',
        'total': '${c[1]}',
        'diagnosis': AiResponse.text(item, 'diagnosis')
      });
    }
    final paraphrases = AiResponse.objects(d, 'valuable_paraphrases')
        .map((p) => {
              'keyword': AiResponse.text(p, 'keyword'),
              'evidence': AiResponse.text(p, 'evidence'),
              'meaning': AiResponse.text(p, 'meaning'),
            })
        .toList();
    return ReadingDiagnosticResult(
        overallAssessment: AiResponse.text(d, 'overall_assessment'),
        questionTypeAnalysis: types,
        cognitivePitfalls: AiResponse.strings(d, 'cognitive_pitfalls'),
        valuableParaphrases: paraphrases,
        personalizedStrategy: AiResponse.text(d, 'personalized_strategy'));
  }
}
