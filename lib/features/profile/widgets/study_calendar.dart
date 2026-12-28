import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// Calendar dates are local ledger days, not inferred streak or proficiency.
class StudyCalendarDates {
  StudyCalendarDates(Set<String> values, DateTime today)
      : today = DateTime(today.year, today.month, today.day),
        days = Set.unmodifiable(_validDays(values, today));

  final DateTime today;
  final Set<String> days;

  static String key(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static Set<String> _validDays(Set<String> values, DateTime today) {
    final limit = DateTime(today.year, today.month, today.day);
    final result = <String>{};
    for (final value in values) {
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) continue;
      final date = DateTime.tryParse(value);
      if (date == null || date.year < 1 || key(date) != value ||
          date.isAfter(limit)) {
        continue;
      }
      result.add(value);
    }
    return result;
  }

  bool studied(DateTime day) => days.contains(key(day));

  DateTime get monday =>
      DateTime(today.year, today.month, today.day - today.weekday + 1);

  int monthCount(DateTime month) => days.where((day) =>
      day.startsWith(key(DateTime(month.year, month.month, 1)).substring(0, 7)))
      .length;
}

const _weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

class StudyWeekStrip extends StatelessWidget {
  const StudyWeekStrip({
    super.key,
    required this.calendar,
    this.embedded = false,
    this.onCalendar,
  });

  final StudyCalendarDates calendar;
  final bool embedded;
  final VoidCallback? onCalendar;

  @override
  Widget build(BuildContext context) {
    final monday = calendar.monday;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onCalendar == null)
          Text('Tuần này', style: Theme.of(context).textTheme.titleSmall)
        else
          Row(children: [
            Expanded(
              child: Text('Tuần này', style: Theme.of(context).textTheme.titleSmall),
            ),
            IconButton(
              tooltip: 'Xem lịch học',
              onPressed: onCalendar,
              icon: const Icon(Icons.calendar_today_outlined,
                  size: AppDimensions.iconSmall),
            ),
          ]),
        const SizedBox(height: AppSpace.s8),
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Column(children: [
                _Weekday(label: _weekdays[i]),
                _StudyDay(
                  day: DateTime(monday.year, monday.month, monday.day + i),
                  calendar: calendar,
                ),
              ]),
            ),
        ]),
      ],
    );
    if (embedded) return content;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s8),
        child: content,
      ),
    );
  }
}

class _Weekday extends StatelessWidget {
  const _Weekday({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 10),
  );
}

class _StudyDay extends StatelessWidget {
  const _StudyDay({required this.day, required this.calendar});

  final DateTime day;
  final StudyCalendarDates calendar;

  @override
  Widget build(BuildContext context) {
    final studied = calendar.studied(day);
    final dark = Theme.of(context).brightness == Brightness.dark;
    // The number overlays the original outlined flame. The three local
    // amber tones preserve >=3:1 for the flame and >=4.5:1 for the number
    // even where the glyph overlaps a stroke.
    final studiedFill = dark ? const Color(0xFF251B0D) : AppTheme.tintAmberBg;
    final studiedFlame =
        dark ? const Color(0xFF9B6420) : const Color(0xFFB57825);
    final studiedNumber =
        dark ? AppColors.of(context).onSurface : const Color(0xFF2B1605);
    return Semantics(
      label: '${StudyCalendarDates.key(day)}: ${studied ? 'Đã học' : 'Chưa ghi nhận học'}',
      excludeSemantics: true,
      child: Container(
        key: ValueKey('study-day-${StudyCalendarDates.key(day)}'),
        margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 1),
        decoration: BoxDecoration(
          color: studied ? studiedFill : null,
          border: day == calendar.today
              ? Border.all(color: AppColors.of(context).outline)
              : null,
          borderRadius: BorderRadius.circular(AppRadius.small),
        ),
        child: SizedBox(
          height: 34,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (studied)
                Icon(Icons.local_fire_department_outlined,
                    color: studiedFlame,
                    size: 32),
              Text('${day.day}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  color: studied ? studiedNumber : null,
                  fontWeight: studied ? FontWeight.bold : null,
                )),
            ],
          ),
        ),
      ),
    );
  }
}

class StudyCalendarSheet extends StatefulWidget {
  const StudyCalendarSheet({super.key, required this.calendar, this.onOpenHistory});

  final StudyCalendarDates calendar;
  final VoidCallback? onOpenHistory;

  @override
  State<StudyCalendarSheet> createState() => _StudyCalendarSheetState();
}

class _StudyCalendarSheetState extends State<StudyCalendarSheet> {
  late DateTime _month = DateTime(
      widget.calendar.today.year, widget.calendar.today.month);

  void _move(int delta) {
    final next = DateTime(_month.year, _month.month + delta);
    if (next.year < 1 || next.isAfter(widget.calendar.today)) return;
    setState(() => _month = next);
  }

  @override
  Widget build(BuildContext context) {
    final today = widget.calendar.today;
    final currentMonth = DateTime(today.year, today.month);
    final offset = _month.weekday - 1;
    final total = DateTime(_month.year, _month.month + 1, 0).day;
    final rows = (offset + total + 6) ~/ 7;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.s16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                  child: Text('Hoạt động học tập đã lưu',
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ]),
              Row(children: [
                IconButton(
                  tooltip: 'Tháng trước',
                  onPressed: _month.year == 1 && _month.month == 1
                      ? null : () => _move(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text('Tháng ${_month.month}/${_month.year}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium),
                ),
                IconButton(
                  tooltip: 'Tháng sau',
                  onPressed: _month.isBefore(currentMonth)
                      ? () => _move(1) : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ]),
              Text('${widget.calendar.monthCount(_month)} ngày học trong tháng',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: AppSpace.s12),
              Row(children: [
                for (final label in _weekdays)
                  Expanded(child: Center(child: _Weekday(label: label))),
              ]),
              for (var row = 0; row < rows; row++)
                Row(children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: row * 7 + col < offset ||
                              row * 7 + col >= offset + total
                          ? const SizedBox.shrink()
                          : _StudyDay(
                              day: DateTime(_month.year, _month.month,
                                  row * 7 + col - offset + 1),
                              calendar: widget.calendar),
                    ),
                ]),
              if (widget.onOpenHistory != null) ...[
                const SizedBox(height: AppSpace.s12),
                OutlinedButton(
                  onPressed: widget.onOpenHistory,
                  child: const Text('Danh sách ngày học'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
