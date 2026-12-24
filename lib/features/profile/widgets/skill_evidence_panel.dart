import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/network/supabase_service.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/user_deck_progress.dart';
import '../../../services/skill_evidence_service.dart';
import '../../../services/grammar_score_repository.dart';
import '../../../services/ipa_progress_service.dart';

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
        _loading = false;
      });
    }
  }

  Future<void> _load() async {
    if (!_lease.isCurrent || _lease.owner == null || _loading) return;
    final version = ++_version;
    setState(() {
      _loading = true;
      _reading = _listening = _grammar = _ipa = null;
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
    final vocab = PracticeEvidence.vocabulary(widget.history,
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
            _row(context, 'Từ vựng', vocab, 'Quiz đã lưu trên máy', cloud: false),
            const Divider(),
            _row(context, 'Đọc', _reading, 'Bài chấm bởi máy chủ', cloud: true),
            const Divider(),
            _row(context, 'Nghe', _listening, 'Bài chấm bởi máy chủ', cloud: true),
            const Divider(),
            _row(context, 'Phân biệt âm IPA', _ipa,
                'Lượt nghe phân biệt âm gốc đã lưu trên máy, không phải điểm Nói'),
            const Divider(),
            _row(context, 'Nói', const PracticeEvidence(), 'Chưa có nguồn điểm kỹ năng này'),
            const Divider(),
            _row(context, 'Viết', const PracticeEvidence(), 'Chưa có nguồn điểm kỹ năng này'),
            const Divider(),
            _row(context, 'Ngữ pháp', _grammar,
                'Lượt chấm máy chủ đã lưu trên máy'),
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
      String source, {bool cloud = false}) {
    final text = Theme.of(context).textTheme;
    final String summary;
    if (evidence?.unavailable == true) {
      summary = 'Chưa tải được kết quả';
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
          Text(coverage, style: text.bodySmall),
          if (evidence?.correct != null)
            Text(source, style: text.bodySmall),
        ],
      ),
    );
  }
}
