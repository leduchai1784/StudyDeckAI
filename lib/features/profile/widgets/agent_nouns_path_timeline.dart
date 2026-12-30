import 'package:flutter/material.dart';

import '../../../services/grammar_nouns_path_service.dart';
import '../../../services/study_time_service.dart';
import '../../../shared/widgets/learn_hub.dart';

/// Approved vertical six-section path. The locks apply only to this Agent
/// presentation; no Learning catalog route, assessment or entitlement changes.
class AgentNounsPathTimeline extends StatelessWidget {
  const AgentNounsPathTimeline({
    super.key, required this.path, required this.time,
    required this.onEdit, required this.onStart,
    required this.onNext, required this.onRetryTime,
  });

  final GrammarNounsPath path;
  final DailyStudyTime? time;
  final VoidCallback? onEdit, onStart, onNext, onRetryTime;

  static const _localized = {
    'grm-nouns_sub_1': 'Danh từ đếm được & không đếm được',
    'grm-nouns_sub_2': 'Số ít & số nhiều',
    'grm-nouns_sub_3': 'Danh từ tập hợp',
    'grm-nouns_sub_4': 'Sở hữu cách',
    'grm-nouns_sub_5': 'Mạo từ với danh từ',
    'grm-nouns_sub_6': 'Bài tập tổng hợp Danh từ',
  };

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AgentRoadmapHeader(time: time, onEdit: onEdit, onRetry: onRetryTime),
      const SizedBox(height: 20),
      Row(children: [
        Expanded(child: Text('Danh từ', style: type.titleLarge)),
        Text('${path.sections.length} mục', style: type.bodySmall),
      ]),
      const SizedBox(height: 10),
      for (var i = 0; i < path.sections.length; i++) _step(context, i),
      if (path.finished) ...[
        const SizedBox(height: 12),
        Text('Đã đến cuối lộ trình', style: type.titleMedium),
        FilledButton(onPressed: onNext, child: const Text('Xem gợi ý tiếp theo')),
      ],
    ]);
  }

  Widget _step(BuildContext context, int index) {
    final section = path.sections[index];
    final active = path.currentIndex == index;
    final future = path.upcoming(index);
    final completed = path.completed(index);
    final last = index == path.sections.length - 1;
    final colors = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final title = _localized[section.id] ?? section.title;
    final ink = colors.onSurface;
    final muted = colors.onSurfaceVariant;
    final line = colors.outlineVariant;
    final circle = Container(
      key: ValueKey('agent-nouns-node-$index'),
      width: 35, height: 35,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle,
        color: active ? LearnHub.sky : colors.surface,
        border: Border.all(color: future ? line : ink, width: active ? 2 : 1.3)),
      child: completed
          ? Icon(Icons.check, size: 19, color: colors.onSurface)
          : Text('${index + 1}', style: type.titleSmall?.copyWith(
              color: active ? LearnHub.ink : future ? muted : ink)),
    );
    final receipt = active ? path.latestReceipt : null;
    final labels = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (index == 0 || last)
        Text(index == 0 ? 'BẮT ĐẦU' : 'KẾT THÚC',
            style: type.labelSmall?.copyWith(color: muted)),
      Text(title, style: type.titleSmall?.copyWith(color: future ? muted : ink)),
    ]);
    Widget content;
    if (active) {
      content = DecoratedBox(decoration: LearnHub.surface(context),
        child: Padding(padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (index == 0 || last)
            Text(index == 0 ? 'BẮT ĐẦU' : 'KẾT THÚC',
                style: type.labelSmall?.copyWith(color: muted)),
          Text(path.needsReview ? 'HÔM NAY · ÔN TẬP' : 'HÔM NAY · ĐANG HỌC',
              style: type.labelSmall?.copyWith(color: muted)),
          const SizedBox(height: 4),
          Text(title, style: type.titleMedium),
          if (receipt != null) ...[
            const SizedBox(height: 4),
            Text('${receipt.correct}/${receipt.total} câu đúng'
                '${path.needsReview ? ' · ${receipt.total - receipt.correct} cần ôn' : ''}',
                style: type.bodySmall),
          ],
          const SizedBox(height: 10),
          AgentRoadmapStartButton(onPressed: onStart,
              key: const ValueKey('agent-held-nouns-start')),
        ])));
    } else if (future) {
      content = Semantics(label: 'Chưa đến lượt', child: Container(
        key: ValueKey('agent-nouns-locked-$index'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          border: Border.all(color: line),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          Expanded(child: labels),
          const SizedBox(width: 8),
          Icon(Icons.lock_outline, size: 19, color: muted),
        ])));
    } else {
      content = Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: labels);
    }
    return IntrinsicHeight(child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 40, child: CustomPaint(
          painter: _PathLinePainter(line, above:index > 0, below:!last),
          child: Center(child: circle),
        )),
        const SizedBox(width: 10),
        Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: content)),
      ],
    ));
  }
}

class _PathLinePainter extends CustomPainter {
  const _PathLinePainter(this.color, {required this.above, required this.below});
  final Color color;
  final bool above, below;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color..strokeWidth = 1.6;
    final x = size.width / 2;
    final mid = size.height / 2;
    if (above) canvas.drawLine(Offset(x, 0), Offset(x, mid), paint);
    if (below) canvas.drawLine(Offset(x, mid), Offset(x, size.height), paint);
  }
  @override
  bool shouldRepaint(_PathLinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.above != above ||
      oldDelegate.below != below;
}

/// Compact shared Agent header: measured time remains separate from the
/// suggested timebox, and the existing preference editor is the only action.
class AgentRoadmapHeader extends StatelessWidget {
  const AgentRoadmapHeader({super.key, required this.time,
    required this.onEdit, required this.onRetry});
  final DailyStudyTime? time;
  final VoidCallback? onEdit, onRetry;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final measured = time;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(child: Text('Thời gian hôm nay', style: type.titleSmall)),
        Flexible(child: Tooltip(message: 'Chỉnh kế hoạch',
          child: TextButton(onPressed: onEdit,
            child: const Text('Chỉnh kế hoạch', textAlign: TextAlign.end)))),
      ]),
      if (measured == null) ...[
        const Text('Chưa đọc được thời gian học hôm nay.'),
        TextButton(onPressed: onRetry, child: const Text('Thử lại thời gian học')),
      ] else ...[
        Text.rich(TextSpan(children: [
          TextSpan(text: '${measured.wholeMinutes}',
              style: type.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          TextSpan(text: measured.goalMinutes == null
              ? ' phút' : '/${measured.goalMinutes} phút',
              style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        ])),
        if (measured.goalMinutes != null) ...[
          const SizedBox(height: 12),
          Semantics(label: 'Tiến độ thời gian học hôm nay',
            value: measured.label, child: LinearProgressIndicator(
              value: measured.fraction, minHeight: 7,
              color: LearnHub.green, backgroundColor: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(9),
            )),
          if (measured.fraction >= 1)
            Text('Đã đạt mục tiêu ${measured.goalMinutes} phút', style: type.bodySmall),
        ],
      ],
    ]);
  }
}

/// Green, ink-outlined action as approved in the final straight timeline.
class AgentRoadmapStartButton extends StatelessWidget {
  const AgentRoadmapStartButton({super.key, required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      backgroundColor: LearnHub.green, foregroundColor: LearnHub.ink,
      side: const BorderSide(color: LearnHub.ink),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Flexible(child: Text('Học ngay', textAlign: TextAlign.center)),
      SizedBox(width: 8), Icon(Icons.arrow_forward, size: 18),
    ]),
  );
}

/// An independently eligible suggestion uses the same node/card style.
/// No future node or lock is invented when an ordered source path is absent.
class AgentRoadmapCurrentCard extends StatelessWidget {
  const AgentRoadmapCurrentCard({super.key, required this.index,
    required this.content, required this.onStart});
  final int index;
  final Widget content;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 40, child: Center(child: Container(
          width: 35, height: 35, alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle,
            color: LearnHub.sky, border: Border.all(color: LearnHub.ink, width: 1.6)),
          child: Text('$index', style: type.titleSmall?.copyWith(color: LearnHub.ink)),
        ))),
        const SizedBox(width: 10),
        Expanded(child: DecoratedBox(decoration: LearnHub.surface(context),
          child: Padding(padding: const EdgeInsets.all(12), child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(index == 1 ? 'HÔM NAY' : 'GỢI Ý',
                style: type.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
              Material(type: MaterialType.transparency, child: content),
              const SizedBox(height: 6),
              AgentRoadmapStartButton(onPressed: onStart),
            ],
          )),
        )),
      ],
    ));
  }
}
