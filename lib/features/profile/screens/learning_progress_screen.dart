import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/roadmap_section_progress.dart';
import '../../../services/material_progress_repository.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/material_progress_widgets.dart';

/// Activity coverage, not a score report or a proficiency estimate.
class LearningProgressScreen extends StatefulWidget {
  const LearningProgressScreen({super.key, this.loadProgress});

  final Future<RoadmapProgressSnapshot> Function()? loadProgress;

  @override
  State<LearningProgressScreen> createState() => _LearningProgressScreenState();
}

class _LearningProgressScreenState extends State<LearningProgressScreen> {
  final _lease = UserScope.instance.capture();
  RoadmapProgressSnapshot? _snapshot;
  bool _loading = false;
  bool _failed = false;

  bool get _authorized => _lease.owner != null && _lease.isCurrent;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _load();
  }

  void _scopeChanged() {
    if (mounted && !_authorized) {
      setState(() {
        _snapshot = null;
        _loading = false;
        _failed = false;
      });
    }
  }

  Future<void> _load() async {
    if (!mounted || !_authorized || _loading) return;
    setState(() {
      _loading = true;
      _failed = false;
      _snapshot = null;
    });
    try {
      final load = widget.loadProgress ??
          MaterialProgressRepository(
                  currentIpaCoverage: true, includeOriginalPractice: true)
              .loadRoadmapProgress;
      final result = await load();
      if (!mounted || !_authorized) return;
      setState(() {
        _snapshot = result;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || !_authorized) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _snapshot;
    return LearningPage(
      title: 'Tiến độ học tập',
      showBackButton: true,
      onRefresh: !_authorized || _loading ? null : _load,
      children: [
        if (!_authorized)
          const LearningStatePanel(kind: LearningStateKind.unauthorized)
        else if (_loading)
          const LearningStatePanel(kind: LearningStateKind.loading)
        else if (_failed || data == null)
          LearningStatePanel(kind: LearningStateKind.error, onRetry: _load)
        else ...[
          const LearningSection('Từ vựng'),
          _ProgressGroup(rows: [
            _ProgressRow('CEFR', Icons.style_outlined,
                LearningArea.vocabulary, data[RoadmapSection.cefr]),
            _ProgressRow('IELTS theo chủ đề', Icons.school_outlined,
                LearningArea.vocabulary, data[RoadmapSection.ielts]),
          ]),
          const LearningSection('4 kỹ năng IELTS'),
          _ProgressGroup(rows: [
            _ProgressRow('Listening', Icons.headphones_outlined,
                LearningArea.listening, data[RoadmapSection.listening]),
            _ProgressRow('Reading', Icons.chrome_reader_mode_outlined,
                LearningArea.reading, data[RoadmapSection.reading]),
            if (data.completion case final completion?) ...[
              _ProgressRow.original('Speaking', Icons.mic_none_outlined,
                  LearningArea.speaking, completion.speaking,
                  unitLabel: 'câu trả lời gốc đã xác nhận trên thiết bị'),
              if (completion.forecast case final forecast?)
                _ProgressRow.original('Speaking Forecast', Icons.mic_none_outlined,
                    LearningArea.speaking, forecast,
                    unitLabel: forecast.state == RoadmapProgressState.countOnly
                        ? 'câu Forecast đã xác nhận trong lịch sử còn lưu'
                        : 'câu Forecast hiện hành đã xác nhận'),
              if (completion.roulette case final roulette?)
                _ProgressRow.original('Speaking Roulette', Icons.shuffle,
                    LearningArea.speaking, roulette,
                    unitLabel: roulette.state == RoadmapProgressState.countOnly
                        ? 'câu Roulette đã xác nhận trong lịch sử còn lưu'
                        : 'câu Roulette hiện hành đã xác nhận'),
            ] else
              _ProgressRow('Speaking', Icons.mic_none_outlined,
                  LearningArea.speaking, data[RoadmapSection.speaking]),
            // The existing Writing counter is for translation sentences, not
            // an IELTS test. Display it separately in supplementary practice.
            const _ProgressRow('Writing', Icons.edit_note_outlined,
                LearningArea.writing, RoadmapSectionProgress.notTracked()),
          ]),
          const LearningSection('Bài bổ trợ'),
          _ProgressGroup(rows: [
            _ProgressRow('Ngữ pháp', Icons.menu_book_outlined,
                LearningArea.grammar, data[RoadmapSection.grammar]),
            _ProgressRow('Chép chính tả', Icons.edit_outlined,
                LearningArea.listening, data[RoadmapSection.dictation],
                unitLabel: 'bài đã kiểm đủ câu trong tối đa 20 lượt còn lưu'),
            _ProgressRow('Phân biệt âm IPA', Icons.record_voice_over_outlined,
                LearningArea.listening, data[RoadmapSection.ipa]),
            _ProgressRow('Luyện dịch câu', Icons.translate_outlined,
                LearningArea.writing, data[RoadmapSection.writing]),
            if (data.completion case final completion?)
              _ProgressRow.original('Shadowing', Icons.record_voice_over_outlined,
                  LearningArea.speaking, completion.shadowing,
                  unitLabel: 'câu Shadowing đã xác nhận trên thiết bị'),
          ]),
          if (data.originalPractice.isNotEmpty ||
              data.authoredDictation != null) ...[
            const LearningSection('Bài tự luyện StudyDeck'),
            _ProgressGroup(rows: [
              _ProgressRow.original('Reading 40 câu', Icons.chrome_reader_mode_outlined,
                  LearningArea.reading,
                  data.originalPractice[OriginalPracticeSection.reading] ??
                      const ProfileCoverageEvidence.notTracked(),
                  unitLabel: 'câu đã trả lời ở lượt đầy đủ nhất còn lưu'),
              _ProgressRow.original('Reading 15 câu', Icons.chrome_reader_mode_outlined,
                  LearningArea.reading,
                  data.originalPractice[OriginalPracticeSection.readingTyped] ??
                      const ProfileCoverageEvidence.notTracked(),
                  unitLabel: 'câu đã trả lời ở lượt đầy đủ nhất còn lưu'),
              _ProgressRow.original('Listening tự luyện', Icons.headphones_outlined,
                  LearningArea.listening,
                  data.originalPractice[OriginalPracticeSection.listening] ??
                      const ProfileCoverageEvidence.notTracked(),
                  unitLabel: 'câu đã trả lời ở lượt đầu mỗi đề'),
              _ProgressRow.original('Ngữ pháp tự luyện', Icons.menu_book_outlined,
                  LearningArea.grammar,
                  data.originalPractice[OriginalPracticeSection.grammar] ??
                      const ProfileCoverageEvidence.notTracked(),
                  unitLabel: 'phần đã làm đủ câu'),
              if (data.authoredDictation case final authored?)
                _ProgressRow.original('Chép chính tả tự luyện', Icons.edit_outlined,
                    LearningArea.listening, authored,
                    unitLabel: 'câu đã kiểm tra ở lượt gần nhất còn lưu mỗi chủ đề',
                    unknownLabel: 'Chưa đủ dữ liệu lượt còn lưu để tính tiến độ',
                    countOnlySuffix: 'Chưa đủ dữ liệu để tính tiến độ'),
              if (data.completion case final completion?) ...[
                _ProgressRow.original('Speaking tự luyện', Icons.mic_none_outlined,
                    LearningArea.speaking, completion.starter,
                    unitLabel: 'câu trả lời StudyDeck đã xác nhận trên thiết bị'),
                _ProgressRow.original('Writing tự luyện', Icons.edit_note_outlined,
                    LearningArea.writing, completion.writing,
                    unitLabel: 'đề đã xác nhận hoàn thành trên thiết bị'),
              ],
            ]),
          ],
          if (data.sections.values.any((progress) =>
                  progress.state == RoadmapProgressState.readFailed) ||
              data.originalPractice.values.any((progress) =>
                  progress.state == RoadmapProgressState.readFailed) ||
              data.authoredDictation?.state == RoadmapProgressState.readFailed ||
              (data.completion?.all.any((progress) =>
                  progress.state == RoadmapProgressState.readFailed) ?? false))
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
            ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () {
              if (_authorized) context.push('/profile/roadmap');
            },
            child: const Text('Lộ trình & học liệu'),
          ),
        ],
      ],
    );
  }
}

class _ProgressGroup extends StatelessWidget {
  const _ProgressGroup({required this.rows});

  final List<_ProgressRow> rows;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < rows.length; index++) ...[
                if (index > 0) const Divider(height: 20),
                rows[index],
              ],
            ],
          ),
        ),
      );
}

class _ProgressRow extends StatelessWidget {
  const _ProgressRow(this.label, this.icon, this.area, this.progress,
      {this.unitLabel}) : assert(progress != null), original = null,
          unknownLabel = null, countOnlySuffix = null;

  const _ProgressRow.original(this.label, this.icon, this.area, this.original,
      {required this.unitLabel, this.unknownLabel, this.countOnlySuffix})
      : assert(original != null), progress = null;

  final String label;
  final IconData icon;
  final LearningArea area;
  final RoadmapSectionProgress? progress;
  final ProfileCoverageEvidence? original;
  final String? unitLabel, unknownLabel, countOnlySuffix;

  RoadmapProgressState get _state => progress?.state ?? original!.state;
  int? get _completed => progress?.completed ?? original?.completed;
  int? get _total => progress?.total ?? original?.total;

  String get _unit => unitLabel ?? switch (progress?.unit) {
        RoadmapProgressUnit.deckCards => 'thẻ đã học',
        RoadmapProgressUnit.lessons => 'bài đã hoàn thành',
        RoadmapProgressUnit.submittedTests => 'bài đã nộp',
        RoadmapProgressUnit.sentences => 'câu hoàn thành',
        RoadmapProgressUnit.soundPairs => _total == null
            ? 'cặp âm từng hoàn thành trong lượt còn lưu'
            : 'cặp âm hoàn thành',
        null => '',
      };

  String get _description => switch (_state) {
        RoadmapProgressState.measured =>
          '$_completed/$_total $_unit',
        RoadmapProgressState.countOnly =>
          '$_completed $_unit · ${countOnlySuffix ?? 'Chưa xác định tổng'}',
        RoadmapProgressState.notTracked => unknownLabel ?? 'Chưa theo dõi tiến độ tổng',
        RoadmapProgressState.readFailed => 'Chưa đọc được dữ liệu',
      };

  @override
  Widget build(BuildContext context) {
    final fraction = progress?.fraction ?? original?.fraction;
    final type = Theme.of(context).textTheme;
    return Column(
      key: ValueKey('learning-progress-$label'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: area.backgroundFor(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: area.foregroundFor(context)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: type.titleMedium),
                  const SizedBox(height: 4),
                  Text(_description, style: type.bodySmall),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (fraction == null)
          // An empty neutral track is deliberately not a zero-valued progress
          // indicator: the current denominator is unknown or unavailable.
          ExcludeSemantics(
            child: Container(
              key: ValueKey('learning-progress-track-$label'),
              height: 6,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          )
        else ...[
          LearningProgressBar(
            value: fraction,
            color: area.foregroundFor(context),
          ),
          const SizedBox(height: 4),
          Text('${(fraction * 100).round()}%',
              style: type.labelMedium, textAlign: TextAlign.end),
        ],
      ],
    );
  }
}
