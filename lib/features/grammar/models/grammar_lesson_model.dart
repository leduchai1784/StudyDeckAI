class GrammarQuestion {
  final String id;
  final String questionText;
  final List<String> options;
  final int correctIndex;
  final String explanation;

  /// -1 means the public question has no answer key; it cannot be graded locally.
  bool get hasAnswerKey => correctIndex >= 0 && correctIndex < options.length;

  const GrammarQuestion({
    required this.id,
    required this.questionText,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'questionText': questionText,
        'options': options,
        'correctIndex': correctIndex,
        'explanation': explanation,
      };

  factory GrammarQuestion.fromJson(Map<String, dynamic> json) =>
      GrammarQuestion(
        id: json['id'] as String,
        questionText: json['questionText'] as String,
        options: List<String>.from(json['options'] as List),
        correctIndex: json['correctIndex'] as int? ?? -1,
        explanation: json['explanation'] as String? ?? '',
      );
}

class GrammarTheoryRow {
  final String title;
  final String usage;
  final String formula;
  final String example;

  const GrammarTheoryRow({
    required this.title,
    required this.usage,
    required this.formula,
    required this.example,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'usage': usage,
        'formula': formula,
        'example': example,
      };

  factory GrammarTheoryRow.fromJson(Map<String, dynamic> json) =>
      GrammarTheoryRow(
        title: json['title'] as String? ?? '',
        usage: json['usage'] as String? ?? '',
        formula: json['formula'] as String? ?? '',
        example: json['example'] as String? ?? '',
      );
}

class GrammarTheoryTable {
  final String heading;
  final List<String> headers;
  final List<List<String>> rows;

  const GrammarTheoryTable({
    required this.heading,
    required this.headers,
    required this.rows,
  });

  Map<String, dynamic> toJson() => {
        'heading': heading,
        'headers': headers,
        'rows': rows,
      };

  factory GrammarTheoryTable.fromJson(Map<String, dynamic> json) =>
      GrammarTheoryTable(
        heading: json['heading'] as String? ?? '',
        headers: (json['headers'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        rows: (json['rows'] as List<dynamic>?)
                ?.map((r) => (r as List<dynamic>)
                    .map((cell) => cell.toString())
                    .toList())
                .toList() ??
            const [],
      );
}

class GrammarTheorySection {
  final String sectionTitle;
  final String overview;
  final List<GrammarTheoryRow> rows;
  final List<String> examTips;

  const GrammarTheorySection({
    required this.sectionTitle,
    required this.overview,
    required this.rows,
    this.examTips = const [],
  });

  Map<String, dynamic> toJson() => {
        'sectionTitle': sectionTitle,
        'overview': overview,
        'rows': rows.map((r) => r.toJson()).toList(),
        'examTips': examTips,
      };

  factory GrammarTheorySection.fromJson(Map<String, dynamic> json) =>
      GrammarTheorySection(
        sectionTitle: json['sectionTitle'] as String? ?? '',
        overview: json['overview'] as String? ?? '',
        rows: (json['rows'] as List<dynamic>?)
                ?.map(
                    (r) => GrammarTheoryRow.fromJson(r as Map<String, dynamic>))
                .toList() ??
            const [],
        examTips: (json['examTips'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
      );
}

/// Mục nhỏ trong một chủ đề ngữ pháp (ví dụ: Danh từ đếm được, Mạo từ, Bài tập tổng hợp...)
class GrammarSubTopic {
  final String id;
  final String title;
  final int orderIndex;
  final List<String> theoryContent;
  final List<GrammarTheoryTable> theoryTables;
  final List<GrammarTheoryRow> theoryRows;
  final List<String> examTips;
  final List<GrammarQuestion> questions;
  final bool isMixedReview;

  const GrammarSubTopic({
    required this.id,
    required this.title,
    required this.orderIndex,
    this.theoryContent = const [],
    this.theoryTables = const [],
    this.theoryRows = const [],
    this.examTips = const [],
    this.questions = const [],
    this.isMixedReview = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'orderIndex': orderIndex,
        'theoryContent': theoryContent,
        'theoryTables': theoryTables.map((t) => t.toJson()).toList(),
        'theoryRows': theoryRows.map((r) => r.toJson()).toList(),
        'examTips': examTips,
        'questions': questions.map((q) => q.toJson()).toList(),
        'isMixedReview': isMixedReview,
      };

  factory GrammarSubTopic.fromJson(Map<String, dynamic> json) =>
      GrammarSubTopic(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        orderIndex: (json['orderIndex'] as num?)?.toInt() ?? 0,
        theoryContent: (json['theoryContent'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        theoryTables: (json['theoryTables'] as List<dynamic>?)
                ?.map((t) =>
                    GrammarTheoryTable.fromJson(t as Map<String, dynamic>))
                .toList() ??
            const [],
        theoryRows: (json['theoryRows'] as List<dynamic>?)
                ?.map(
                    (r) => GrammarTheoryRow.fromJson(r as Map<String, dynamic>))
                .toList() ??
            const [],
        examTips: (json['examTips'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        questions: (json['questions'] as List<dynamic>?)
                ?.map(
                    (q) => GrammarQuestion.fromJson(q as Map<String, dynamic>))
                .toList() ??
            const [],
        isMixedReview: json['isMixedReview'] as bool? ?? false,
      );
}

class GrammarLessonModel {
  final String id;
  final String slug;
  final String title;
  final String titleEn;
  final String titleVi;
  final String
      category; // 'reference' (Toàn tập 25 chủ đề) hoặc 'advanced' (Nâng cao theo Band)
  final int? partNumber; // 1 -> 6 (cho 6 phần toàn tập), 7 (cho nâng cao)
  final String?
      partTitle; // Tên phần lớn (e.g. 'Từ loại & cấu tạo từ', 'Động từ & thì'...)
  final String bandText; // e.g. 'Band 4.0 - 5.5', 'Band 6.0 - 7.0', 'Band 7.5+'
  final int durationMinutes;
  final int questionCount;
  final List<GrammarSubTopic> subtopics;
  final List<GrammarTheorySection> theorySections;
  final List<GrammarQuestion> questions;

  const GrammarLessonModel({
    required this.id,
    required this.slug,
    required this.title,
    required this.titleEn,
    required this.titleVi,
    required this.category,
    this.partNumber,
    this.partTitle,
    required this.bandText,
    this.durationMinutes = 15,
    required this.questionCount,
    this.subtopics = const [],
    required this.theorySections,
    required this.questions,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'slug': slug,
        'title': title,
        'titleEn': titleEn,
        'titleVi': titleVi,
        'category': category,
        'partNumber': partNumber,
        'partTitle': partTitle,
        'bandText': bandText,
        'durationMinutes': durationMinutes,
        'questionCount': questionCount,
        'subtopics': subtopics.map((s) => s.toJson()).toList(),
        'theorySections': theorySections.map((s) => s.toJson()).toList(),
        'questions': questions.map((q) => q.toJson()).toList(),
      };

  factory GrammarLessonModel.fromJson(Map<String, dynamic> json) {
    final subtopics = (json['subtopics'] as List<dynamic>?)
            ?.map((s) => GrammarSubTopic.fromJson(s as Map<String, dynamic>))
            .toList() ??
        const [];

    return GrammarLessonModel(
      id: json['id'] as String? ?? '',
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      titleEn: json['titleEn'] as String? ?? '',
      titleVi: json['titleVi'] as String? ?? '',
      category: json['category'] as String? ?? 'reference',
      partNumber: (json['partNumber'] as num?)?.toInt(),
      partTitle: json['partTitle'] as String?,
      bandText: json['bandText'] as String? ?? '',
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 15,
      questionCount: (json['questionCount'] as num?)?.toInt() ?? 0,
      subtopics: subtopics,
      theorySections: (json['theorySections'] as List<dynamic>?)
              ?.map((s) =>
                  GrammarTheorySection.fromJson(s as Map<String, dynamic>))
              .toList() ??
          const [],
      questions: (json['questions'] as List<dynamic>?)
              ?.map((q) => GrammarQuestion.fromJson(q as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}
