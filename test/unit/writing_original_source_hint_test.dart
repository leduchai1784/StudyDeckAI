import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_completion.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_task1.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';

void main() {
  test('all seven authored hints are static source guidance, not scoring', () {
    for (final prompt in originalWritingTask1Prompts) {
      final visual = prompt.originalChart!;
      expect(visual.referenceHint, isNotEmpty);
      expect(visual.reviewHint, contains('Tự kiểm tra:'));
      expect(visual.reviewHint,
          contains('Đối chiếu dữ liệu gốc: ${visual.referenceHint}'));
      expect(visual.referenceHint, isNot(contains('Band')));
      expect(visual.referenceHint, isNot(contains('đúng bài')));
    }
  });

  test('bar reference matches original maximum, minimum, and endpoints', () {
    final bar = originalWritingTask1.originalChart! as WritingOriginalBarChart;
    final high = bar.points.reduce((a, b) => a.value >= b.value ? a : b);
    final low = bar.points.reduce((a, b) => a.value <= b.value ? a : b);
    expect(bar.referenceHint, contains('${high.label}: ${high.value} lượt (cao nhất)'));
    expect(bar.referenceHint, contains('${low.label}: ${low.value} lượt (thấp nhất)'));
    expect(bar.referenceHint,
        contains('${bar.points.first.label} ${bar.points.first.value}, '
            '${bar.points.last.label} ${bar.points.last.value} lượt'));
  });

  test('table, line and pie references match their exact authored values', () {
    final table = originalWritingTask1Table.originalChart! as WritingOriginalTable;
    final car = table.rows.firstWhere((row) => row.label == 'Car');
    final cycle = table.rows.firstWhere((row) => row.label == 'Cycle');
    final walk = table.rows.firstWhere((row) => row.label == 'Walk');
    expect(table.referenceHint,
        contains('Car giảm từ ${car.values.first}% (${table.columns.first}) '
            'xuống ${car.values.last}% (${table.columns.last})'));
    expect(table.referenceHint,
        contains('Cycle tăng từ ${cycle.values.first}% lên ${cycle.values.last}%'));
    expect(walk.values.first, walk.values.last);
    expect(table.referenceHint, contains('Walk giữ ${walk.values.first}%'));

    final line = originalWritingTask1Line.originalChart! as WritingOriginalLineChart;
    final printed = line.series.firstWhere((series) => series.label == 'Printed');
    final digital = line.series.firstWhere((series) => series.label == 'Digital');
    final year = line.labels.indexOf('2023');
    expect(line.referenceHint,
        contains('Printed giảm từ ${printed.values.first} xuống ${printed.values.last}'));
    expect(line.referenceHint,
        contains('Digital tăng từ ${digital.values.first} lên ${digital.values.last}'));
    expect(line.referenceHint,
        contains('Năm ${line.labels[year]}, Digital ${digital.values[year]}, '
            'Printed ${printed.values[year]}'));

    final pie = originalWritingTask1Pie.originalChart! as WritingOriginalPieChart;
    final venue = pie.rows.firstWhere((row) => row.label == 'Venue');
    final staff = pie.rows.firstWhere((row) => row.label == 'Staff');
    final promotion = pie.rows.firstWhere((row) => row.label == 'Promotion');
    final equipment = pie.rows.firstWhere((row) => row.label == 'Equipment');
    expect(pie.referenceHint,
        contains('Venue giảm từ ${venue.values.first}% xuống ${venue.values.last}%'));
    expect(pie.referenceHint,
        contains('Staff tăng từ ${staff.values.first}% lên ${staff.values.last}%'));
    expect(promotion.values.first, promotion.values.last);
    expect(equipment.values.first, equipment.values.last);
    expect(pie.referenceHint, contains('Promotion giữ ${promotion.values.first}%'));
    expect(pie.referenceHint, contains('Equipment giữ ${equipment.values.first}%'));
  });

  test('map, process and mixed references come from exact authored layouts', () {
    final map = originalWritingTask1Map.originalChart! as WritingOriginalMap;
    final old = map.layouts.first.rows;
    final current = map.layouts.last.rows;
    expect(map.referenceHint, contains('Tây bắc: ${old[0][0]} thành ${current[0][0]}'));
    expect(map.referenceHint, contains('đông bắc: ${old[0][2]} thành ${current[0][2]}'));
    expect(map.referenceHint, contains('đông nam: ${old[2][2]} thành ${current[2][2]}'));
    expect(old[0][1], current[0][1]);
    expect(old[2][1], current[2][1]);
    expect(map.referenceHint, contains('${old[0][1]} và ${old[2][1]} không đổi'));

    final process = originalWritingTask1Process.originalChart! as WritingOriginalProcess;
    expect(process.referenceHint,
        contains('${process.steps.length} bước theo thứ tự '
            '${process.steps.map((step) => step.label).join(', ')}'));

    final mixed = originalWritingTask1Mixed.originalChart! as WritingOriginalMixedChart;
    expect(mixed.referenceHint, contains('số lượt khách từ '
        '${mixed.bar.points.first.value} lên ${mixed.bar.points.last.value} nghìn'));
    expect(mixed.referenceHint, contains('chi tiêu bình quân từ '
        '£${mixed.table.rows.first.values.single} lên '
        '£${mixed.table.rows.last.values.single} mỗi khách'));
  });

  test('static guidance does not invalidate identical prompt data completion', () {
    const original = originalWritingTask1;
    final bar = original.originalChart! as WritingOriginalBarChart;
    final noHint = WritingPrompt(
      id: original.id,
      taskType: original.taskType,
      category: original.category,
      categoryLabel: original.categoryLabel,
      title: original.title,
      promptText: original.promptText,
      minWords: original.minWords,
      timeMinutes: original.timeMinutes,
      sampleEssayBand8: '',
      originalChart: WritingOriginalBarChart(
        title: bar.title,
        unit: bar.unit,
        maximum: bar.maximum,
        points: bar.points,
      ),
    );
    expect(originalWritingPromptFingerprint(noHint),
        originalWritingPromptFingerprint(original));
  });
}
