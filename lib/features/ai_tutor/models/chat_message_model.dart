class TutorCitation {
  final String id;
  final String title;
  final int revision;
  final String excerpt;

  const TutorCitation(this.id, this.title, this.revision, this.excerpt);

  static List<TutorCitation> readList(Object? raw) {
    if (raw is! List) return const [];
    return List.unmodifiable(
      raw.take(3).map((citation) {
        if (citation is! Map) return null;
        final id = citation['id'];
        final title = citation['title'];
        final revision = citation['revision'];
        final excerpt = citation['excerpt'];
        if (id is! String ||
            id != id.trim() ||
            !RegExp(r'^sd-(grammar|vocab)-[a-z0-9-]{1,50}$').hasMatch(id) ||
            title is! String ||
            title.trim().isEmpty ||
            title.length > 150 ||
            revision is! int ||
            revision < 1 ||
            excerpt is! String ||
            excerpt.trim().isEmpty ||
            excerpt.length > 1000) {
          return null;
        }
        return TutorCitation(id, title, revision, excerpt);
      }).whereType<TutorCitation>(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'revision': revision,
        'excerpt': excerpt,
      };
}

/// A reference-shaped reply is not proof of an arbitrary explanation. Keep
/// the same extract-only contract for a new response and saved history.
class TutorGroundedReply {
  final String text;
  final List<TutorCitation> citations;
  const TutorGroundedReply._(this.text, this.citations);

  static const missing = TutorGroundedReply._(
      'Mình chưa tìm thấy học liệu StudyDeck đủ để trả lời câu này.', []);
  static const quotePrefix = 'Trích nguyên văn từ học liệu StudyDeck:\n\n';
  static const relatedExcerpt =
      'Đây là đoạn học liệu liên quan. Đoạn này không xác nhận toàn bộ câu hỏi; bấm nguồn bên dưới để đọc nguyên văn.';

  static TutorGroundedReply fromResponse(Map<String, dynamic> output) {
    if (output['grounding'] != 'reference_used') return missing;
    return fromSaved(output['text'], output['citations']);
  }

  /// Revalidate a saved snapshot before display. No network claim, no source
  /// lookup or write is made. An older answer with invalid or ambiguous source
  /// metadata cannot recover support simply by being in local history.
  static TutorGroundedReply fromSaved(Object? text, Object? raw) {
    if (raw is! List || raw.length != 1) return missing;
    final citations = TutorCitation.readList(raw);
    if (citations.length != 1) return missing;
    final source = citations.single;
    if (text == relatedExcerpt) {
      return TutorGroundedReply._(relatedExcerpt, citations);
    }
    if (text is! String || !text.startsWith(quotePrefix)) return missing;
    final quote = text.substring(quotePrefix.length).trim();
    if (quote.isEmpty || quote.length > 1000) return missing;
    // Older pilot versions sometimes saved a full note. Open only the
    // quote when it is verbatim within the retained source (whitespace only).
    String compact(String value) => value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (!compact(source.excerpt).contains(compact(quote))) return missing;
    return TutorGroundedReply._(quotePrefix + quote, [
      TutorCitation(source.id, source.title, source.revision, quote),
    ]);
  }
}

class ChatMessageModel {
  final String id;
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final List<TutorCitation> citations;
  final String? modeTag; // 'general', 'speaking', 'writing', 'grammar'

  const ChatMessageModel({
    required this.id,
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.modeTag = 'general',
    this.citations = const [],
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'isUser': isUser,
        'timestamp': timestamp.toIso8601String(),
        'modeTag': modeTag,
        if (citations.isNotEmpty)
          'citations': citations.map((citation) => citation.toJson()).toList(),
      };

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    final isUser = json['isUser'] as bool;
    final modeTag = json['modeTag'] as String? ?? 'general';
    final savedText = json['text'];
    final materials = !isUser && modeTag == 'studydeck_materials'
        ? TutorGroundedReply.fromSaved(savedText, json['citations'])
        : null;
    return ChatMessageModel(
      id: json['id'] as String,
      text: materials?.text ?? (savedText as String),
      isUser: isUser,
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      modeTag: modeTag,
      citations: materials?.citations ?? const [],
    );
  }
}
