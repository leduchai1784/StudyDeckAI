import 'package:flutter/material.dart';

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
          () => MaterialProgressRepository()
              .loadRoadmapProgress(currentIpaCoverage: true);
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
          const Text(
            'Theo dõi nội dung đã học được ghi nhận. Không phải điểm IELTS hay trình độ CEFR.',
          ),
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
          ]),
          if (data.sections.values.any(
              (progress) => progress.state == RoadmapProgressState.readFailed))
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
            ),
          const SizedBox(height: 24),
          const Text(
            'Chỉ hiện phần trăm khi xác định được tổng học liệu tương ứng. Dữ liệu theo dõi trên thiết bị này có thể chưa đầy đủ.',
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
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < rows.length; index++) ...[
                if (index > 0) const Divider(height: 24),
                rows[index],
              ],
            ],
          ),
        ),
      );
}

class _ProgressRow extends StatelessWidget {
  const _ProgressRow(this.label, this.icon, this.area, this.progress,
      {this.unitLabel});

  final String label;
  final IconData icon;
  final LearningArea area;
  final RoadmapSectionProgress progress;
  final String? unitLabel;

  String get _unit => unitLabel ?? switch (progress.unit) {
        RoadmapProgressUnit.deckCards => 'thẻ đã học',
        RoadmapProgressUnit.lessons => 'bài đã hoàn thành',
        RoadmapProgressUnit.submittedTests => 'bài đã nộp',
        RoadmapProgressUnit.sentences => 'câu hoàn thành',
        RoadmapProgressUnit.soundPairs => progress.total == null
            ? 'cặp âm từng hoàn thành trong lượt còn lưu'
            : 'cặp âm hoàn thành',
        null => '',
      };

  String get _description => switch (progress.state) {
        RoadmapProgressState.measured =>
          '${progress.completed}/${progress.total} $_unit',
        RoadmapProgressState.countOnly =>
          '${progress.completed} $_unit · Chưa xác định tổng',
        RoadmapProgressState.notTracked => 'Chưa theo dõi tiến độ tổng',
        RoadmapProgressState.readFailed => 'Chưa đọc được dữ liệu',
      };

  @override
  Widget build(BuildContext context) {
    final fraction = progress.fraction;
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
            const SizedBox(width: 12),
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
        if (fraction != null) ...[
          const SizedBox(height: 10),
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
