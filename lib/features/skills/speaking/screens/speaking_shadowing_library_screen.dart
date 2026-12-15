import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../data/speaking_shadowing_data.dart';
import '../models/speaking_shadowing_model.dart';
import 'speaking_shadowing_screen.dart';

class SpeakingShadowingLibraryScreen extends StatefulWidget {
  const SpeakingShadowingLibraryScreen({super.key});

  @override
  State<SpeakingShadowingLibraryScreen> createState() =>
      _SpeakingShadowingLibraryScreenState();
}

class _SpeakingShadowingLibraryScreenState
    extends State<SpeakingShadowingLibraryScreen> {
  int _selectedFilterIndex = 0;

  final List<Map<String, String>> _filters = [
    {'key': 'all', 'label': 'Tất cả chủ đề'},
    {'key': 'ielts_speaking', 'label': 'IELTS Band 8.0'},
    {'key': 'conversation', 'label': 'Hội thoại đời sống'},
  ];

  @override
  Widget build(BuildContext context) {
    const allExercises = SpeakingShadowingData.allExercises;
    List<ShadowingExercise> displayed = allExercises;

    final filterKey = _filters[_selectedFilterIndex]['key']!;
    if (filterKey != 'all') {
      displayed = allExercises.where((e) => e.category == filterKey).toList();
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Text(
          'Luyện Ngữ Điệu Shadowing',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppTheme.tintIndigoBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                  color: AppColors.of(context).primary.withValues(alpha: 0.2)),
            ),
            child: Wrap(
              runSpacing: AppSpace.s8,
              children: [
                Icon(Icons.record_voice_over_rounded,
                    size: AppDimensions.iconExtraSmall,
                    color: AppColors.of(context).primary),
                const SizedBox(width: 5),
                Text(
                  '${allExercises.length} Chủ đề',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: ResponsiveContent(
          child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Filter Chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Wrap(
                runSpacing: AppSpace.s8,
                children: List.generate(_filters.length, (idx) {
                  final isSelected = _selectedFilterIndex == idx;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(_filters[idx]['label']!),
                      selected: isSelected,
                      onSelected: (_) =>
                          setState(() => _selectedFilterIndex = idx),
                      selectedColor: AppColors.of(context).primary,
                      backgroundColor: Colors.white,
                      labelStyle:
                          Theme.of(context).textTheme.bodySmall!.copyWith(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isSelected
                                    ? Colors.white
                                    : const Color(0xFF475569),
                              ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                          color: isSelected
                              ? AppColors.of(context).primary
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      showCheckmark: false,
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: AppSpace.s16),

            // Section Title
            Wrap(
              runSpacing: AppSpace.s8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Wrap(
                  runSpacing: AppSpace.s8,
                  children: [
                    Text('🎙️', style: Theme.of(context).textTheme.bodyLarge!),
                    const SizedBox(width: 6),
                    Text(
                      'BÀI TẬP SHADOWING',
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF475569),
                            letterSpacing: 0.6,
                          ),
                    ),
                  ],
                ),
                Text(
                  '${displayed.length} bài tập',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall!
                      .copyWith(color: const Color(0xFF64748B)),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Exercises List
            ...displayed.map((exercise) => _buildExerciseCard(exercise)),
            const SizedBox(height: 28),
          ],
        ),
      )),
    );
  }

  Widget _buildExerciseCard(ShadowingExercise exercise) {
    final bool isIelts = exercise.category == 'ielts_speaking';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Tags
          Wrap(
            runSpacing: AppSpace.s8,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: isIelts
                      ? const Color(0xFFEEF2FF)
                      : const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  isIelts ? 'IELTS SPEAKING' : 'HỘI THOẠI',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isIelts
                            ? AppColors.of(context).primary
                            : const Color(0xFF16A34A),
                      ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  exercise.bandTarget,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF475569),
                      ),
                ),
              ),
              Text(
                '${exercise.sentences.length} câu luyện',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall!
                    .copyWith(color: const Color(0xFF64748B)),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Title
          Text(
            exercise.title,
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface,
                ),
          ),
          const SizedBox(height: AppSpace.s4),

          // Description
          Text(
            exercise.description,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
                  color: const Color(0xFF64748B),
                  height: 1.35,
                ),
          ),
          const SizedBox(height: AppSpace.s12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: AppSpace.s12),

          // Bottom Action
          Wrap(
            runSpacing: AppSpace.s8,
            children: [
              const Icon(Icons.mic_none_rounded,
                  size: AppDimensions.iconExtraSmall, color: Color(0xFF94A3B8)),
              const SizedBox(width: AppSpace.s4),
              Text(
                'Ghi âm giọng nói thực tế',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall!
                    .copyWith(color: const Color(0xFF64748B)),
              ),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          SpeakingShadowingScreen(exercise: exercise),
                    ),
                  );
                },
                icon: const Icon(Icons.play_arrow_rounded,
                    size: AppDimensions.iconExtraSmall),
                label: const Text('Bắt đầu'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.of(context).primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
