import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/network/supabase_service.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/user_deck_progress.dart';
import '../../../services/skill_evidence_service.dart';
import '../../../services/grammar_score_repository.dart';
import '../../../services/dictation_score_repository.dart';
import '../../../services/reading_cam15_three_receipts.dart';
import '../../../services/reading_full_score_repository.dart';
import '../../../services/ipa_progress_service.dart';
import '../../../services/vocabulary_practice_score_repository.dart';

import 'retained_history_sheet.dart';

class _DictationEvidence extends PracticeEvidence {
  _DictationEvidence(this.latest, int count)
      : super(correct: latest.exactCount, total: latest.checkedCount, count: count);

  final DictationPracticeScore latest;
}

class _ReadingFullEvidence extends PracticeEvidence {
  _ReadingFullEvidence(this.latest, int count)
      : super(
            correct: latest.correct,
            total: ReadingFullPracticeScore.total,
            count: count);

  final ReadingFullPracticeScore latest;
}

class SkillEvidencePanel extends StatefulWidget {
  const SkillEvidencePanel({
    super.key,
    required this.history,
    required this.historyUnavailable,
  });

  final List<QuizSession> history;
  final bool historyUnavailable;

  @override
  State<SkillEvidencePanel> createState() => _SkillEvidencePanelState();
}

class _SkillEvidencePanelState extends State<SkillEvidencePanel> {
  final _lease = UserScope.instance.capture();
  PracticeEvidence? _reading, _listening, _grammar, _ipa;
  PracticeEvidence? _readingFull, _candidate, _dictation;
  final _vocabulary = <VocabularyPracticeKind, PracticeEvidence>{};
  bool _loading = false;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _load();
  }

  void _scopeChanged() {
    if (mounted && !_lease.isCurrent) {
      ++_version;
      setState(() {
        _reading = null;
        _listening = null;
        _grammar = null;
        _ipa = null;
        _readingFull = _candidate = _dictation = null;
        _vocabulary.clear();
        _loading = false;
      });
    }
  }

  Future<void> _load() async {
    if (!_lease.isCurrent || _lease.owner == null || _loading) return;
    final version = ++_version;
    setState(() {
      _loading = true;
      _readingFull = _candidate = _dictation = null;
      _reading = _listening = _grammar = _ipa = null;
      _vocabulary.clear();
    });

    bool current() => mounted && _lease.isCurrent && version == _version;

    Future<void> loadRow(Future<PracticeEvidence> Function() read,
        ValueChanged<PracticeEvidence> publish) async {
      PracticeEvidence result;
      try {
        result = await read();
      } catch (_) {
        result = const PracticeEvidence(unavailable: true);
      }
      if (current()) setState(() => publish(result));
    }

    SkillEvidenceService service() =>
        SkillEvidenceService(SupabaseService.instance.client);
    await Future.wait([
      loadRow(() => service().reading(), (value) => _reading = value),
      loadRow(() => service().listening(), (value) => _listening = value),
      loadRow(() => GrammarScoreRepository().readEvidence(),
          (value) => _grammar = value),
      for (final kind in VocabularyPracticeKind.values)
        loadRow(() => VocabularyPracticeScoreRepository().readEvidence(kind),
            (value) => _vocabulary[kind] = value),
      loadRow(() async {
        final rows = await Cam15ThreeReceipts().read();
        return rows.isEmpty
            ? const PracticeEvidence()
            : PracticeEvidence(correct: rows.first.correct, total: 40, count: rows.length);
      }, (value) => _candidate = value),
      loadRow(() async {
        final rows = await ReadingFullScoreRepository().readReceipts();
        return rows.isEmpty
            ? const PracticeEvidence()
            : _ReadingFullEvidence(rows.first, rows.length);
      }, (value) => _readingFull = value),
      loadRow(() async {
        final rows = await DictationScoreRepository().readHistory();
        return rows.isEmpty
            ? const PracticeEvidence()
            : _DictationEvidence(rows.first, rows.length);
      }, (value) => _dictation = value),
      loadRow(_readIpaEvidence, (value) => _ipa = value),
    ]);
    if (current()) setState(() => _loading = false);
  }

  Future<PracticeEvidence> _readIpaEvidence() async {
    final progress = IpaProgressService();
    try {
      await progress.load(synchronize: false);
      return progress.localPracticeEvidence;
    } finally {
      progress.dispose();
    }
  }

  @override
  void dispose() {
    ++_version;
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_lease.isCurrent) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final deckQuiz = PracticeEvidence.vocabulary(widget.history,
        unavailable: widget.historyUnavailable);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Kết quả luyện tập gần nhất',
                style: text.titleMedium),
            const SizedBox(height: AppSpace.s4),
            Text('Số câu đúng trong bài đã chấm, không quy đổi thành Band IELTS hay trình độ CEFR.',
                style: text.bodySmall),
            if (_loading) ...[
              const SizedBox(height: AppSpace.s8),
              const LinearProgressIndicator(),
            ],
            _row(context, 'Quiz bộ thẻ', deckQuiz, 'Quiz đã lưu trên máy'),
            const Divider(),
            _row(context, 'Từ vựng CEFR', _vocabulary[VocabularyPracticeKind.cefr],
                'Lượt chọn nghĩa đầu tiên đã lưu trên máy',
                history: RetainedSource.cefr),
            const Divider(),
            _row(context, 'Từ vựng IELTS', _vocabulary[VocabularyPracticeKind.ielts],
                'Lượt chọn nghĩa đầu tiên đã lưu trên máy',
                history: RetainedSource.ielts),
            const Divider(),
            _row(context, 'Đọc', _reading, 'Bài chấm bởi máy chủ', cloud: true),
            const Divider(),
            _row(context, 'Đọc 40 câu', _readingFull,
                'Cambridge 15 Test 4 · Chỉ tính kết quả máy chủ đã chấm và lưu trên máy này',
                history: RetainedSource.reading),
            const Divider(),
            _row(context, 'Đọc · Cambridge 15 Test 3', _candidate,
                'Điểm máy chủ lưu trên thiết bị này theo ngày nhận kết quả.',
                history: RetainedSource.cam15Three),
            const Divider(),
            _row(context, 'Nghe', _listening, 'Bài chấm bởi máy chủ', cloud: true),
            const Divider(),
            _row(context, 'Nghe chép chính tả', _dictation,
                'Lần kiểm tra đầu tiên của mỗi câu, lưu trên máy. Không tính vào điểm Nghe.',
                history: RetainedSource.dictation),
            const Divider(),
            _row(context, 'Phân biệt âm IPA', _ipa,
                'Chỉ tính lượt gốc đã hoàn thành trong các lượt đang lưu trên máy này, không phải điểm Nói.',
                history: RetainedSource.ipa),
            const Divider(),
            _row(context, 'Nói', const PracticeEvidence(), 'Chưa có nguồn điểm kỹ năng này'),
            const Divider(),
            _row(context, 'Viết', const PracticeEvidence(), 'Chưa có nguồn điểm kỹ năng này'),
            const Divider(),
            _row(context, 'Ngữ pháp', _grammar,
                'Lượt chấm máy chủ đã lưu trên máy',
                history: RetainedSource.grammar),
            if (_lease.owner != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Làm mới kết quả'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String label, PracticeEvidence? evidence,
      String source, {bool cloud = false, RetainedSource? history}) {
    final text = Theme.of(context).textTheme;
    final String summary;
    if (evidence?.unavailable == true) {
      summary = 'Chưa tải được kết quả';
    } else if (evidence is _DictationEvidence) {
      summary = '${evidence.correct}/${evidence.total} câu khớp hoàn toàn';
    } else if (evidence?.correct != null && evidence?.total != null) {
      summary = '${evidence!.correct}/${evidence.total} câu đúng';
    } else if (evidence == null && _loading) {
      summary = 'Đang tải kết quả';
    } else {
      summary = 'Chưa có điểm';
    }
    final String coverage = evidence?.correct != null
        ? cloud
            ? '${evidence!.count} lượt gần nhất (tối đa ${SkillEvidenceService.historyLimit})'
            : '${evidence!.count} lượt còn lưu'
        : source;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.titleSmall),
          Text(summary, style: text.bodyMedium),
          if (evidence is _DictationEvidence) ...[
            Text('Đã kiểm tra ${evidence.latest.checkedCount}/${evidence.latest.totalCount} câu',
                style: text.bodySmall),
            Text('Tỉ lệ khớp từ trung bình: ${evidence.latest.wordMatchPercent}%',
                style: text.bodySmall),
          ],
          if (evidence is _ReadingFullEvidence)
            Text(readingAnswerCoverage(evidence.latest), style: text.bodySmall),
          Text(coverage, style: text.bodySmall),
          if (evidence?.correct != null)
            Text(source, style: text.bodySmall),
          if (history != null && _lease.owner != null)
            TextButton.icon(
              onPressed: () {
                if (!_lease.isCurrent) return;
                showModalBottomSheet<void>(
                  context: context,
                  useRootNavigator: true,
                  useSafeArea: true,
                  isScrollControlled: true,
                  // The tab shell handles system Back by switching to Home.
                  // Give the visible sheet priority until it closes.
                  builder: (sheetContext) => BackButtonListener(
                    onBackButtonPressed: () async {
                      if (ModalRoute.of(sheetContext)?.isCurrent != true) {
                        return false;
                      }
                      Navigator.of(sheetContext).pop();
                      return true;
                    },
                    child: RetainedHistorySheet(
                      lease: _lease,
                      source: history,
                      title: label,
                      description: source,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.history),
              label: const Text('Xem lịch sử'),
            ),
        ],
      ),
    );
  }
}
