import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/learn_hub.dart';

/// Enum định nghĩa các chế độ luyện tập flashcard
enum FlashcardStudyMode {
  flipCard, // Lật thẻ (SRS)
  typing, // Gõ từ
  quiz, // Quiz trắc nghiệm
  listening, // Luyện nghe
  cloze, // Điền vào chỗ trống
  pronunciation, // Luyện phát âm AI
  mixed, // Tổng hợp (mỗi thẻ một chế độ ngẫu nhiên, trừ lật thẻ)
}

extension FlashcardStudyModeExt on FlashcardStudyMode {
  String get title {
    switch (this) {
      case FlashcardStudyMode.flipCard:
        return 'Lật thẻ';
      case FlashcardStudyMode.typing:
        return 'Gõ từ';
      case FlashcardStudyMode.quiz:
        return 'Quiz trắc nghiệm';
      case FlashcardStudyMode.listening:
        return 'Luyện nghe';
      case FlashcardStudyMode.cloze:
        return 'Điền vào chỗ trống';
      case FlashcardStudyMode.pronunciation:
        return 'Luyện phát âm AI';
      case FlashcardStudyMode.mixed:
        return 'Tổng hợp';
    }
  }

  String get subtitle {
    switch (this) {
      case FlashcardStudyMode.flipCard:
        return 'Tự nhớ nghĩa, lật thẻ chấm điểm';
      case FlashcardStudyMode.typing:
        return 'Đọc tiếng Việt, gõ lại tiếng Anh';
      case FlashcardStudyMode.quiz:
        return 'Phản xạ nhanh 4 đáp án';
      case FlashcardStudyMode.listening:
        return 'Nghe audio và gõ chính tả';
      case FlashcardStudyMode.cloze:
        return 'Hoàn thành câu theo ngữ cảnh';
      case FlashcardStudyMode.pronunciation:
        return 'Chấm điểm IPA real-time';
      case FlashcardStudyMode.mixed:
        return 'Xoay tua ngẫu nhiên các chế độ';
    }
  }

  /// CEFR presentation copy only; the shared enum and legacy titles stay put.
  String get cefrTitle => switch (this) {
        FlashcardStudyMode.flipCard => 'Thẻ ghi nhớ',
        FlashcardStudyMode.typing => 'Gõ từ',
        FlashcardStudyMode.quiz => 'Luyện từ',
        FlashcardStudyMode.listening => 'Luyện nghe',
        FlashcardStudyMode.cloze => 'Điền từ',
        FlashcardStudyMode.pronunciation => 'Phát âm',
        FlashcardStudyMode.mixed => 'Tổng hợp',
      };

  String cefrDescription({required bool web}) => switch (this) {
        FlashcardStudyMode.flipCard => 'Lật thẻ, tự nhớ nghĩa',
        FlashcardStudyMode.typing => 'Gõ từ tiếng Anh',
        FlashcardStudyMode.quiz => 'Quiz · Chọn nghĩa',
        FlashcardStudyMode.listening => 'Nghe và gõ từ',
        FlashcardStudyMode.cloze => 'Hoàn thành câu',
        FlashcardStudyMode.pronunciation => web
            ? 'Thu âm, nghe lại'
            : 'Chỉ hiện điểm khi chấm được',
        FlashcardStudyMode.mixed => 'Nhiều dạng luyện tập',
      };

  String get shortLabel {
    switch (this) {
      case FlashcardStudyMode.flipCard:
        return 'Lật thẻ (SRS)';
      case FlashcardStudyMode.typing:
        return 'Gõ từ tiếng Anh';
      case FlashcardStudyMode.quiz:
        return 'Quiz 4 đáp án';
      case FlashcardStudyMode.listening:
        return 'Luyện nghe';
      case FlashcardStudyMode.cloze:
        return 'Điền từ';
      case FlashcardStudyMode.pronunciation:
        return 'Phát âm AI';
      case FlashcardStudyMode.mixed:
        return 'Tổng hợp';
    }
  }

  IconData get icon {
    switch (this) {
      case FlashcardStudyMode.flipCard:
        return Icons.layers_rounded;
      case FlashcardStudyMode.typing:
        return Icons.keyboard_rounded;
      case FlashcardStudyMode.quiz:
        return Icons.help_outline_rounded;
      case FlashcardStudyMode.listening:
        return Icons.headphones_rounded;
      case FlashcardStudyMode.cloze:
        return Icons.edit_note_rounded;
      case FlashcardStudyMode.pronunciation:
        return Icons.mic_rounded;
      case FlashcardStudyMode.mixed:
        return Icons.category_rounded;
    }
  }

  Color get color {
    switch (this) {
      case FlashcardStudyMode.flipCard:
        return AppColors.primary; // Tím Indigo
      case FlashcardStudyMode.typing:
        return const Color(0xFF0D9488); // Teal
      case FlashcardStudyMode.quiz:
        return const Color(0xFFF59E0B); // Amber/Orange
      case FlashcardStudyMode.listening:
        return const Color(0xFF2563EB); // Blue
      case FlashcardStudyMode.cloze:
        return const Color(0xFF136276); // Teal
      case FlashcardStudyMode.pronunciation:
        return const Color(0xFFE11D48); // Rose/Red
      case FlashcardStudyMode.mixed:
        return const Color(0xFFD4549C); // Pink Category (theo ảnh)
    }
  }

  /// Stable on-fill ink for mode glyphs, independent of the active surface.
  Color get iconForeground => color.computeLuminance() > .24
      ? AppColors.ink : Colors.white;

  /// Keep the mode hue, but use a foreground suitable for the card's
  /// actual light/dark surface rather than the decorative icon fill.
  Color foregroundFor(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (this) {
      FlashcardStudyMode.flipCard => AppColors.of(context).onSurface,
      FlashcardStudyMode.typing =>
        dark ? const Color(0xff5EEAD4) : const Color(0xff0F766E),
      FlashcardStudyMode.quiz => LearningArea.grammar.foregroundFor(context),
      FlashcardStudyMode.listening => LearningArea.listening.foregroundFor(context),
      FlashcardStudyMode.cloze =>
        dark ? const Color(0xff67E8F9) : const Color(0xff136276),
      FlashcardStudyMode.pronunciation =>
        dark ? const Color(0xffFDA4AF) : const Color(0xff9F1239),
      FlashcardStudyMode.mixed => LearningArea.speaking.foregroundFor(context),
    };
  }

  String get badgeText {
    switch (this) {
      case FlashcardStudyMode.flipCard:
        return 'Đang học';
      case FlashcardStudyMode.typing:
      case FlashcardStudyMode.quiz:
      case FlashcardStudyMode.listening:
        return '10/10 lượt';
      case FlashcardStudyMode.cloze:
        return 'Miễn phí';
      case FlashcardStudyMode.pronunciation:
        return 'AI Pro';
      case FlashcardStudyMode.mixed:
        return 'Đa dạng';
    }
  }
}

/// Card cố định ở đáy màn hình hiển thị chế độ đang học + nút Đổi chế độ
/// Chuẩn theo ảnh thiết kế thực tế của người dùng
class FlashcardModeBottomBar extends StatelessWidget {
  final FlashcardStudyMode currentMode;
  final FlashcardStudyMode? currentSubMode;
  final bool cefrLayout;
  final VoidCallback onChangeMode;

  const FlashcardModeBottomBar({
    super.key,
    required this.currentMode,
    this.currentSubMode,
    this.cefrLayout = false,
    required this.onChangeMode,
  });

  String _getSubModeName(FlashcardStudyMode mode) {
    switch (mode) {
      case FlashcardStudyMode.flipCard:
        return 'Lật thẻ';
      case FlashcardStudyMode.typing:
        return 'Gõ từ';
      case FlashcardStudyMode.quiz:
        return 'Quiz';
      case FlashcardStudyMode.listening:
        return 'Luyện nghe';
      case FlashcardStudyMode.cloze:
        return 'Điền từ';
      case FlashcardStudyMode.pronunciation:
        return 'Phát âm AI';
      case FlashcardStudyMode.mixed:
        return 'Tổng hợp';
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveColor = currentMode.color;
    final modeInk = currentMode.foregroundFor(context);
    final iconInk = currentMode.iconForeground;
    final effectiveIcon = currentMode.icon;
    final labelText =
        (currentMode == FlashcardStudyMode.mixed && currentSubMode != null)
            ? 'Đang học: Tổng hợp • ${cefrLayout ? currentSubMode!.cefrTitle : _getSubModeName(currentSubMode!)}'
            : 'Đang học: ${cefrLayout ? currentMode.cefrTitle : currentMode.shortLabel}';

    final modeIcon = Container(
      key: const ValueKey('flashcard-mode-icon'),
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: effectiveColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm), // 8px
      ),
      child: Icon(
        effectiveIcon,
        color: iconInk,
        size: AppDimensions.iconMedium,
      ),
    );
    final modeInfo = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Chế độ luyện tập',
          style: Theme.of(context).textTheme.titleSmall!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
        const SizedBox(height: 2),
        Text(
          labelText,
          style: Theme.of(context).textTheme.labelMedium!.copyWith(
                fontWeight: FontWeight.w600,
                color: modeInk,
              ),
        ),
      ],
    );
    final changeMode = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: cefrLayout
          ? LearnHub.surface(context,
              color: Colors.white, radius: AppRadius.button, depth: 2)
          : BoxDecoration(
              color: AppColors.backgroundOf(context),
              borderRadius:
                  BorderRadius.circular(AppRadius.button),
              border: Border.all(
                  color: AppColors.of(context).outline, width: 1.5),
            ),
      child: Wrap(
        runSpacing: AppSpace.s8,
        children: [
          Text(
            'Đổi chế độ',
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  fontWeight: FontWeight.w600,
                  color: cefrLayout
                      ? LearnHub.ink
                      : AppColors.of(context).onSurface,
                ),
          ),
          const SizedBox(width: AppSpace.s4),
          Icon(
            Icons.keyboard_arrow_up_rounded,
            size: AppDimensions.iconExtraSmall,
            color: cefrLayout
                ? LearnHub.ink
                : AppColors.of(context).onSurfaceVariant,
          ),
        ],
      ),
    );

    Widget modeSummary() => Row(
          children: [
            modeIcon,
            const SizedBox(width: AppSpace.s12),
            Expanded(child: modeInfo),
          ],
        );

    return InkWell(
      onTap: onChangeMode,
      borderRadius: BorderRadius.circular(AppRadius.card), // 12px
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 68),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.of(context).surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: effectiveColor.withValues(alpha: 0.25),
            width: 1.2,
          ),
        ),
        child: LayoutBuilder(builder: (context, constraints) {
          // At narrow widths or enlarged text, let the labels use the
          // available width instead of squeezing them into a tall column
          // next to the action button and starving the study card.
          final scaledLabelSize = MediaQuery.textScalerOf(context).scale(14);
          final inlineWidth =
              310 * (scaledLabelSize > 14 ? scaledLabelSize / 14 : 1);
          if (constraints.maxWidth < inlineWidth) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                modeSummary(),
                const SizedBox(height: AppSpace.s8),
                Align(alignment: Alignment.centerRight, child: changeMode),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: modeSummary()),
              const SizedBox(width: AppSpace.s8),
              changeMode,
            ],
          );
        }),
      ),
    );
  }
}
