import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../models/writing_model.dart';

/// Distinct, native visuals with exact textual values. All numbers are
/// illustrative exercise inputs, never learner statistics.
class WritingOriginalChart extends StatelessWidget {
  final WritingOriginalVisual chart;

  const WritingOriginalChart({super.key, required this.chart});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Đề luyện tập do StudyDeck biên soạn · Số liệu minh họa'),
        const SizedBox(height: 8),
        Text(chart.title, style: text.titleSmall),
        const SizedBox(height: 4),
        switch (chart) {
          final WritingOriginalBarChart bar => _WritingBarChart(chart: bar),
          final WritingOriginalTable table => _WritingValueTable(
              unit: table.unit,
              rowHeading: table.rowHeading,
              columns: table.columns,
              rows: table.rows,
            ),
          final WritingOriginalLineChart line => _WritingLineChart(chart: line),
        },
      ],
    );
  }
}

class _WritingBarChart extends StatelessWidget {
  final WritingOriginalBarChart chart;

  const _WritingBarChart({required this.chart});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Scale: 0–${chart.maximum} ${chart.unit}',
            style: text.bodySmall),
        const SizedBox(height: 12),
        for (final point in chart.points)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              key: ValueKey('writing-chart-point-${point.label}'),
              label: '${point.label}: ${point.value} ${chart.unit}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: Text(point.label)),
                      const SizedBox(width: 8),
                      Text('${point.value}', style: text.labelLarge),
                    ],
                  ),
                  const SizedBox(height: 3),
                  LayoutBuilder(
                    builder: (_, constraints) => Stack(
                      children: [
                        Container(
                          height: 12,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        Container(
                          key: ValueKey('writing-chart-bar-${point.label}'),
                          width: constraints.maxWidth *
                              point.value / chart.maximum,
                          height: 12,
                          decoration: BoxDecoration(
                            color: colors.primary,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _WritingValueTable extends StatelessWidget {
  final String unit;
  final String rowHeading;
  final List<String> columns;
  final List<WritingTableRow> rows;

  const _WritingValueTable({
    required this.unit,
    required this.rowHeading,
    required this.columns,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    Widget cell(String value, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 5),
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: bold
                ? text.labelMedium?.copyWith(fontWeight: FontWeight.bold)
                : text.bodySmall,
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Unit: $unit', style: text.bodySmall),
        const SizedBox(height: 8),
        Table(
          key: const ValueKey('writing-original-data-table'),
          border: TableBorder.all(color: colors.outlineVariant),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: const {0: FlexColumnWidth(1.15)},
          children: [
            TableRow(
              decoration: BoxDecoration(color: colors.surfaceContainerHigh),
              children: [
                cell(rowHeading, bold: true),
                for (final heading in columns) cell(heading, bold: true),
              ],
            ),
            for (final row in rows)
              TableRow(children: [
                cell(row.label, bold: true),
                for (var i = 0; i < columns.length; i++)
                  Semantics(
                    key: ValueKey('writing-data-${row.label}-${columns[i]}'),
                    label: '${row.label}, ${columns[i]}: ${row.values[i]} $unit',
                    excludeSemantics: true,
                    child: cell('${row.values[i]}'),
                  ),
              ]),
          ],
        ),
      ],
    );
  }
}

/// The series use both colour and distinct circle/square markers. Exact
/// values are also available as a responsive table for screen-reader users.
class _WritingLineChart extends StatelessWidget {
  final WritingOriginalLineChart chart;

  const _WritingLineChart({required this.chart});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final seriesColors = [colors.primary, colors.onSurfaceVariant];
    const axisWidth = 30.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Scale: 0–${chart.maximum} ${chart.unit}',
            style: text.bodySmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (var i = 0; i < chart.series.length; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(i == 0 ? Icons.circle : Icons.square,
                      size: 12, color: seriesColors[i]),
                  const SizedBox(width: 4),
                  Text(chart.series[i].label, style: text.labelMedium),
                ],
              ),
          ],
        ),
        const SizedBox(height: 10),
        ExcludeSemantics(
          child: SizedBox(
            height: 148,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: axisWidth,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var i = 0; i < 4; i++)
                        Text('${chart.maximum - (chart.maximum * i / 3).round()}',
                            style: text.labelSmall),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: CustomPaint(
                      key: const ValueKey('writing-original-line-plot'),
                      painter: _WritingLinePainter(
                        chart: chart,
                        seriesColors: seriesColors,
                        gridColor: colors.outlineVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: axisWidth),
          child: Row(
            children: [
              for (final label in chart.labels)
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: text.labelSmall),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _WritingValueTable(
          unit: chart.unit,
          rowHeading: 'Year',
          columns: chart.series.map((series) => series.label).toList(),
          rows: [
            for (var i = 0; i < chart.labels.length; i++)
              WritingTableRow(chart.labels[i],
                  [for (final series in chart.series) series.values[i]]),
          ],
        ),
      ],
    );
  }
}

class _WritingLinePainter extends CustomPainter {
  final WritingOriginalLineChart chart;
  final List<Color> seriesColors;
  final Color gridColor;

  const _WritingLinePainter({
    required this.chart,
    required this.seriesColors,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (var i = 0; i < chart.series.length; i++) {
      final values = chart.series[i].values;
      final positions = [
        for (var j = 0; j < values.length; j++)
          Offset(size.width * (j + 0.5) / values.length,
              size.height * (1 - values[j] / chart.maximum)),
      ];
      final line = Paint()
        ..color = seriesColors[i]
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      for (var j = 1; j < positions.length; j++) {
        canvas.drawLine(positions[j - 1], positions[j], line);
      }
      final marker = Paint()..color = seriesColors[i];
      for (final point in positions) {
        if (i == 0) {
          canvas.drawCircle(point, 3.5, marker);
        } else {
          canvas.drawRect(
              Rect.fromCenter(center: point, width: 7, height: 7), marker);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_WritingLinePainter oldDelegate) =>
      oldDelegate.chart != chart ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.seriesColors[0] != seriesColors[0] ||
      oldDelegate.seriesColors[1] != seriesColors[1];
}
