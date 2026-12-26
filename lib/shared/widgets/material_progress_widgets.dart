import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../models/material_progress.dart';

LearningArea materialArea(MaterialModule module) => switch (module) {
      MaterialModule.cefr || MaterialModule.ielts => LearningArea.vocabulary,
      MaterialModule.grammar => LearningArea.grammar,
      MaterialModule.reading => LearningArea.reading,
      MaterialModule.listening => LearningArea.listening,
      MaterialModule.writing => LearningArea.writing,
      MaterialModule.speaking => LearningArea.speaking,
    };
IconData materialIcon(MaterialModule module) => switch (module) {
      MaterialModule.cefr => Icons.style_outlined,
      MaterialModule.ielts => Icons.school_outlined,
      MaterialModule.grammar => Icons.menu_book_outlined,
      MaterialModule.reading => Icons.chrome_reader_mode_outlined,
      MaterialModule.listening => Icons.headphones_outlined,
      MaterialModule.writing => Icons.edit_note_outlined,
      MaterialModule.speaking => Icons.mic_none_outlined,
    };

class LearningProgressBar extends StatelessWidget {
  const LearningProgressBar({super.key, required this.value, this.color});
  final double? value;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return value == null
        ? Text('Chưa xác định tiến độ',
            style: Theme.of(context).textTheme.bodySmall)
        : Semantics(
            value: '${(value!.clamp(0, 1) * 100).round()}%',
            child: LinearProgressIndicator(
                value: value!.clamp(0, 1),
                minHeight: 6,
                color: color ?? colors.primary,
                // Use the same darker track as the global progress theme in
                // dark mode; the medium outline tone obscures the area fill.
                backgroundColor: colors.brightness == Brightness.dark
                    ? colors.surfaceContainerHighest
                    : colors.outlineVariant,
                borderRadius: BorderRadius.circular(8)));
  }
}

class ProgressStatusIndicator extends StatelessWidget {
  const ProgressStatusIndicator(this.status, {super.key});
  final MaterialProgressStatus status;
  @override
  Widget build(BuildContext context) => Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 5,
          children: [
            Icon(
                switch (status) {
                  MaterialProgressStatus.completed =>
                    Icons.check_circle_outline,
                  MaterialProgressStatus.inProgress =>
                    Icons.play_circle_outline,
                  MaterialProgressStatus.reviewDue => Icons.schedule,
                  MaterialProgressStatus.notStarted =>
                    Icons.radio_button_unchecked,
                  MaterialProgressStatus.unavailable => Icons.info_outline,
                },
                size: 16,
                color: AppColors.of(context).onSurfaceVariant),
            Text(status.label, style: Theme.of(context).textTheme.labelMedium),
          ]);
}

class ModuleProgressCard extends StatelessWidget {
  const ModuleProgressCard(
      {super.key, required this.data, required this.onTap});
  final MaterialModuleProgress data;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final area = materialArea(data.module);
    final colors = AppColors.of(context);
    return Card(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                                color: area.backgroundFor(context),
                                borderRadius: BorderRadius.circular(12)),
                            child: Icon(materialIcon(data.module),
                                color: area.foregroundFor(context))),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Text(data.module.label,
                                style:
                                    Theme.of(context).textTheme.titleMedium)),
                        const Icon(Icons.chevron_right_rounded, size: 20),
                      ]),
                      const SizedBox(height: 12),
                      Text(
                          data.error ??
                              (data.activities.isEmpty
                                  ? 'Chưa có dữ liệu theo dõi'
                                  : '${data.completed}/${data.activities.length} học liệu đã hoàn thành trong phạm vi theo dõi'),
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant)),
                      const SizedBox(height: 10),
                      LearningProgressBar(
                          value: data.fraction,
                          color: area.foregroundFor(context)),
                      if (data.fraction != null) ...[
                        const SizedBox(height: 6),
                        Align(
                            alignment: Alignment.centerRight,
                            child: Text('${(data.fraction! * 100).round()}%',
                                style:
                                    Theme.of(context).textTheme.labelMedium)),
                      ],
                    ]))));
  }
}

class LessonProgressTile extends StatelessWidget {
  const LessonProgressTile(
      {super.key,
      required this.activity,
      required this.onTap,
      this.continueLabel});
  final MaterialActivity activity;
  final VoidCallback onTap;
  final String? continueLabel;
  @override
  Widget build(BuildContext context) {
    final a = activity;
    return Card(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(a.module.label,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color:
                              materialArea(a.module).foregroundFor(context))),
                  const SizedBox(height: 6),
                  Text(a.title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 10),
                  ProgressStatusIndicator(a.status),
                  const SizedBox(height: 12),
                  if (a.done != null && a.total != null)
                    Text(
                        '${a.done}/${a.total} ${a.module == MaterialModule.grammar ? 'bài đã ghi nhận' : '${a.module.unit} đã làm'}',
                        style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  LearningProgressBar(value: a.fraction),
                  if (a.fraction != null) ...[
                    const SizedBox(height: 6),
                    Text('${(a.fraction! * 100).round()}%',
                        style: Theme.of(context).textTheme.labelMedium),
                  ],
                  if (a.position != null) ...[
                    const SizedBox(height: 8),
                    Text('Vị trí gần nhất: ${a.position}',
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                  const SizedBox(height: 8),
                  Text(a.syncLabel,
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  OutlinedButton(
                      onPressed: onTap,
                      child: Text(continueLabel ?? 'Xem tiến độ')),
                ])));
  }
}

/// Counts explicit saved responses; cursor is a separate piece of information.
class LearningSessionProgressHeader extends StatelessWidget {
  const LearningSessionProgressHeader(
      {super.key,
      required this.title,
      required this.done,
      required this.total,
      required this.position,
      this.onBack,
      this.actions = const [],
      this.unit = 'câu đã trả lời'});
  final String title, unit;
  final int done, total, position;
  final VoidCallback? onBack;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Material(
      color: AppColors.of(context).surface,
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              if (onBack != null)
                IconButton(
                    onPressed: onBack,
                    tooltip: 'Quay lại',
                    icon: const Icon(Icons.chevron_left)),
              Expanded(
                  child: Text(title,
                      style: Theme.of(context).textTheme.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis)),
              ...actions,
            ]),
            const SizedBox(height: 6),
            Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text('$done/$total $unit',
                      style: Theme.of(context).textTheme.labelMedium),
                  Text('Đang xem $position/$total',
                      style: Theme.of(context).textTheme.labelMedium),
                ]),
            const SizedBox(height: 8),
            LearningProgressBar(value: total > 0 ? done / total : null),
          ])));
}
