import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../data/listening_original_practice.dart';

enum _ReviewFilter { all, wrong, blank }

/// Only shown after the forty original practice questions have been submitted.
/// The current result is immutable; retry does not change the first receipt.
class ListeningOriginalSummary extends StatefulWidget {
  const ListeningOriginalSummary({
    super.key,
    required this.items,
    required this.receipt,
    required this.current,
    required this.saved,
    required this.saving,
    required this.guest,
    required this.onSave,
    required this.onRetry,
    required this.onReviewChanged,
  });

  final List<ListeningOriginalItem> items;
  final ListeningOriginalReceipt receipt;
  final bool current;
  final bool saved;
  final bool saving;
  final bool guest;
  final VoidCallback onSave;
  final VoidCallback onRetry;
  final ValueChanged<bool> onReviewChanged;

  @override
  State<ListeningOriginalSummary> createState() => _ListeningOriginalSummaryState();
}

class _ListeningOriginalSummaryState extends State<ListeningOriginalSummary> {
  bool _review = false;
  _ReviewFilter _filter = _ReviewFilter.all;
  int get _correct => widget.receipt.correct;
  int get _wrong => widget.receipt.wrong;
  int get _blank => widget.receipt.blank;
  List<ListeningOriginalItem> get _visible => widget.items.where((item) =>
    switch (_filter) {
      _ReviewFilter.all => true,
      _ReviewFilter.wrong => !item.correct && !item.blank,
      _ReviewFilter.blank => item.blank,
    }).toList();

  void _setReview(bool value, {_ReviewFilter? filter}) {
    setState(() {
      _review = value;
      if (filter != null) _filter = filter;
    });
    widget.onReviewChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_review,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _review) _setReview(false);
      },
      child: Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        leading: AppBackButton(onPressed: _review
            ? () => _setReview(false) : null),
        title: Text(_review ? 'Xem đáp án' : 'Kết quả luyện nghe'),
      ),
      body: ResponsiveContent(
        child: !widget.current
            ? const Center(child: Text('Phiên đã đổi. Hãy quay lại danh sách đề.'))
            : SafeArea(
                child: ListView(
                  key: ValueKey(_review ? 'original-listening-review' : 'original-listening-result'),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (!_review) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: LearnHub.surface(context),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.receipt.sourceId == ListeningOriginalPractice.id
                                ? 'Bài luyện StudyDeck'
                                : 'Bài luyện StudyDeck 2',
                                style: Theme.of(context).textTheme.titleMedium),
                            const Text('Bản đọc máy · Không phải điểm IELTS'),
                            const SizedBox(height: 12),
                            Text('$_correct/${widget.receipt.total}',
                                key: const ValueKey('original-listening-score'),
                                style: Theme.of(context).textTheme.headlineMedium),
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                              value: _correct / widget.receipt.total,
                              backgroundColor: colors.surfaceContainerHighest,
                              color: _success(colors),
                            ),
                            const SizedBox(height: 12),
                            Wrap(spacing: 18, runSpacing: 8, children: [
                              _count('Đúng', _correct, _success(colors)),
                              _count('Sai', _wrong, colors.error),
                              _count('Bỏ trống', _blank, colors.onSurfaceVariant),
                            ]),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        decoration: LearnHub.surface(context, depth: 0, radius: 10),
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Kết quả từng Part',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 8),
                            for (var part = 0; part < 4; part++) ...[
                              _partScore(context, part),
                              if (part < 3) const SizedBox(height: 8),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (widget.guest)
                        const Text('Khách: không lưu kết quả sau khi rời bài.')
                      else if (widget.saved)
                        const Text('Biên nhận lượt nộp đầu được giữ; kết quả gần nhất hợp lệ dùng để gợi ý ôn tập. Chỉ lưu trên thiết bị này.')
                      else if (widget.saving)
                        const Text('Đang lưu kết quả...')
                      else ...[
                        const Text('Chưa lưu được biên nhận trên thiết bị.'),
                        TextButton(onPressed: widget.onSave,
                            child: const Text('Thử lưu lại')),
                      ],
                      const SizedBox(height: 12),
                      FilledButton(onPressed: () => _setReview(true, filter: _ReviewFilter.all),
                          child: const Text('Xem đáp án')),
                      if (_wrong > 0)
                        OutlinedButton(
                          onPressed: () => _setReview(true, filter: _ReviewFilter.wrong),
                          child: const Text('Ôn câu sai'),
                        ),
                      OutlinedButton(onPressed: widget.saving ? null : widget.onRetry,
                          child: const Text('Làm lại')),
                      TextButton(onPressed: () => Navigator.maybePop(context),
                          child: const Text('Về danh sách đề')),
                    ] else ...[
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final entry in const {
                          _ReviewFilter.all: 'Tất cả',
                          _ReviewFilter.wrong: 'Câu sai',
                          _ReviewFilter.blank: 'Bỏ trống',
                        }.entries)
                          ChoiceChip(
                            label: Text(entry.value),
                            selected: _filter == entry.key,
                            onSelected: (_) => setState(() => _filter = entry.key),
                          ),
                      ]),
                      const SizedBox(height: 12),
                      if (_visible.isEmpty) const Text('Không có câu trong nhóm này.'),
                      for (final item in _visible) _item(context, item),
                    ],
                  ],
                ),
              ),
      ),
      ),
    );
  }

  Color _success(ColorScheme colors) => colors.brightness == Brightness.dark
      ? LearnHub.mint : const Color(0xFF176739);

  Widget _partScore(BuildContext context, int part) {
    final items = widget.items.skip(part * 10).take(10);
    final correct = items.where((item) => item.correct).length;
    final blank = items.where((item) => item.blank).length;
    final colors = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Part ${part + 1} · $correct/10 đúng · $blank bỏ trống'),
      const SizedBox(height: 4),
      LinearProgressIndicator(
        value: correct / 10,
        color: _success(colors),
        backgroundColor: colors.surfaceContainerHighest,
      ),
    ]);
  }

  Widget _count(String label, int count, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('$count', style: TextStyle(color: color, fontWeight: FontWeight.bold)),
      Text(label),
    ],
  );

  Widget _item(BuildContext context, ListeningOriginalItem item) {
    final question = item.question;
    final colors = Theme.of(context).colorScheme;
    final color = item.blank ? colors.onSurfaceVariant :
        item.correct ? _success(colors) : colors.error;
    return Container(
      key: ValueKey('original-listening-review-${question.questionNumber}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: LearnHub.surface(context, depth: 0, radius: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(item.blank ? Icons.remove_circle_outline :
              item.correct ? Icons.check_circle_outline : Icons.cancel_outlined,
              color: color),
          const SizedBox(width: 8),
          Expanded(child: Text('Câu ${question.questionNumber} · ${item.blank ? "Bỏ trống" : item.correct ? "Đúng" : "Sai"}',
            style: TextStyle(color: color))),
        ]),
        const SizedBox(height: 6),
        Text(question.questionText),
        const SizedBox(height: 6),
        Text('Bạn: ${item.blank ? "Chưa trả lời" : ListeningOriginalPractice.answerText(question, item.answer)}'),
        Text('Đáp án: ${ListeningOriginalPractice.answerText(question, question.correctAnswer)}'),
        const SizedBox(height: 6),
        Text('Lời nghe: ${question.transcriptEvidence}',
            style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}
