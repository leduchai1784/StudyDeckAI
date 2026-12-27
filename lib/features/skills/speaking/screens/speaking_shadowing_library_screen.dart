import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../../app/routes/study_time_tracking.dart';
import '../../../../app/theme.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../data/speaking_shadowing_data.dart';
import '../data/studydeck_shadowing_audio_data.dart';
import '../models/speaking_shadowing_model.dart';
import '../services/shadowing_completion_store.dart';
import '../services/speaking_mode_progress_controller.dart';
import '../widgets/speaking_mode_progress_bar.dart';
import 'speaking_shadowing_screen.dart';

class SpeakingShadowingLibraryScreen extends StatefulWidget {
  const SpeakingShadowingLibraryScreen({super.key});

  @override
  State<SpeakingShadowingLibraryScreen> createState() =>
      _SpeakingShadowingLibraryScreenState();
}

class _SpeakingShadowingLibraryScreenState
    extends State<SpeakingShadowingLibraryScreen> {
  static const _filters = [
    (key: 'all', label: 'Tất cả'),
    (key: 'studydeck', label: 'StudyDeck'),
    (key: 'ielts_speaking', label: 'IELTS Speaking'),
    (key: 'conversation', label: 'Hội thoại đời sống'),
  ];
  int _filter = 0;
  bool _launching = false;
  final _progress = SpeakingModeProgressController<Map<String, ShadowingCompletionCoverage>>(
      (lease) => ShadowingCompletionStore(expectedLease: lease)
          .readVerifiedExerciseCoverage());

  @override
  void initState() {
    super.initState();
    _progress.addListener(_progressChanged);
    unawaited(_progress.refresh());
  }

  void _progressChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  Future<void> _open(ShadowingExercise exercise) async {
    if (_launching || exercise.sentences.isEmpty) return;
    setState(() => _launching = true);
    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          settings: activeStudyRouteSettings,
          builder: (_) => SpeakingShadowingScreen(exercise: exercise),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _launching = false);
        await _progress.refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = [
      if (kIsWeb) ...StudyDeckShadowingAudioData.exercises,
      ...SpeakingShadowingData.allExercises,
      if (!kIsWeb) ...StudyDeckShadowingAudioData.exercises,
    ];
    final selectedKey = _filters[_filter].key;
    final displayed = selectedKey == 'all'
        ? all
        : all.where((item) => item.category == selectedKey).toList();
    final sentenceCount =
        displayed.fold<int>(0, (sum, item) => sum + item.sentences.length);
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Luyện Shadowing'),
      ),
      body: ResponsiveContent(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (var i = 0; i < _filters.length; i++)
                  ChoiceChip(
                    label: Text(_filters[i].label),
                    selected: _filter == i,
                    selectedColor: colors.primary,
                    backgroundColor: colors.surface,
                    labelStyle: type.bodySmall?.copyWith(
                      color: _filter == i ? colors.onPrimary : colors.onSurface,
                      fontWeight:
                          _filter == i ? FontWeight.bold : FontWeight.normal,
                    ),
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _filter = i),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text('${displayed.length} bài tập · $sentenceCount câu',
                style: type.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            const SizedBox(height: 8),
            if (_progress.error)
              TextButton(
                onPressed: _progress.refresh,
                child: const Text('Thử lại tiến độ'),
              ),
            if (displayed.isEmpty) const Text('Chưa có bài trong mục này.'),
            for (final exercise in displayed)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _card(exercise),
              ),
          ],
        ),
      ),
    );
  }

  Widget _card(ShadowingExercise exercise) {
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final ielts = exercise.category == 'ielts_speaking';
    final studyDeck = exercise.category == 'studydeck';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: LearnHub.surface(context, radius: AppRadius.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                    color: ielts ? LearnHub.sky : LearnHub.mint,
                    borderRadius: BorderRadius.circular(6)),
                child: Text(studyDeck ? 'STUDYDECK · US' :
                    (ielts ? 'IELTS SPEAKING' : 'HỘI THOẠI'),
                    style: type.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold, color: LearnHub.ink)),
              ),
              Text('${exercise.sentences.length} câu luyện',
                  style: type.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 9),
          Text(exercise.title, style: type.titleMedium?.copyWith(
              fontWeight: FontWeight.bold, color: colors.onSurface)),
          if (exercise.sentences.isNotEmpty) ...[
            const SizedBox(height: 8),
            SpeakingModeProgressBar(
              key: ValueKey('shadowing-exercise-progress-${exercise.id}'),
              label: 'Câu đã xác nhận',
              completed: _progress.value?[exercise.id]?.completed,
              total: exercise.sentences.length,
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _launching || exercise.sentences.isEmpty
                  ? null
                  : () => _open(exercise),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('Bắt đầu',
                  style: type.labelLarge?.copyWith(color: colors.onPrimary)),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                minimumSize: const Size(0, 44),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
