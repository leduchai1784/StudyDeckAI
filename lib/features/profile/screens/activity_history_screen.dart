import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/storage/user_scope.dart';
import '../../../models/user_deck_progress.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../skills/speaking/models/speaking_model.dart';
import '../../skills/speaking/services/speaking_completion_store.dart';
import '../../skills/speaking/services/shadowing_completion_store.dart';
import '../../skills/writing/data/writing_original_completion.dart';
import '../widgets/retained_history_sheet.dart';
import '../widgets/skill_evidence_panel.dart';

typedef _ActivityEntry = ({
  DateTime date,
  String title,
  String result,
  QuizSession? quiz,
});

/// Chronological, device-local retained results. A score receipt alone does
/// not establish proficiency, a learning day, or individual wrong answers.
class ActivityHistoryScreen extends StatefulWidget {
  const ActivityHistoryScreen({super.key, this.launchLease});
  final UserLease? launchLease;

  @override
  State<ActivityHistoryScreen> createState() => _ActivityHistoryScreenState();
}

class _ActivityHistoryScreenState extends State<ActivityHistoryScreen> {
  late final _lease = widget.launchLease ?? UserScope.instance.capture();
  final _progress = FlashcardProgressService();
  List<_ActivityEntry> _entries = const [];
  Set<String> _failed = const {};
  bool _loading = true, _fetching = false, _opening = false;
  int _limit = 30;
  bool _bySkill = false;
  List<QuizSession> _quizzes = const [];
  bool _quizUnavailable = false;

  bool get _current => _lease.owner != null && _lease.isCurrent;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _load();
  }

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    setState(() {
      _entries = const [];
      _quizzes = const [];
      _quizUnavailable = false;
      _failed = const {};
      _loading = false;
      _opening = false;
    });
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  String _sourceTitle(RetainedSource source) => switch (source) {
    RetainedSource.cefr => 'Từ vựng CEFR',
    RetainedSource.ielts => 'Từ vựng IELTS',
    RetainedSource.reading => 'Reading · Cambridge 15 Test 4',
    RetainedSource.cam15Three => 'Reading · Cambridge 15 Test 3',
    RetainedSource.dictation => 'Chép chính tả',
    RetainedSource.grammar => 'Ngữ pháp',
    RetainedSource.ipa => 'Phân biệt âm IPA',
    RetainedSource.readingOriginal => 'Reading · StudyDeck 40 câu',
    RetainedSource.readingTypedOriginal => 'Reading · StudyDeck 15 câu',
    RetainedSource.listeningOriginal => 'Listening · StudyDeck',
    RetainedSource.grammarOriginal => 'Ngữ pháp · StudyDeck',
  };

  Future<void> _load() async {
    if (!mounted || !_current || _fetching) return;
    _fetching = true;
    setState(() {
      _loading = true;
      _entries = const [];
      _failed = const {};
      _limit = 30;
    });
    final entries = <_ActivityEntry>[];
    final failed = <String>{};
    List<QuizSession> quizzes = const [];
    bool quizUnavailable = false;
    try {
      for (final source in RetainedSource.values) {
        if (!_current) return;
        final title = _sourceTitle(source);
        try {
          final rows = await source.readHistory(_lease);
          if (!_current) return;
          _validateDates(rows.map((row) => row.date));
          entries.addAll(rows.map((row) => (
            date: row.date,
            title: title,
            result: row.result.replaceAll(r'\n', '\n'),
            quiz: null,
          )));
        } catch (_) {
          failed.add(title);
        }
      }
      if (!_current) return;
      try {
        quizzes = await _progress.getAllQuizSessions();
        if (!_current) return;
        _validateDates(quizzes.map((quiz) => quiz.completedAt));
        var labels = <String, ({String? name, bool removed})>{};
        try {
          labels = await _progress.getPersonalQuizHistoryLabels(
              quizzes.map((quiz) => quiz.deckId).toSet());
        } catch (_) {
          // Missing display metadata does not invalidate stored results.
        }
        if (!_current) return;
        for (final quiz in quizzes) {
          final label = labels[quiz.deckId];
          final title = label?.removed == true
              ? 'Quiz · Bộ thẻ đã bỏ'
              : label?.name != null
                  ? 'Quiz · ${label!.name}'
                  : FlashcardProgressService.isPersonalQuizDeckId(quiz.deckId)
                      ? 'Quiz · Chưa xác minh tên bộ thẻ'
                      : 'Quiz ${quiz.deckId}';
          entries.add((
            date: quiz.completedAt,
            title: title,
            result: '${quiz.correctAnswers}/${quiz.totalQuestions} câu đúng',
            quiz: quiz,
          ));
        }
      } catch (_) {
        quizzes = const [];
        quizUnavailable = true;
        failed.add('Quiz');
      }
      Future<void> completion(
          String title, Future<List<DateTime>> Function() read) async {
        if (!_current) return;
        try {
          final dates = await read();
          if (!_current) return;
          _validateDates(dates);
          entries.addAll(dates.map((date) => (
            date: date,
            title: title,
            result: 'Đã xác nhận hoàn thành',
            quiz: null,
          )));
        } catch (_) {
          failed.add(title);
        }
      }
      if (!_current) return;
      try {
        final rows =
            await SpeakingCompletionStore(expectedLease: _lease).read();
        if (!_current) return;
        _validateDates(rows.map((row) => row.confirmedAtUtc));
        // Receipts prove only the confirmed prompt's Part and response kind.
        // Older source revisions need no current catalog title lookup.
        entries.addAll(rows.map((row) => (
          date: row.confirmedAtUtc,
          title: 'Speaking · ${switch (row.part) {
            SpeakingPart.part1 => 'Part 1',
            SpeakingPart.part2 => 'Part 2',
            SpeakingPart.part3 => 'Part 3',
          }}',
          result: 'Đã xác nhận câu trả lời · ${switch (row.kind) {
            SpeakingCompletionKind.typed => 'Văn bản',
            SpeakingCompletionKind.recorded => 'Bản ghi âm',
            SpeakingCompletionKind.typedAndRecorded => 'Văn bản và bản ghi âm',
          }}',
          quiz: null,
        )));
      } catch (_) {
        failed.add('Speaking');
      }
      await completion('Shadowing', () async =>
          (await ShadowingCompletionStore(expectedLease: _lease).read())
              .map((row) => row.confirmedAtUtc).toList());
      await completion('Writing · StudyDeck', () async =>
          (await WritingOriginalCompletionRepository(lease: _lease).read())
              .map((row) => row.confirmedAt).toList());

      entries.sort((a, b) => b.date.compareTo(a.date));
      if (mounted && _current) {
        setState(() {
          _entries = List.unmodifiable(entries);
          _quizzes = List.unmodifiable(quizzes);
          _quizUnavailable = quizUnavailable;
          _failed = Set.unmodifiable(failed);
        });
      }
    } finally {
      _fetching = false;
      if (mounted && _current) setState(() => _loading = false);
    }
  }

  // A receipt dated after the source read is not truthful chronological
  // history. Fail only that source while retaining unrelated valid receipts.
  void _validateDates(Iterable<DateTime> dates) {
    final cutoff = DateTime.now();
    if (dates.any((date) => date.isAfter(cutoff))) {
      throw const FormatException('Future-dated activity history');
    }
  }

  String _two(int value) => value.toString().padLeft(2, '0');
  String _day(DateTime value) {
    final date = value.toLocal();
    return '${_two(date.day)}/${_two(date.month)}/${date.year}';
  }

  String _time(DateTime value) {
    final date = value.toLocal();
    return '${_two(date.hour)}:${_two(date.minute)}';
  }

  Future<void> _openQuiz(QuizSession quiz) async {
    if (!_current || _opening || _fetching) return;
    setState(() => _opening = true);
    try {
      await context.push(
          '/profile/history/${Uri.encodeComponent(quiz.deckId)}/${Uri.encodeComponent(quiz.id)}',
          extra: {'launchLease': _lease});
      if (mounted && _current) await _load();
    } finally {
      if (mounted && _current) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return LearningPage(
      title: 'Lịch sử bài làm',
      showBackButton: true,
      onRefresh: _current && !_opening ? _load : null,
      children: [
        if (!_lease.isCurrent)
          const LearningStatePanel(kind: LearningStateKind.sessionExpired)
        else if (_lease.owner == null)
          const LearningStatePanel(kind: LearningStateKind.unauthorized)
        else if (_loading)
          const LearningStatePanel(kind: LearningStateKind.loading)
        else ...[
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Theo ngày'),
                selected: !_bySkill,
                onSelected: _opening ? null : (_) => setState(() => _bySkill = false),
              ),
              ChoiceChip(
                label: const Text('Theo kỹ năng'),
                selected: _bySkill,
                onSelected: _opening ? null : (_) => setState(() => _bySkill = true),
              ),
            ],
          ),
          if (_bySkill) ...[
            SkillEvidencePanel(history: _quizzes, historyUnavailable: _quizUnavailable),
          ] else ...[
          if (_entries.isNotEmpty)
            Text('Kết quả lưu trên thiết bị', style: type.bodySmall),
          if (_failed.isNotEmpty)
            LearningStatePanel(
              kind: LearningStateKind.error,
              title: 'Một số kết quả chưa tải được',
              message: _failed.join(' · '),
              onRetry: _load,
            ),
          if (_entries.isEmpty && _failed.isEmpty)
            const LearningStatePanel(
              kind: LearningStateKind.empty,
              title: 'Chưa có kết quả đã lưu',
            ),
          for (var index = 0; index < _entries.length && index < _limit;
              index++) ...[
            if (index == 0 ||
                _day(_entries[index - 1].date) != _day(_entries[index].date))
              LearningSection(_day(_entries[index].date)),
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(_entries[index].title, style: type.titleMedium),
                subtitle: Text(
                    '${_time(_entries[index].date)} · ${_entries[index].result}'),
                trailing: _entries[index].quiz == null
                    ? null
                    : const Icon(Icons.chevron_right_rounded),
                onTap: _opening || _entries[index].quiz == null
                    ? null
                    : () => _openQuiz(_entries[index].quiz!),
              ),
            ),
          ],
          if (_entries.length > _limit)
            OutlinedButton(
              onPressed: _current
                  ? () => setState(() => _limit += 30)
                  : null,
              child: const Text('Xem thêm kết quả'),
            ),
          ],
        ],
      ],
    );
  }
}
