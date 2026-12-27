import 'package:flutter/material.dart';

import '../data/writing_original_local_review.dart';
import '../models/writing_model.dart';

/// Task 1 only. Checklist choices are transient and never change completion,
/// any AI result, the draft or a stored score.
class WritingOriginalLocalReview extends StatefulWidget {
  final WritingOriginalVisual visual;
  final String essay;

  const WritingOriginalLocalReview({
    super.key,
    required this.visual,
    required this.essay,
  });

  @override
  State<WritingOriginalLocalReview> createState() =>
      _WritingOriginalLocalReviewState();
}

class _WritingOriginalLocalReviewState
    extends State<WritingOriginalLocalReview> {
  final _checked = <int>{};

  @override
  Widget build(BuildContext context) {
    final review =
        WritingLiteralReview.fromVisual(widget.visual, widget.essay);
    final textTheme = Theme.of(context).textTheme;
    final groups = [
      ('Số liệu', review.values),
      ('Năm / mốc', review.periods),
      ('Đơn vị', review.units),
      ('Nhãn / đối tượng', review.labels),
    ];
    final hasMatches = groups.any((group) => group.$2.isNotEmpty);
    const checks = [
      'Introduction: đã giới thiệu biểu đồ',
      'Overview: đã nêu đặc điểm chính',
      'Body: đã mô tả và so sánh phù hợp',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Đối chiếu từ khóa trong bài',
          style: textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        const Text(
          'Chỉ hiện từ hoặc số liệu trùng nguồn. Không xác nhận câu đúng, '
          'đủ ý, dùng đúng đơn vị hay Band IELTS.',
        ),
        const SizedBox(height: 8),
        if (!hasMatches)
          const Text('Chưa thấy từ khóa hoặc số liệu khớp trực tiếp.')
        else
          for (final (title, tokens) in groups)
            if (tokens.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('$title: ${tokens.join(', ')}'),
              ),
        const SizedBox(height: 12),
        Text(widget.visual.reviewHint),
        const SizedBox(height: 12),
        Text(
          'Tự rà soát bố cục (không lưu)',
          style: textTheme.titleSmall,
        ),
        for (var i = 0; i < checks.length; i++)
          CheckboxListTile(
            key: ValueKey('writing-original-checklist-$i'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(checks[i]),
            value: _checked.contains(i),
            onChanged: (checked) {
              setState(() {
                if (checked == true) {
                  _checked.add(i);
                } else {
                  _checked.remove(i);
                }
              });
            },
          ),
      ],
    );
  }
}
