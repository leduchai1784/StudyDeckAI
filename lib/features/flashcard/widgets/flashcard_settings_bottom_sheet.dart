import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../../../services/tts_service.dart';

/// Modal BottomSheet Cài đặt học tập Flashcard toàn diện
/// Tùy biến: Trộn thẻ (Shuffle), Mặt trước EN/VI, Bật/tắt IPA, Bật/tắt Ví dụ, Giọng đọc, Tốc độ
/// Chuẩn Mobile-First & THEME_STANDARDS.md (bo đỉnh 16px, thẻ bo 8-12px)
class FlashcardSettingsBottomSheet extends StatelessWidget {
  final VoidCallback onShuffle;
  final bool isFrontVietnamese;
  final ValueChanged<bool> onChangeFrontLanguage;
  final bool showIpa;
  final ValueChanged<bool> onToggleShowIpa;
  final bool showExample;
  final ValueChanged<bool> onToggleShowExample;
  final TtsService? ttsService;
  final VoidCallback? onSampleSpeak;

  const FlashcardSettingsBottomSheet({
    super.key,
    required this.onShuffle,
    required this.isFrontVietnamese,
    required this.onChangeFrontLanguage,
    required this.showIpa,
    required this.onToggleShowIpa,
    required this.showExample,
    required this.onToggleShowExample,
    this.ttsService,
    this.onSampleSpeak,
  });

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onShuffle,
    required bool isFrontVietnamese,
    required ValueChanged<bool> onChangeFrontLanguage,
    required bool showIpa,
    required ValueChanged<bool> onToggleShowIpa,
    required bool showExample,
    required ValueChanged<bool> onToggleShowExample,
    TtsService? ttsService,
    VoidCallback? onSampleSpeak,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.hero)),
      ),
      builder: (ctx) {
        bool currentFrontVietnamese = isFrontVietnamese;
        bool currentShowIpa = showIpa;
        bool currentShowExample = showExample;

        return StatefulBuilder(
          builder: (context, setModalState) {
            return FlashcardSettingsBottomSheet(
              onShuffle: onShuffle,
              isFrontVietnamese: currentFrontVietnamese,
              onChangeFrontLanguage: (val) {
                setModalState(() {
                  currentFrontVietnamese = val;
                });
                onChangeFrontLanguage(val);
              },
              showIpa: currentShowIpa,
              onToggleShowIpa: (val) {
                setModalState(() {
                  currentShowIpa = val;
                });
                onToggleShowIpa(val);
              },
              showExample: currentShowExample,
              onToggleShowExample: (val) {
                setModalState(() {
                  currentShowExample = val;
                });
                onToggleShowExample(val);
              },
              ttsService: ttsService,
              onSampleSpeak: onSampleSpeak,
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.of(context).outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                    child: Row(
                  children: [
                    Icon(Icons.tune_rounded,
                        color: AppColors.of(context).primary,
                        size: AppDimensions.iconMedium),
                    const SizedBox(width: AppSpace.s8),
                    Expanded(
                        child: Text(
                      'Cài đặt học tập Flashcard',
                      style: Theme.of(context).textTheme.titleLarge!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).onSurface,
                          ),
                    )),
                  ],
                )),
                IconButton(
                  icon: Icon(Icons.close_rounded,
                      size: AppDimensions.iconMedium,
                      color: AppColors.of(context).onSurfaceVariant),
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'Đóng',
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s16),

            // ==================== NHÓM 1: BỘ THẺ & HIỂN THỊ ====================
            _buildSectionTitle(context, 'TÙY CHỈNH BỘ THẺ & HIỂN THỊ'),
            const SizedBox(height: AppSpace.s8),

            Container(
              decoration: BoxDecoration(
                color: AppColors.backgroundOf(context),
                borderRadius: BorderRadius.circular(AppTheme.radiusMd), // 12px
                border: Border.all(
                    color: AppColors.of(context).outline, width: 1.5),
              ),
              child: Column(
                children: [
                  // 1.1 TRỘN THẺ (SHUFFLE)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.of(context).primaryContainer,
                            borderRadius:
                                BorderRadius.circular(AppRadius.small),
                            border: Border.all(
                              color: AppColors.of(context)
                                  .primary
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          child: Icon(
                            Icons.shuffle_rounded,
                            size: AppDimensions.iconSmall,
                            color: AppColors.of(context).primary,
                          ),
                        ),
                        const SizedBox(width: AppSpace.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Trộn ngẫu nhiên thẻ',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context).onSurface,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Xáo trộn ngẫu nhiên thứ tự các thẻ học',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall!
                                    .copyWith(
                                      color: AppColors.of(context)
                                          .onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: onShuffle,
                          icon: const Icon(Icons.shuffle_rounded,
                              size: AppDimensions.iconExtraSmall),
                          label: const Text('Trộn ngay'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.of(context).primary,
                            side: BorderSide(
                                color: AppColors.of(context).primary),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button),
                            ),
                            textStyle: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, indent: 14, endIndent: 14),

                  // 1.2 MẶT TRƯỚC THẺ (EN / VI)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          runSpacing: AppSpace.s8,
                          children: [
                            Icon(Icons.flip_to_front_rounded,
                                size: AppDimensions.iconSmall,
                                color: AppColors.of(context).primary),
                            const SizedBox(width: AppSpace.s8),
                            Text(
                              'Mặt trước của thẻ',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.of(context).onSurface,
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpace.s4),
                        Text(
                          'Chọn ngôn ngữ ưu tiên hiển thị ở mặt trước',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall!
                              .copyWith(
                                  color:
                                      AppColors.of(context).onSurfaceVariant),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _buildChoiceChip(
                                context,
                                title: 'Tiếng Anh (Mặc định)',
                                isSelected: !isFrontVietnamese,
                                onTap: () => onChangeFrontLanguage(false),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _buildChoiceChip(
                                context,
                                title: 'Tiếng Việt',
                                isSelected: isFrontVietnamese,
                                onTap: () => onChangeFrontLanguage(true),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, indent: 14, endIndent: 14),

                  // 1.3 PHIÊN ÂM IPA
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: Row(
                      children: [
                        Icon(Icons.record_voice_over_outlined,
                            size: AppDimensions.iconSmall,
                            color: AppColors.of(context).primary),
                        const SizedBox(width: AppSpace.s12),
                        Expanded(
                          child: Text(
                            'Hiển thị phiên âm IPA',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.of(context).onSurface,
                                ),
                          ),
                        ),
                        Switch.adaptive(
                          value: showIpa,
                          activeTrackColor: AppColors.of(context).primary,
                          onChanged: onToggleShowIpa,
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, indent: 14, endIndent: 14),

                  // 1.4 CÂU VÍ DỤ
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: Row(
                      children: [
                        Icon(Icons.menu_book_outlined,
                            size: AppDimensions.iconSmall,
                            color: AppColors.of(context).primary),
                        const SizedBox(width: AppSpace.s12),
                        Expanded(
                          child: Text(
                            'Hiển thị câu ví dụ ngữ cảnh',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.of(context).onSurface,
                                ),
                          ),
                        ),
                        Switch.adaptive(
                          value: showExample,
                          activeTrackColor: AppColors.of(context).primary,
                          onChanged: onToggleShowExample,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            if (ttsService != null) ...[
              const SizedBox(height: AppSpace.s20),
              _buildTtsSection(context),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTtsSection(BuildContext context) {
    final tts = ttsService!;
    return ValueListenableBuilder<int>(
      valueListenable: tts.settingsVersionNotifier,
      builder: (context, _, child) {
        final currentVoice = tts.voice;
        final currentSource = tts.wordSource;
        final isAutoPlay = tts.autoPlay;
        final currentRate = tts.speechRate;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(context, 'CÀI ĐẶT PHÁT ÂM & GIỌNG ĐỌC'),
            const SizedBox(height: AppSpace.s8),
            Container(
              decoration: BoxDecoration(
                color: AppColors.backgroundOf(context),
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                border: Border.all(
                    color: AppColors.of(context).outline, width: 1.5),
              ),
              child: Column(
                children: [
                  // Nguồn phát âm và giọng thiết bị là hai lựa chọn riêng.
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Giọng đọc trên thiết bị',
                          style:
                              Theme.of(context).textTheme.titleSmall!.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.of(context).onSurface,
                                  ),
                        ),
                        const SizedBox(height: AppSpace.s8),
                        Row(
                          children: [
                            Expanded(
                              child: _buildChoiceChip(
                                context,
                                title: '🇬🇧 Giọng Anh (UK)',
                                isSelected: currentVoice == TtsVoice.uk,
                                onTap: () async {
                                  final saved = await tts.trySetVoice(TtsVoice.uk);
                                  if (saved && tts.wordSource == VocabularyWordSource.device) {
                                    onSampleSpeak?.call();
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _buildChoiceChip(
                                context,
                                title: '🇺🇸 Giọng Mỹ (US)',
                                isSelected: currentVoice == TtsVoice.us,
                                onTap: () async {
                                  final saved = await tts.trySetVoice(TtsVoice.us);
                                  if (saved && tts.wordSource == VocabularyWordSource.device) {
                                    onSampleSpeak?.call();
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, indent: 14, endIndent: 14),

                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Nguồn phát âm từ vựng',
                            style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: AppSpace.s8),
                        for (final source in VocabularyWordSource.values) ...[
                          _buildChoiceChip(context,
                            title: source.label,
                            isSelected: currentSource == source,
                            onTap: () async {
                              final saved = await tts.trySetWordSource(source);
                              if (saved) {
                                onSampleSpeak?.call();
                              } else if (context.mounted) {
                                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                  const SnackBar(content: Text('Chưa lưu được nguồn phát âm.')),
                                );
                              }
                            }),
                          const SizedBox(height: AppSpace.s8),
                        ],
                        const Text('Bản có sẵn: giọng tổng hợp Mỹ. UK/US chỉ đổi giọng thiết bị.'),
                      ],
                    ),
                  ),
                  const Divider(height: 1, indent: 14, endIndent: 14),

                  // 2.2 TỰ ĐỘNG ĐỌC
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(
                      children: [
                        Icon(Icons.play_circle_outline_rounded,
                            size: AppDimensions.iconMedium,
                            color: AppColors.of(context).primary),
                        const SizedBox(width: AppSpace.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tự động đọc khi chuyển thẻ',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context).onSurface,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Phát âm từ vựng ngay khi xuất hiện',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall!
                                    .copyWith(
                                      color: AppColors.of(context)
                                          .onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: isAutoPlay,
                          activeTrackColor: AppColors.of(context).primary,
                          onChanged: (val) => tts.setAutoPlay(val),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, indent: 14, endIndent: 14),

                  // 2.3 TỐC ĐỘ ĐỌC (SLIDER)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          runSpacing: AppSpace.s8,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Text(
                              'Tốc độ đọc phát âm',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.of(context).onSurface,
                                  ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.of(context).primaryContainer,
                                borderRadius:
                                    BorderRadius.circular(AppTheme.radiusXs),
                              ),
                              child: Text(
                                '${(currentRate * 2).toStringAsFixed(1)}x',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context).primary,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: AppColors.of(context).primary,
                            inactiveTrackColor:
                                AppColors.of(context).outlineVariant,
                            thumbColor: AppColors.of(context).primary,
                            overlayColor: AppColors.of(context)
                                .primary
                                .withValues(alpha: 0.15),
                            trackHeight: 4,
                            thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 8),
                          ),
                          child: Slider(
                            value: currentRate.clamp(0.25, 0.8),
                            min: 0.25,
                            max: 0.8,
                            divisions: 11,
                            onChanged: (val) => tts.setSpeechRate(val),
                            onChangeEnd: (val) => onSampleSpeak?.call(),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Wrap(
                            runSpacing: AppSpace.s8,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Text('Chậm (0.5x)',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall!
                                      .copyWith(
                                          color: AppColors.of(context)
                                              .onSurfaceVariant)),
                              Text('Chuẩn (1.0x)',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium!
                                      .copyWith(
                                          fontWeight: FontWeight.bold,
                                          color:
                                              AppColors.of(context).primary)),
                              Text('Nhanh (1.6x)',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall!
                                      .copyWith(
                                          color: AppColors.of(context)
                                              .onSurfaceVariant)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSectionTitle(BuildContext context, String title) {
    return Text(
      title,
      style: Theme.of(context).textTheme.labelMedium!.copyWith(
            fontWeight: FontWeight.bold,
            color: AppColors.of(context).onSurfaceVariant,
            letterSpacing: 0.5,
          ),
    );
  }

  Widget _buildChoiceChip(
    BuildContext context, {
    required String title,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm), // 8px
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.of(context).primaryContainer
              : AppColors.of(context).surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(
            color: isSelected
                ? AppColors.of(context).primary
                : AppColors.of(context).outlineVariant,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? AppColors.of(context).primary
                    : AppColors.of(context).onSurface,
              ),
        ),
      ),
    );
  }
}
