import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../models/reading_test_model.dart';

class ReadingPassageView extends StatelessWidget {
  final ReadingPassage passage;
  final double fontSize;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;

  const ReadingPassageView({
    super.key,
    required this.passage,
    required this.fontSize,
    required this.onZoomIn,
    required this.onZoomOut,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.of(context).surface,
      child: Column(
        children: [
          // Control Bar: Font Scaling & Passage Title
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.of(context).surfaceContainerLow,
              border: Border(
                bottom: BorderSide(color: AppColors.of(context).outlineVariant),
              ),
            ),
            child: Wrap(
              runSpacing: AppSpace.s8,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.tintIndigoBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'PASSAGE ${passage.partNumber}',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).primary,
                        ),
                  ),
                ),
                Text(
                  'Cỡ chữ: ',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall!
                      .copyWith(color: AppColors.of(context).onSurfaceVariant),
                ),
                InkWell(
                  onTap: onZoomOut,
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).surface,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                          color: AppColors.of(context).outline, width: 1.5),
                    ),
                    child: Text('A-',
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium!
                            .copyWith(fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: onZoomIn,
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).surface,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                          color: AppColors.of(context).outline, width: 1.5),
                    ),
                    child: Text('A+',
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium!
                            .copyWith(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),

          // Scrollable Passage Body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    passage.title,
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                          fontSize: fontSize + 4,
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).onSurface,
                          height: 1.3,
                        ),
                  ),
                  if (passage.subtitle.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.s4),
                    Text(
                      passage.subtitle,
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                            fontSize: fontSize - 1,
                            fontStyle: FontStyle.italic,
                            color: AppColors.of(context).onSurfaceVariant,
                            height: 1.35,
                          ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Divider(color: AppColors.of(context).outlineVariant),
                  const SizedBox(height: 10),
                  SelectableText(
                    passage.content,
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          fontSize: fontSize,
                          color: AppColors.of(context).onSurface,
                          height: 1.65,
                          letterSpacing: 0.2,
                        ),
                  ),
                  const SizedBox(height: AppSpace.s40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
