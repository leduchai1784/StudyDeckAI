enum WritingTaskType {
  task1,
  task2,
  builder,
}

extension WritingTaskTypeExtension on WritingTaskType {
  String get label {
    switch (this) {
      case WritingTaskType.task1:
        return 'Task 1 (Báo cáo biểu đồ)';
      case WritingTaskType.task2:
        return 'Task 2 (Bài luận)';
      case WritingTaskType.builder:
        return 'Writing Builder';
    }
  }
}

enum WritingCategory {
  // Task 1
  barChart,
  lineGraph,
  pieChart,
  table,
  map,
  process,
  mixedGraph,
  // Task 2
  opinion,
  discussBoth,
  problemSolution,
  advantagesDisadvantages,
  twoPart,
}

extension WritingCategoryExtension on WritingCategory {
  String get label {
    switch (this) {
      case WritingCategory.barChart:
        return 'Bar Chart';
      case WritingCategory.lineGraph:
        return 'Line Graph';
      case WritingCategory.pieChart:
        return 'Pie Chart';
      case WritingCategory.table:
        return 'Table';
      case WritingCategory.map:
        return 'Map';
      case WritingCategory.process:
        return 'Process';
      case WritingCategory.mixedGraph:
        return 'Mixed Graph';
      case WritingCategory.opinion:
        return 'Opinion Essay';
      case WritingCategory.discussBoth:
        return 'Discuss Both Views';
      case WritingCategory.problemSolution:
        return 'Problem & Solution';
      case WritingCategory.advantagesDisadvantages:
        return 'Advantages & Disadvantages';
      case WritingCategory.twoPart:
        return 'Two-part Question';
    }
  }

  String get labelVi {
    switch (this) {
      case WritingCategory.barChart:
        return 'Biểu đồ cột';
      case WritingCategory.lineGraph:
        return 'Biểu đồ đường';
      case WritingCategory.pieChart:
        return 'Biểu đồ tròn';
      case WritingCategory.table:
        return 'Bảng số liệu';
      case WritingCategory.map:
        return 'Bản đồ';
      case WritingCategory.process:
        return 'Quy trình';
      case WritingCategory.mixedGraph:
        return 'Biểu đồ kết hợp';
      case WritingCategory.opinion:
        return 'Bày tỏ quan điểm';
      case WritingCategory.discussBoth:
        return 'Thảo luận 2 quan điểm';
      case WritingCategory.problemSolution:
        return 'Nguyên nhân & Giải pháp';
      case WritingCategory.advantagesDisadvantages:
        return 'Lợi ích & Tác hại';
      case WritingCategory.twoPart:
        return 'Câu hỏi kép';
    }
  }
}

class WritingVocabItem {
  final String word;
  final String ipa;
  final String type;
  final String meaning;
  final String example;

  const WritingVocabItem({
    required this.word,
    required this.ipa,
    required this.type,
    required this.meaning,
    required this.example,
  });
}

class BrainstormSection {
  final String title;
  final List<String> points;

  const BrainstormSection({
    required this.title,
    required this.points,
  });
}

class WritingAiBrainstorm {
  final String strategy;
  final List<BrainstormSection> sections;

  const WritingAiBrainstorm({
    required this.strategy,
    required this.sections,
  });
}

/// Typed local chart content. Never inferred from an external image URL.
class WritingChartPoint {
  final String label;
  final int value;

  const WritingChartPoint(this.label, this.value);
}

sealed class WritingOriginalVisual {
  final String title;
  final String unit;
  // Authored static reference facts, never a comparison against the essay.
  final String referenceHint;

  const WritingOriginalVisual({
    required this.title,
    required this.unit,
    this.referenceHint = '',
  });

  String _withReference(String guidance) => referenceHint.isEmpty
      ? guidance
      : '$guidance\n\nĐối chiếu dữ liệu gốc: $referenceHint';

  String get reviewHint => _withReference(
      'Tự kiểm tra: nêu xu hướng chính, so sánh các nhóm hoặc mốc thời gian '
      'và dùng đúng số liệu.');
}

class WritingOriginalBarChart extends WritingOriginalVisual {
  final int maximum;
  final List<WritingChartPoint> points;

  const WritingOriginalBarChart({
    required super.title,
    required super.unit,
    super.referenceHint,
    required this.maximum,
    required this.points,
  });
}

class WritingTableRow {
  final String label;
  final List<int> values;

  const WritingTableRow(this.label, this.values);
}

class WritingOriginalTable extends WritingOriginalVisual {
  final String rowHeading;
  final List<String> columns;
  final List<WritingTableRow> rows;

  const WritingOriginalTable({
    required super.title,
    required super.unit,
    super.referenceHint,
    required this.rowHeading,
    required this.columns,
    required this.rows,
  });
}

class WritingLineSeries {
  final String label;
  final List<int> values;

  const WritingLineSeries(this.label, this.values);
}

class WritingOriginalLineChart extends WritingOriginalVisual {
  final int maximum;
  final List<String> labels;
  final List<WritingLineSeries> series;

  const WritingOriginalLineChart({
    required super.title,
    required super.unit,
    super.referenceHint,
    required this.maximum,
    required this.labels,
    required this.series,
  });
}

class WritingOriginalPieChart extends WritingOriginalVisual {
  final List<String> periods;
  final List<WritingTableRow> rows;

  const WritingOriginalPieChart({
    required super.title,
    required super.unit,
    super.referenceHint,
    required this.periods,
    required this.rows,
  });
}

class WritingMapLayout {
  final String label;
  final List<List<String>> rows;

  const WritingMapLayout(this.label, this.rows);
}

class WritingOriginalMap extends WritingOriginalVisual {
  final List<WritingMapLayout> layouts;

  const WritingOriginalMap({
    required super.title,
    required super.unit,
    super.referenceHint,
    required this.layouts,
  });

  @override
  String get reviewHint => _withReference(
      'Tự kiểm tra: mô tả các thay đổi chính, vị trí và phần không đổi; '
      'không suy diễn nguyên nhân ngoài bản đồ.');
}

class WritingProcessStep {
  final String label;
  final String detail;

  const WritingProcessStep(this.label, this.detail);
}

class WritingOriginalProcess extends WritingOriginalVisual {
  final List<WritingProcessStep> steps;

  const WritingOriginalProcess({
    required super.title,
    required super.unit,
    super.referenceHint,
    required this.steps,
  });

  @override
  String get reviewHint => _withReference(
      'Tự kiểm tra: mô tả đúng thứ tự, đầu vào và kết quả; '
      'không bổ sung công đoạn ngoài sơ đồ.');
}

class WritingOriginalMixedChart extends WritingOriginalVisual {
  final WritingOriginalBarChart bar;
  final WritingOriginalTable table;

  const WritingOriginalMixedChart({
    required super.title,
    required super.unit,
    super.referenceHint,
    required this.bar,
    required this.table,
  });
}

class WritingPrompt {
  final String id;
  final WritingTaskType taskType;
  final WritingCategory category;
  final String categoryLabel;
  final String title;
  final String promptText;
  final String? imageUrl;
  // Only bundled, authored content can provide a verified visual here.
  final WritingOriginalVisual? originalChart;

  bool get isPreviewOnly =>
      taskType == WritingTaskType.task1 && originalChart == null;
  final int minWords;
  final int timeMinutes;
  final String targetBand;
  final int viewsCount;
  final WritingAiBrainstorm? aiBrainstorm;
  final String sampleEssayBand8;
  final List<WritingVocabItem> usefulVocab;

  const WritingPrompt({
    required this.id,
    required this.taskType,
    required this.category,
    required this.categoryLabel,
    required this.title,
    required this.promptText,
    this.imageUrl,
    this.originalChart,
    this.minWords = 250,
    this.timeMinutes = 40,
    this.targetBand = 'Band 7.5+',
    this.viewsCount = 0,
    this.aiBrainstorm,
    required this.sampleEssayBand8,
    this.usefulVocab = const [],
  });

  factory WritingPrompt.fromJson(Map<String, dynamic> json) {
    final brainstorm = json['aiBrainstorm'] as Map<String, dynamic>?;
    return WritingPrompt(
      id: json['id'] as String,
      taskType: WritingTaskType.values.byName(json['taskType'] as String),
      category: WritingCategory.values.byName(json['category'] as String),
      categoryLabel: json['categoryLabel'] as String,
      title: json['title'] as String,
      promptText: json['promptText'] as String,
      imageUrl: json['imageUrl'] as String?,
      minWords: json['minWords'] as int,
      timeMinutes: json['timeMinutes'] as int,
      targetBand: json['targetBand'] as String? ?? '',
      sampleEssayBand8: json['sampleEssayBand8'] as String? ?? '',
      aiBrainstorm: brainstorm == null
          ? null
          : WritingAiBrainstorm(
              strategy: brainstorm['strategy'] as String,
              sections: (brainstorm['sections'] as List)
                  .map((s) => BrainstormSection(
                        title: s['title'] as String,
                        points: List<String>.from(s['points'] as List),
                      ))
                  .toList(),
            ),
      usefulVocab: (json['usefulVocab'] as List? ?? [])
          .map((v) => WritingVocabItem(
                word: v['word'] as String,
                ipa: v['ipa'] as String,
                type: v['type'] as String,
                meaning: v['meaning'] as String,
                example: v['example'] as String,
              ))
          .toList(),
    );
  }

  /// Editorial study material; fixture popularity is never a learner statistic.
  Map<String, dynamic> toJson() => {
        'id': id,
        'taskType': taskType.name,
        'category': category.name,
        'categoryLabel': categoryLabel,
        'title': title,
        'promptText': promptText,
        'imageUrl': imageUrl,
        'minWords': minWords,
        'timeMinutes': timeMinutes,
        'targetBand': targetBand,
        'sampleEssayBand8': sampleEssayBand8,
        'aiBrainstorm': aiBrainstorm == null
            ? null
            : {
                'strategy': aiBrainstorm!.strategy,
                'sections': [
                  for (final s in aiBrainstorm!.sections)
                    {'title': s.title, 'points': s.points}
                ],
              },
        'usefulVocab': [
          for (final v in usefulVocab)
            {
              'word': v.word,
              'ipa': v.ipa,
              'type': v.type,
              'meaning': v.meaning,
              'example': v.example,
            }
        ],
      };
}

class WritingCriterionScore {
  final String criterion;
  final String criterionVi;
  final double score;
  final String feedback;

  const WritingCriterionScore({
    required this.criterion,
    required this.criterionVi,
    required this.score,
    required this.feedback,
  });
}

class WritingLineCorrection {
  final String originalSentence;
  final String correctedSentence;
  final String explanation;

  const WritingLineCorrection({
    required this.originalSentence,
    required this.correctedSentence,
    required this.explanation,
  });
}

class WritingEvaluationResult {
  final double overallBand;
  final List<WritingCriterionScore> criteria;
  final List<WritingLineCorrection> lineCorrections;
  final String generalFeedback;
  final String upgradedEssay;
  final int wordCount;

  const WritingEvaluationResult({
    required this.overallBand,
    required this.criteria,
    required this.lineCorrections,
    required this.generalFeedback,
    required this.upgradedEssay,
    required this.wordCount,
  });
}

class WritingTranslationItem {
  final String id;
  final int step; // 1: Cấu trúc câu, 2: Collocations & Vocab
  final String category;
  final String vietnameseSentence;
  final String englishSample;
  final List<String> keyCollocations;
  final String explanation;

  const WritingTranslationItem({
    required this.id,
    required this.step,
    required this.category,
    required this.vietnameseSentence,
    required this.englishSample,
    this.keyCollocations = const [],
    required this.explanation,
  });
}
