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

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) =>
      ChatMessageModel(
        id: json['id'] as String,
        text: json['text'] as String,
        isUser: json['isUser'] as bool,
        timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
            DateTime.now(),
        modeTag: json['modeTag'] as String? ?? 'general',
        citations:
            json['isUser'] == false && json['modeTag'] == 'studydeck_materials'
                ? TutorCitation.readList(json['citations'])
                : const [],
      );
}
