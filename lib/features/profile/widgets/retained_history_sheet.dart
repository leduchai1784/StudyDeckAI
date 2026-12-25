import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../services/dictation_score_repository.dart';
import '../../../services/grammar_score_repository.dart';
import '../../../services/ipa_progress_service.dart';
import '../../../services/reading_cam15_three_receipts.dart';
import '../../../services/reading_full_score_repository.dart';
import '../../../services/vocabulary_practice_score_repository.dart';
import '../../../shared/widgets/learn_hub.dart';

typedef _Entry = ({DateTime date, String result});

// Answer coverage comes only from the frozen server-scored receipt. Older
// receipts have no count; a low score alone cannot distinguish wrong from blank.
String readingAnswerCoverage(ReadingFullPracticeScore row) {
  final answered = row.answeredCount;
  const total = ReadingFullPracticeScore.total;
  if (answered == null) return 'Chưa lưu số câu đã trả lời';
  return 'Đã trả lời $answered/$total · Sai ${answered - row.correct} · Bỏ trống ${total - answered}';
}

enum RetainedSource {
  cefr,
  ielts,
  reading,
  cam15Three,
  dictation,
  grammar,
  ipa;

  Future<List<_Entry>> _read() async {
    switch (this) {
      case cefr:
      case ielts:
        final kind = this == cefr
            ? VocabularyPracticeKind.cefr
            : VocabularyPracticeKind.ielts;
        final rows =
            await VocabularyPracticeScoreRepository().readHistory(kind);
        return [
          for (final row in rows)
            (
              date: row.completedAt,
              result: '${row.correct}/${row.total} câu đúng'
            ),
        ];
      case grammar:
        final rows = await GrammarScoreRepository().readHistory();
        return [
          for (final row in rows)
            (
              date: row.receivedAt,
              result: '${row.correct}/${row.total} câu đúng'
            ),
        ];
      case ipa:
        final progress = IpaProgressService();
        try {
          await progress.load(synchronize: false);
          return [
            for (final row in progress.localPracticeHistory)
              (
                date: row.completedAt,
                result: '${row.correct}/${row.total} câu đúng'
              ),
          ];
        } finally {
          progress.dispose();
        }
      case cam15Three:
        final rows = await Cam15ThreeReceipts().read();
        return [
          for (final row in rows)
            (
              date: row.receivedAt,
              result: '${row.correct}/40 câu đúng · Đã trả lời ${row.answered}/40'
            ),
        ];
      case reading:
        final rows = await ReadingFullScoreRepository().readReceipts();
        return [
          for (final row in rows)
            (
              date: row.receivedAt,
              result:
                  '${row.correct}/${ReadingFullPracticeScore.total} câu đúng\n'
                      '${readingAnswerCoverage(row)}'
            ),
        ];
      case dictation:
        final rows = await DictationScoreRepository().readHistory();
        return [
          for (final row in rows)
            (
              date: row.completedAt,
              result:
                  '${row.exactCount}/${row.checkedCount} câu khớp hoàn toàn\n'
                      'Đã kiểm tra ${row.checkedCount}/${row.totalCount} câu\n'
                      'Tỉ lệ khớp từ trung bình: ${row.wordMatchPercent}%'
            ),
        ];
    }
  }
}

class RetainedHistorySheet extends StatefulWidget {
  const RetainedHistorySheet(
      {super.key,
      required this.lease,
      required this.source,
      required this.title,
      required this.description});

  final UserLease lease;
  final RetainedSource source;
  final String title;
  final String description;

  @override
  State<RetainedHistorySheet> createState() => _RetainedHistorySheetState();
}

class _RetainedHistorySheetState extends State<RetainedHistorySheet> {
  late Future<List<_Entry>> _history = widget.source._read();

  String _date(DateTime date) {
    final prefix =
        widget.source == RetainedSource.grammar ||
                widget.source == RetainedSource.reading ||
                widget.source == RetainedSource.cam15Three
            ? 'Nhận kết quả: '
            : '';
    final local = date.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '$prefix${two(local.day)}/${two(local.month)}/${local.year} · ${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: 0.85,
        child: Column(children: [
          const Align(alignment: Alignment.centerRight, child: CloseButton()),
          Expanded(
              child: ListenableBuilder(
            listenable: widget.lease.scope,
            builder: (context, _) {
              if (!widget.lease.isCurrent || widget.lease.owner == null) {
                return const Center(
                    child: Text('Phiên đăng nhập đã thay đổi.'));
              }
              return FutureBuilder(
                future: _history,
                builder: (context, snapshot) => SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpace.s16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Lịch sử · ${widget.title}',
                            style: text.titleLarge),
                        Text(widget.description, style: text.bodyMedium),
                        if (widget.source == RetainedSource.grammar)
                          const Text(
                              'Tối đa ${GrammarScoreRepository.historyLimit} kết quả gần nhất theo ngày nhận.'),
                        const SizedBox(height: AppSpace.s16),
                        if (snapshot.connectionState != ConnectionState.done)
                          const Text('Đang tải lịch sử…')
                        else if (snapshot.hasError) ...[
                          const Text('Chưa đọc được lịch sử trên máy này.'),
                          HubAction('Thử lại', onPressed: () {
                            if (widget.lease.isCurrent) {
                              setState(() {
                                _history = widget.source._read();
                              });
                            }
                          }),
                        ] else if (snapshot.requireData.isEmpty)
                          const Text('Chưa có lượt nào được lưu trên máy này.')
                        else
                          for (final entry in snapshot.requireData)
                            Container(
                              decoration: LearnHub.surface(context),
                              padding: const EdgeInsets.all(AppSpace.s16),
                              margin:
                                  const EdgeInsets.only(bottom: AppSpace.s16),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(_date(entry.date),
                                        style: text.bodySmall),
                                    Text(entry.result, style: text.titleSmall),
                                  ]),
                            ),
                      ]),
                ),
              );
            },
          )),
        ]),
      ),
    );
  }
}
