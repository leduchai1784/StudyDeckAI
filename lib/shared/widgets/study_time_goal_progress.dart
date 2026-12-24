import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../services/study_time_service.dart';

/// The same measured daily time and progress bar on Home and Profile.
class StudyTimeGoalProgress extends StatelessWidget {
  const StudyTimeGoalProgress({super.key, required this.time});
  final DailyStudyTime time;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Thời gian học hôm nay', style: type.labelLarge),
      const SizedBox(height: AppSpace.s4),
      Text(time.label, style: type.titleMedium),
      if (time.goalMinutes != null) ...[
        const SizedBox(height: AppSpace.s8),
        Semantics(
          label: 'Tiến độ mục tiêu thời gian học hôm nay',
          value: '${time.wholeMinutes} trên ${time.goalMinutes} phút',
          child: LinearProgressIndicator(
            value: time.fraction,
            minHeight: 6,
            borderRadius: BorderRadius.circular(AppRadius.small),
            backgroundColor: colors.surfaceContainerHighest,
          ),
        ),
      ],
      const SizedBox(height: AppSpace.s4),
      Text(
        time.goalMinutes == null
            ? 'Chưa đặt mục tiêu phút học.'
            : 'Cộng dồn thời gian học trên thiết bị này.',
        style: type.bodySmall,
      ),
    ]);
  }
}
