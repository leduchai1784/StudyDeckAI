class EduWord {
  final int id;
  final String title;
  final String viword;
  final String description;
  final String videscription;
  final String transcription;
  final String example;
  final String exampleVi;
  final String level;
  final String? partOfSpeech;
  final String? customDeckId;

  String get displayMeaning => viword.trim().isNotEmpty ? viword.trim() : description.trim();

  EduWord({
    required this.id,
    required this.title,
    required this.viword,
    required this.description,
    required this.videscription,
    required this.transcription,
    required this.example,
    this.exampleVi = '',
    required this.level,
    this.partOfSpeech,
    this.customDeckId,
  });

  /// Chuẩn hóa ký hiệu loại từ theo chuẩn từ điển (n., v., adj., adv., ...)
  String get formattedPartOfSpeech {
    final raw = (partOfSpeech ?? '').trim().toLowerCase();
    if (raw.isEmpty) return '';
    const map = {
      'n': 'n.',
      'noun': 'n.',
      'v': 'v.',
      'verb': 'v.',
      'adj': 'adj.',
      'adjective': 'adj.',
      'adv': 'adv.',
      'adverb': 'adv.',
      'prep': 'prep.',
      'preposition': 'prep.',
      'conj': 'conj.',
      'conjunction': 'conj.',
      'pron': 'pron.',
      'pronoun': 'pron.',
      'det': 'det.',
      'determiner': 'det.',
      'interj': 'interj.',
    };
    return map[raw] ?? (raw.endsWith('.') ? raw : '$raw.');
  }

  // Clean and formatted IPA string (always nicely enclosed in /.../)
  String get formattedTranscription {
    if (transcription.isEmpty) return '';
    var cleaned = transcription.trim();
    // Remove any escape slashes
    cleaned = cleaned.replaceAll('\\', '');
    // Normalize square brackets if present [abc] -> abc
    if (cleaned.startsWith('[') && cleaned.endsWith(']')) {
      cleaned = cleaned.substring(1, cleaned.length - 1).trim();
    }
    // Remove duplicate slashes
    cleaned = cleaned.replaceAll('//', '/');
    if (!cleaned.startsWith('/')) {
      cleaned = '/$cleaned';
    }
    if (!cleaned.endsWith('/')) {
      cleaned = '$cleaned/';
    }
    return cleaned;
  }

  factory EduWord.fromJson(Map<String, dynamic> json) {
    final acf = json['acf'] as Map<String, dynamic>? ?? {};

    String getString(String key) {
      if (json[key] != null && json[key].toString().trim().isNotEmpty) {
        return json[key].toString().trim();
      }
      if (acf[key] != null && acf[key].toString().trim().isNotEmpty) {
        return acf[key].toString().trim();
      }
      return '';
    }

    final rawLevel = getString('level');
    final level = rawLevel.isNotEmpty ? rawLevel.toUpperCase() : 'A1';
    final pos = getString('part_of_speech').isNotEmpty
        ? getString('part_of_speech')
        : (getString('partOfSpeech').isNotEmpty
            ? getString('partOfSpeech')
            : getString('pos'));

    return EduWord(
      id: json['id'] is int ? json['id'] as int : int.tryParse(json['id'].toString()) ?? 0,
      title: (json['title'] as String? ?? '').trim(),
      viword: getString('viword'),
      description: getString('description'),
      videscription: getString('videscription'),
      transcription: getString('transcription'),
      example: getString('example'),
      exampleVi: getString('example_vi'),
      level: level,
      partOfSpeech: pos.isNotEmpty ? pos : null,
      customDeckId: (json['custom_deck_id'] ?? acf['custom_deck_id']) as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'part_of_speech': partOfSpeech,
      'custom_deck_id': customDeckId,
      'acf': {
        'viword': viword,
        'description': description,
        'videscription': videscription,
        'transcription': transcription,
        'example': example,
        'example_vi': exampleVi,
        'level': level,
        'part_of_speech': partOfSpeech,
        'custom_deck_id': customDeckId,
      }
    };
  }
}
