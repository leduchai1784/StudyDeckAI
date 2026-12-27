import 'dart:math' as math;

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
        const Text('Đề luyện tập do StudyDeck biên soạn · Dữ liệu minh họa'),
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
          final WritingOriginalPieChart pie => _WritingPieCharts(chart: pie),
          final WritingOriginalMap map => _WritingMapView(chart: map),
          final WritingOriginalProcess process => _WritingProcessFlow(chart: process),
          final WritingOriginalMixedChart mixed => _WritingMixedChart(chart: mixed),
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

class _WritingPieCharts extends StatelessWidget {
  final WritingOriginalPieChart chart;

  const _WritingPieCharts({required this.chart});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final sliceColors = [
      colors.primary,
      colors.tertiary,
      colors.onSurfaceVariant,
      colors.error,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Unit: ${chart.unit}', style: text.bodySmall),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < chart.periods.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    children: [
                      Text(chart.periods[i], style: text.titleSmall),
                      const SizedBox(height: 6),
                      AspectRatio(
                        aspectRatio: 1,
                        child: ExcludeSemantics(
                          child: CustomPaint(
                            key: ValueKey('writing-pie-${chart.periods[i]}'),
                            painter: _WritingPiePainter(
                              values: chart.rows.map((row) => row.values[i]).toList(),
                              sliceColors: sliceColors,
                              separator: colors.surface,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            for (var i = 0; i < chart.rows.length; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.square, size: 12, color: sliceColors[i]),
                  const SizedBox(width: 4),
                  Text(chart.rows[i].label, style: text.labelMedium),
                ],
              ),
          ],
        ),
        const SizedBox(height: 12),
        _WritingValueTable(
          unit: chart.unit,
          rowHeading: 'Category',
          columns: chart.periods,
          rows: chart.rows,
        ),
      ],
    );
  }
}

class _WritingPiePainter extends CustomPainter {
  final List<int> values;
  final List<Color> sliceColors;
  final Color separator;

  const _WritingPiePainter({
    required this.values,
    required this.sliceColors,
    required this.separator,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final edge = math.min(size.width, size.height) - 2;
    final bounds = Rect.fromCenter(
        center: size.center(Offset.zero), width: edge, height: edge);
    final total = values.fold<int>(0, (a, b) => a + b);
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = math.pi * 2 * values[i] / total;
      canvas.drawArc(bounds, start, sweep, true,
          Paint()..color = sliceColors[i]);
      canvas.drawArc(
        bounds,
        start,
        sweep,
        true,
        Paint()
          ..color = separator
          ..strokeWidth = 1
          ..style = PaintingStyle.stroke,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_WritingPiePainter oldDelegate) =>
      !_sameList(oldDelegate.values, values) ||
      !_sameList(oldDelegate.sliceColors, sliceColors) ||
      oldDelegate.separator != separator;
}

bool _sameList<T>(List<T> a, List<T> b) =>
    a.length == b.length &&
    Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

class _WritingMapView extends StatelessWidget {
  final WritingOriginalMap chart;

  const _WritingMapView({required this.chart});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    const northSouth = ['North', 'Centre', 'South'];
    const westEast = ['west', 'centre', 'east'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('North is at the top · ${chart.unit}', style: text.bodySmall),
        const SizedBox(height: 12),
        for (final layout in chart.layouts) ...[
          Text(layout.label, style: text.titleSmall),
          const SizedBox(height: 6),
          Table(
            key: ValueKey('writing-map-${layout.label}'),
            border: TableBorder.all(color: colors.outline),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(
                decoration: BoxDecoration(color: colors.surfaceContainerHighest),
                children: [
                  for (final direction in ['West', 'Centre', 'East'])
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: Text(direction,
                          textAlign: TextAlign.center, style: text.labelSmall),
                    ),
                ],
              ),
              for (var y = 0; y < layout.rows.length; y++)
                TableRow(children: [
                  for (var x = 0; x < layout.rows[y].length; x++)
                    Semantics(
                      key: ValueKey('writing-map-${layout.label}-$y-$x'),
                      label: '${layout.label}, ${northSouth[y]}-${westEast[x]}: '
                          '${layout.rows[y][x]}',
                      excludeSemantics: true,
                      child: Container(
                        constraints: BoxConstraints(
                            minHeight: 60 * MediaQuery.textScalerOf(context).scale(1)),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(4),
                        color: ['Path', 'Entrance'].contains(layout.rows[y][x])
                            ? colors.primaryContainer
                            : colors.surfaceContainerHigh,
                        child: Text(
                          layout.rows[y][x],
                          textAlign: TextAlign.center,
                          style: text.labelMedium?.copyWith(
                            color: ['Path', 'Entrance'].contains(layout.rows[y][x])
                                ? colors.onPrimaryContainer : colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                ]),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _WritingProcessFlow extends StatelessWidget {
  final WritingOriginalProcess chart;

  const _WritingProcessFlow({required this.chart});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(chart.unit, style: text.bodySmall),
        const SizedBox(height: 12),
        for (var i = 0; i < chart.steps.length; i++) ...[
          if (i > 0)
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Icon(Icons.arrow_downward_rounded,
                    color: colors.onSurfaceVariant),
              ),
            ),
          Semantics(
            key: ValueKey('writing-process-step-${i + 1}'),
            label: 'Step ${i + 1}: ${chart.steps[i].label}. '
                '${chart.steps[i].detail}',
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text('${i + 1}',
                        style: text.labelLarge?.copyWith(
                            color: colors.onPrimaryContainer)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(chart.steps[i].label, style: text.titleSmall),
                        const SizedBox(height: 4),
                        Text(chart.steps[i].detail, style: text.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WritingMixedChart extends StatelessWidget {
  final WritingOriginalMixedChart chart;

  const _WritingMixedChart({required this.chart});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(chart.bar.title, style: text.titleSmall),
        const SizedBox(height: 4),
        _WritingBarChart(chart: chart.bar),
        const Divider(height: 24),
        Text(chart.table.title, style: text.titleSmall),
        const SizedBox(height: 4),
        _WritingValueTable(
          unit: chart.table.unit,
          rowHeading: chart.table.rowHeading,
          columns: chart.table.columns,
          rows: chart.table.rows,
        ),
      ],
    );
  }
}
