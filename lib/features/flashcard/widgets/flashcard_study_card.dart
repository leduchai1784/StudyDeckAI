import 'dart:math';
import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../../../models/edu_word.dart';

/// Thẻ học Flashcard trung tâm với hiệu ứng lật 3D mượt mà
/// Chuẩn Mobile-First & THEME_STANDARDS.md (bo 12px, viền #E2E8F0)
/// Hỗ trợ tùy chỉnh: Mặt trước EN/VI, Bật/tắt IPA, Bật/tắt Ví dụ
/// Khắc phục triệt để lỗi tràn giao diện (RenderFlex overflow) bằng Scrollable Body
class FlashcardStudyCard extends StatelessWidget {
  final EduWord word;
  final bool isStarred;
  final bool useBookmarkIcon;
  final bool capitalizeBackMeaning;
  final bool isFlipped;
  final Animation<double> flipAnimation;
  final VoidCallback onFlip;
  final VoidCallback onSpeak;
  final VoidCallback onToggleStar;
  final String? levelBadgeText;
  final bool isFrontVietnamese;
  final bool showIpa;
  final bool showExample;

  const FlashcardStudyCard({
    super.key,
    required this.word,
    required this.isStarred,
    this.useBookmarkIcon = false,
    this.capitalizeBackMeaning = false,
    required this.isFlipped,
    required this.flipAnimation,
    required this.onFlip,
    required this.onSpeak,
    required this.onToggleStar,
    this.levelBadgeText,
    this.isFrontVietnamese = false,
    this.showIpa = true,
    this.showExample = true,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: flipAnimation,
      builder: (context, child) {
        final angle = flipAnimation.value * pi;
        final transform = Matrix4.identity()
          ..setEntry(3, 2, 0.001)
          ..rotateY(angle);

        return Transform(
          transform: transform,
          alignment: Alignment.center,
          child: angle >= (pi / 2)
              ? Transform(
                  transform: Matrix4.identity()..rotateY(pi),
                  alignment: Alignment.center,
                  child: _buildCardBack(context),
                )
              : _buildCardFront(context),
        );
      },
    );
  }

  Widget _buildBadge(
    BuildContext context, {
    required String label,
    required Color color,
    required Color background,
    required Widget leading,
    required double spacing,
    bool outlined = false,
  }) {
    return Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        foregroundDecoration: outlined
            ? BoxDecoration(
                border: Border.all(color: AppColors.ink, width: 1.5),
                borderRadius: BorderRadius.circular(AppTheme.radiusXs),
              )
            : null,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppTheme.radiusXs),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            SizedBox(width: spacing),
            Flexible(
              child: Tooltip(
                message: label,
                excludeFromSemantics: true,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- MẶT TRƯỚC (Front) ---
  Widget _buildCardFront(BuildContext context) {
    final badgeText = isFrontVietnamese
        ? (word.viword.isEmpty
            ? '• Giải nghĩa tiếng Anh'
            : '• Từ vựng (Tiếng Việt)')
        : (levelBadgeText ?? (word.level.isNotEmpty ? word.level : 'A1'));

    final mainTitle = isFrontVietnamese
        ? (word.viword.isNotEmpty ? word.viword : word.description)
        : word.title;

    final hintText = isFrontVietnamese
        ? 'Chạm thẻ để xem từ tiếng Anh'
        : 'Chạm thẻ để xem giải nghĩa';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd), // 12px
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Header Mặt Trước
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildBadge(
                context,
                label: badgeText,
                color: AppColors.of(context).primary,
                background: AppColors.of(context).primaryContainer,
                spacing: 6,
                leading: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: AppColors.of(context).primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(Icons.volume_up_rounded,
                        color: AppColors.of(context).primary,
                        size: AppDimensions.iconMedium),
                    onPressed: onSpeak,
                    tooltip: 'Phát âm',
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    icon: Icon(
                      useBookmarkIcon
                          ? (isStarred ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded)
                          : (isStarred ? Icons.star_rounded : Icons.star_outline_rounded),
                      color: isStarred
                          ? AppTheme.brandAccent
                          : AppColors.of(context).onSurfaceVariant,
                      size: AppDimensions.iconMedium,
                    ),
                    onPressed: onToggleStar,
                    tooltip: 'Yêu thích',
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ],
          ),

          // Vùng thân thẻ: Cuộn an toàn và tap để lật thẻ
          Expanded(
            child: GestureDetector(
              onTap: onFlip,
              behavior: HitTestBehavior.opaque,
              child: Center(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Từ vựng to, rõ nét
                      Text(
                        mainTitle,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              fontSize: isFrontVietnamese ? 28 : 34,
                              fontWeight: FontWeight.w800,
                              color: AppColors.of(context).onSurface,
                              letterSpacing: -0.5,
                            ),
                      ),

                      // Loại từ (chuẩn từ điển) & Phiên âm IPA
                      if ((!isFrontVietnamese &&
                              (word.formattedPartOfSpeech.isNotEmpty ||
                                  (showIpa &&
                                      word.formattedTranscription
                                          .isNotEmpty))) ||
                          (isFrontVietnamese &&
                              word.formattedPartOfSpeech.isNotEmpty)) ...[
                        const SizedBox(height: AppSpace.s8),
                        _buildPosAndIpaRow(
                          context,
                          includeIpa: !isFrontVietnamese && showIpa,
                          ipaFontSize: 18,
                          posFontSize: 13,
                        ),
                      ],
                      const SizedBox(height: AppSpace.s20),

                      // Nút chạm xem giải nghĩa
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.of(context).primaryContainer,
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusSm), // 8px
                        ),
                        child: Wrap(
                          runSpacing: AppSpace.s8,
                          children: [
                            Icon(Icons.touch_app_outlined,
                                size: AppDimensions.iconExtraSmall,
                                color: AppColors.of(context).primary),
                            const SizedBox(width: 6),
                            Text(
                              hintText,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall!
                                  .copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.of(context).primary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Dưới cùng: Chỉ dẫn lật thẻ
          GestureDetector(
            onTap: onFlip,
            child: Wrap(
              runSpacing: AppSpace.s8,
              alignment: WrapAlignment.center,
              children: [
                Icon(Icons.sync_alt_rounded,
                    size: AppDimensions.iconExtraSmall,
                    color: AppColors.of(context).onSurfaceVariant),
                const SizedBox(width: 6),
                Text(
                  'Chạm bất kỳ đâu trên thẻ để lật',
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- MẶT SAU (Back) ---
  Widget _buildCardBack(BuildContext context) {
    final backBadgeColor = isFrontVietnamese
        ? AppColors.of(context).primary
        : AppTheme.tintGreenText;
    final backBadgeText =
        isFrontVietnamese ? 'Từ vựng tiếng Anh' : 'Giải nghĩa chi tiết';

    final backMeaning = word.viword;
    final backMainTitle = isFrontVietnamese || backMeaning.isEmpty
        ? word.title
        : (capitalizeBackMeaning
            ? backMeaning.characters.first.toUpperCase() +
                backMeaning.characters.skip(1).toString()
            : backMeaning);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd), // 12px
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Header Mặt Sau
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildBadge(
                context,
                label: backBadgeText,
                outlined: !isFrontVietnamese,
                color: backBadgeColor,
                background: isFrontVietnamese
                    ? AppColors.of(context).primaryContainer
                    : Color.lerp(AppColors.surface, AppColors.mint, 0.45)!,
                spacing: AppSpace.s4,
                leading: Icon(
                  Icons.check_circle_outline_rounded,
                  size: AppDimensions.iconExtraSmall,
                  color: backBadgeColor,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(Icons.volume_up_rounded,
                        color: AppColors.of(context).primary,
                        size: AppDimensions.iconMedium),
                    onPressed: onSpeak,
                    tooltip: 'Phát âm',
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    icon: Icon(
                      useBookmarkIcon
                          ? (isStarred ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded)
                          : (isStarred ? Icons.star_rounded : Icons.star_outline_rounded),
                      color: isStarred
                          ? AppTheme.brandAccent
                          : AppColors.of(context).onSurfaceVariant,
                      size: AppDimensions.iconMedium,
                    ),
                    onPressed: onToggleStar,
                    tooltip: 'Yêu thích',
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),

          // Nội dung cuộn an toàn chống tràn layout
          Expanded(
            child: GestureDetector(
              onTap: onFlip,
              behavior: HitTestBehavior.opaque,
              child: Center(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Từ vựng mặt sau nổi bật
                      Text(
                        backMainTitle,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              fontSize: isFrontVietnamese ? 30 : 24,
                              fontWeight: FontWeight.bold,
                              color: AppColors.of(context).onSurface,
                            ),
                      ),

                      // Nếu mặt trước là Tiếng Việt, mặt sau hiện loại từ & IPA nếu showIpa; ngược lại hiện loại từ cạnh nghĩa
                      if (word.formattedPartOfSpeech.isNotEmpty ||
                          (isFrontVietnamese &&
                              showIpa &&
                              word.formattedTranscription.isNotEmpty)) ...[
                        const SizedBox(height: 6),
                        _buildPosAndIpaRow(
                          context,
                          includeIpa: isFrontVietnamese && showIpa,
                          ipaFontSize: 16,
                          posFontSize: 12.5,
                        ),
                      ],

                      if (word.description.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          word.description,
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium!
                              .copyWith(
                                fontStyle: FontStyle.italic,
                                color: AppColors.of(context).onSurfaceVariant,
                              ),
                        ),
                      ],

                      if (word.videscription.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.s4),
                        Text(word.videscription,
                            textAlign: TextAlign.center,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium!
                                .copyWith(
                                    color: AppColors.of(context)
                                        .onSurfaceVariant)),
                      ],

                      // Khung Ví dụ ngữ cảnh (chỉ hiện khi showExample = true)
                      if (showExample && word.example.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.backgroundOf(context),
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusSm), // 8px
                            border: Border.all(
                                color: AppColors.of(context).outlineVariant),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'VÍ DỤ:',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context)
                                          .onSurfaceVariant,
                                      letterSpacing: 0.5,
                                    ),
                              ),
                              const SizedBox(height: AppSpace.s4),
                              Text(
                                word.example,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall!
                                    .copyWith(
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.of(context).onSurface,
                                      height: 1.4,
                                    ),
                              ),
                              if (word.exampleVi.isNotEmpty) ...[
                                const SizedBox(height: AppSpace.s4),
                                Text(
                                  word.exampleVi,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall!
                                      .copyWith(
                                        color: AppColors.of(context)
                                            .onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Dưới cùng: Chỉ dẫn quay lại
          GestureDetector(
            onTap: onFlip,
            child: Wrap(
              runSpacing: AppSpace.s8,
              alignment: WrapAlignment.center,
              children: [
                Icon(Icons.sync_alt_rounded,
                    size: AppDimensions.iconExtraSmall,
                    color: AppColors.of(context).onSurfaceVariant),
                const SizedBox(width: 6),
                Text(
                  'Chạm để quay lại mặt trước',
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Hiển thị nhãn loại từ chuẩn từ điển (n., v., adj., adv.) và phiên âm IPA
  Widget _buildPosAndIpaRow(
    BuildContext context, {
    required bool includeIpa,
    required double ipaFontSize,
    required double posFontSize,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (word.formattedPartOfSpeech.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
            decoration: BoxDecoration(
              color: AppTheme.tintIndigoBg,
              borderRadius: BorderRadius.circular(AppTheme.radiusXs),
              border: Border.all(
                  color: AppColors.of(context).primary.withValues(alpha: 0.2)),
            ),
            child: Text(
              word.formattedPartOfSpeech,
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontSize: posFontSize,
                    fontWeight: FontWeight.w700,
                    fontStyle: FontStyle.italic,
                    color: AppColors.of(context).primary,
                  ),
            ),
          ),
        if (includeIpa && word.formattedTranscription.isNotEmpty)
          Text(
            word.formattedTranscription,
            textAlign: TextAlign.center,
            style: AppTheme.ipaStyle(
              context: context,
              fontSize: ipaFontSize,
              fontWeight: FontWeight.w500,
              color: AppColors.of(context).onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
