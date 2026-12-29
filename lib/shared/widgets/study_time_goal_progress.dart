import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../services/study_time_service.dart';

/// The same measured daily time and progress bar on Home and Profile.
class StudyTimeGoalProgress extends StatelessWidget {
  const StudyTimeGoalProgress({super.key, required this.time, this.compact = false});
  final DailyStudyTime time;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final reached = compact && time.goalMinutes != null && time.fraction >= 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (compact)
        Semantics(
          label: 'Thời gian học hôm nay trên thiết bị này',
          excludeSemantics: true,
          child: Text('Thời gian học hôm nay', style: type.labelLarge),
        )
      else
        Text('Thời gian học hôm nay', style: type.labelLarge),
      const SizedBox(height: AppSpace.s4),
      Text(reached ? '${time.wholeMinutes} phút' : time.label,
          style: type.titleMedium),
      if (time.goalMinutes != null) ...[
        const SizedBox(height: AppSpace.s8),
        Semantics(
          label: 'Tiến độ mục tiêu thời gian học hôm nay',
          value: reached
              ? '${time.wholeMinutes} phút đã học, đạt mục tiêu ${time.goalMinutes} phút'
              : '${time.wholeMinutes} trên ${time.goalMinutes} phút',
          child: LinearProgressIndicator(
            value: time.fraction,
            minHeight: 6,
            borderRadius: BorderRadius.circular(AppRadius.small),
            backgroundColor: colors.surfaceContainerHighest,
          ),
        ),
      ],
      if (reached || time.goalMinutes == null || !compact) ...[
        const SizedBox(height: AppSpace.s4),
        Text(
          reached
              ? 'Đã đạt mục tiêu ${time.goalMinutes} phút'
              : time.goalMinutes == null
                  ? 'Chưa đặt mục tiêu phút học.'
                  : 'Cộng dồn thời gian học trên thiết bị này.',
          style: type.bodySmall,
        ),
      ],
    ]);
  }
}
