import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/learn_hub.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../../app/theme.dart';
import 'flashcard_mode_bottom_bar.dart';

/// Modal BottomSheet "Chế độ luyện tập" chuẩn ảnh tham khảo thực tế của người dùng
/// Mở từ đáy lên, bo góc đỉnh 16px, chứa lưới 7 chế độ luyện tập, gồm cả Tổng hợp
class FlashcardStudyModesModal extends StatefulWidget {
  final FlashcardStudyMode currentMode;
  final ValueChanged<FlashcardStudyMode> onSelectMode;
  final bool cefrPractice;
  final bool ieltsPractice;

  const FlashcardStudyModesModal({
    super.key,
    required this.currentMode,
    required this.onSelectMode,
    this.cefrPractice = false,
    this.ieltsPractice = false,
  });

  /// Hàm tiện ích mở modal nhanh từ bất kỳ đâu
  static Future<FlashcardStudyMode?> show({
    required BuildContext context,
    required FlashcardStudyMode currentMode,
    required ValueChanged<FlashcardStudyMode> onSelectMode,
    bool cefrPractice = false,
    bool ieltsPractice = false,
  }) {
    return showModalBottomSheet<FlashcardStudyMode>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FlashcardStudyModesModal(
        currentMode: currentMode,
        onSelectMode: onSelectMode,
        cefrPractice: cefrPractice,
        ieltsPractice: ieltsPractice,
      ),
    );
  }

  @override
  State<FlashcardStudyModesModal> createState() =>
      _FlashcardStudyModesModalState();
}

class _FlashcardStudyModesModalState extends State<FlashcardStudyModesModal> {
  late FlashcardStudyMode _selectedMode;

  @override
  void initState() {
    super.initState();
    _selectedMode = widget.currentMode;
  }

  String _title(FlashcardStudyMode mode) =>
      widget.cefrPractice ? mode.cefrTitle : mode.title;

  @override
  Widget build(BuildContext context) {
    if (widget.cefrPractice) return _buildCefrSheet(context);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.hero),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. Drag handle
              Center(
                child: Container(
                  width: 32,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: AppColors.of(context).outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.s8),

              // 2. Header: Tiêu đề + Nút đóng
              Wrap(
                runSpacing: AppSpace.s8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.start,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Chế độ luyện tập',
                        style: Theme.of(context).textTheme.titleLarge!.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppColors.of(context).onSurface,
                              letterSpacing: -0.3,
                            ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Chọn phương pháp học bạn muốn',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                              color: AppColors.of(context).onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                  IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded,
                          size: AppDimensions.iconSmall)),
                ],
              ),
              const SizedBox(height: 10),

              // 3. Grid 2 cột: 7 chế độ học đồng đều, gọn gàng và cân đối màn hình
              LearningGrid(
                compact: true,
                children: FlashcardStudyMode.values.map((mode) {
                  final isSelected = _selectedMode == mode;
                  return _buildModeGridItem(mode, isSelected);
                }).toList(),
              ),
              const SizedBox(height: 10),

              // 4. Primary Button ở đáy
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    widget.onSelectMode(_selectedMode);
                    Navigator.of(context).pop(_selectedMode);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.of(context).primary,
                    foregroundColor: AppColors.of(context).surface,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppRadius.button), // 8px
                    ),
                    elevation: 0,
                    alignment: Alignment.center,
                  ),
                  child: Text(
                    'Bắt đầu với ${_title(_selectedMode)}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          height: 1.2,
                        ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Keep the title and primary action visible while the equal mode tiles
  /// scroll on small or enlarged-text viewports.
  Widget _buildCefrSheet(BuildContext context) => Container(
        key: const ValueKey('cefr-mode-sheet'),
        decoration: LearnHub.surface(context, depth: 0).copyWith(
            borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.hero))),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: SafeArea(
          top: false,
          child: LayoutBuilder(builder: (context, constraints) {
            final scale = (MediaQuery.textScalerOf(context).scale(16) / 16)
                .clamp(1.0, 3.0)
                .toDouble();
            final columns = (constraints.maxWidth / (140 * scale))
                .floor()
                .clamp(1, 2)
                .toInt();
            final extent = (columns == 2 ? 128.0 : 122.0) * scale;
            const modes = FlashcardStudyMode.values;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 32,
                    height: 3.5,
                    decoration: BoxDecoration(
                        color: AppColors.of(context).outlineVariant,
                        borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: AppSpace.s8),
                Row(children: [
                  Expanded(
                    child: Text('Chế độ luyện tập',
                        style: Theme.of(context).textTheme.titleLarge),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ]),
                const SizedBox(height: AppSpace.s8),
                Flexible(
                  child: SingleChildScrollView(
                    key: const ValueKey('cefr-mode-scroll'),
                    child: Column(
                      children: [
                        for (var start = 0;
                            start < modes.length;
                            start += columns) ...[
                          if (start > 0) const SizedBox(height: AppSpace.s12),
                          SizedBox(
                            height: extent,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var column = 0;
                                    column < columns;
                                    column++) ...[
                                  if (column > 0)
                                    const SizedBox(width: AppSpace.s12),
                                  Expanded(
                                    child: start + column < modes.length
                                        ? _buildCefrModeTile(
                                            modes[start + column],
                                            modes[start + column] ==
                                                _selectedMode)
                                        : const SizedBox.shrink(),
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
                const SizedBox(height: AppSpace.s12),
                ElevatedButton(
                  key: const ValueKey('cefr-mode-start'),
                  onPressed: () {
                    widget.onSelectMode(_selectedMode);
                    Navigator.of(context).pop(_selectedMode);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.of(context).primary,
                    foregroundColor: AppColors.of(context).onPrimary,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                    elevation: 0,
                    alignment: Alignment.center,
                  ),
                  child: Text('Bắt đầu với ${_title(_selectedMode)}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          height: 1.2,
                          color: AppColors.of(context).onPrimary)),
                ),
              ],
            );
          }),
        ),
      );

  Widget _buildCefrModeTile(FlashcardStudyMode mode, bool selected) {
    final tint = switch (mode) {
      FlashcardStudyMode.flipCard => LearnHub.mint,
      FlashcardStudyMode.typing => LearnHub.sky,
      FlashcardStudyMode.quiz => LearnHub.gold,
      FlashcardStudyMode.listening => AppTheme.tintIndigoBg,
      FlashcardStudyMode.cloze => AppTheme.tintGreenBg,
      FlashcardStudyMode.pronunciation => LearnHub.peach,
      FlashcardStudyMode.mixed => AppTheme.tintPurpleBg,
    };
    final typography = Theme.of(context).textTheme;
    final labelColor = selected ? LearnHub.ink : AppColors.of(context).onSurface;
    return Semantics(
      key: ValueKey('cefr-mode-${mode.name}'),
      button: true,
      selected: selected,
      child: DecoratedBox(
        decoration: LearnHub.surface(context,
            color: selected ? tint : null, radius: AppRadius.button, depth: 2),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => _selectedMode = mode),
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: LearnHub.surface(context, color: tint,
                          radius: 8, depth: 0),
                      child: Icon(mode.icon, color: LearnHub.ink, size: 17),
                    ),
                    const Spacer(),
                    if (selected)
                      const Icon(Icons.check_circle_rounded,
                          color: LearnHub.ink, size: 19),
                  ]),
                  const SizedBox(height: 5),
                  Text(_title(mode),
                      style: typography.labelMedium?.copyWith(color: labelColor)),
                  Text(mode.cefrDescription(web: kIsWeb),
                      style: typography.bodySmall?.copyWith(
                          color: selected ? LearnHub.ink : null, height: 1.15)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeGridItem(FlashcardStudyMode mode, bool isSelected) {
    return InkWell(
      onTap: () {
        setState(() {
          _selectedMode = mode;
        });
      },
      borderRadius: BorderRadius.circular(AppTheme.radiusMd), // 12px
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? mode.color.withValues(alpha: 0.04)
              : AppColors.of(context).surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(
            color:
                isSelected ? mode.color : AppColors.of(context).outlineVariant,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: mode.color.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Top: Icon + Dấu check nếu đang chọn
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: AppDimensions.iconContainerSmall,
                  height: AppDimensions.iconContainerSmall,
                  decoration: BoxDecoration(
                    color: mode.color,
                    borderRadius: BorderRadius.circular(AppTheme.radiusXs),
                  ),
                  child: Icon(
                    mode.icon,
                    color: AppColors.of(context).surface,
                    size: AppDimensions.iconExtraSmall,
                  ),
                ),
                if (isSelected)
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: mode.color,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check,
                      size: AppDimensions.iconExtraSmall,
                      color: AppColors.of(context).surface,
                    ),
                  ),
              ],
            ),

            const SizedBox(height: AppSpace.s12),
            // Tiêu đề & mô tả
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _title(mode),
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface,
                      ),
                ),
                const SizedBox(height: 1),
                Text(
                  widget.cefrPractice && mode == FlashcardStudyMode.quiz
                      ? 'Chọn nghĩa và kiểm tra từng câu'
                      : mode.subtitle,
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant,
                        height: 1.15,
                      ),
                ),
              ],
            ),

            if (!widget.cefrPractice || mode == widget.currentMode) ...[
              const SizedBox(height: AppSpace.s8),
              Text(
                widget.ieltsPractice && mode == FlashcardStudyMode.quiz
                    ? '2–4 đáp án'
                    : widget.cefrPractice
                        ? 'Đang dùng'
                        : mode.badgeText,
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isSelected
                          ? mode.color
                          : AppColors.of(context).onSurfaceVariant,
                    ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
