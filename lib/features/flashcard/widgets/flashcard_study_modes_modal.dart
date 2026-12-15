import '../../../shared/widgets/learning_ui.dart';
import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import 'flashcard_mode_bottom_bar.dart';

/// Modal BottomSheet "Chế độ luyện tập" chuẩn ảnh tham khảo thực tế của người dùng
/// Mở từ đáy lên, bo góc đỉnh 16px, chứa lưới 7 phương pháp học (kèm chế độ Tổng hợp)
class FlashcardStudyModesModal extends StatefulWidget {
  final FlashcardStudyMode currentMode;
  final ValueChanged<FlashcardStudyMode> onSelectMode;

  const FlashcardStudyModesModal({
    super.key,
    required this.currentMode,
    required this.onSelectMode,
  });

  /// Hàm tiện ích mở modal nhanh từ bất kỳ đâu
  static Future<FlashcardStudyMode?> show({
    required BuildContext context,
    required FlashcardStudyMode currentMode,
    required ValueChanged<FlashcardStudyMode> onSelectMode,
  }) {
    return showModalBottomSheet<FlashcardStudyMode>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FlashcardStudyModesModal(
        currentMode: currentMode,
        onSelectMode: onSelectMode,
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

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(
              AppRadius.hero), // Chuẩn THEME_STANDARDS: Modal 16px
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

              // 3. Grid 2 cột: 8 chế độ học đồng đều, gọn gàng và cân đối màn hình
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
                    'Bắt đầu với ${_selectedMode.title}',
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
                  mode.title,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface,
                      ),
                ),
                const SizedBox(height: 1),
                Text(
                  mode.subtitle,
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant,
                        height: 1.15,
                      ),
                ),
              ],
            ),

            const SizedBox(height: AppSpace.s8),
            // Badge trạng thái ở đáy thẻ
            Text(
              mode.badgeText,
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isSelected
                        ? mode.color
                        : AppColors.of(context).onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
