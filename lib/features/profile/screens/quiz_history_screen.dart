import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/user_deck_progress.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/learning_ui.dart';

class QuizHistoryScreen extends StatefulWidget {
  const QuizHistoryScreen(
      {super.key, this.sessionId, this.deckId, this.launchLease});
  final String? sessionId, deckId;
  final UserLease? launchLease;
  @override
  State<QuizHistoryScreen> createState() => _QuizHistoryScreenState();
}

class _QuizHistoryScreenState extends State<QuizHistoryScreen> {
  // A pushed route can mount after the active account changes. Keep the
  // originating generation rather than adopting the new owner's receipt.
  late final _lease = widget.launchLease ?? UserScope.instance.capture();
  final _service = FlashcardProgressService();
  List<QuizSession> _sessions = const [];
  Map<String, ({String? name, bool removed})> _privateLabels = const {};
  bool _loading = true, _error = false;
  bool _fetching = false, _opening = false;
  int _limit = 30;

  bool get _canRead => _lease.isCurrent && _lease.owner != null;
  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _load();
  }

  void _scopeChanged() {
    if (mounted && !_lease.isCurrent) {
      setState(() {
        _sessions = const [];
        _privateLabels = const {};
      });
    }
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted || !_canRead || _fetching) return;
    _fetching = true;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final sessions = await _service.getAllQuizSessions();
      var labels = <String, ({String? name, bool removed})>{};
      try {
        labels = await _service.getPersonalQuizHistoryLabels(
            sessions.map((session) => session.deckId).toSet());
      } catch (_) {
        // Unavailable display metadata must not hide valid score receipts.
      }
      if (mounted && _lease.isCurrent) {
        setState(() {
          _sessions = sessions;
          _privateLabels = labels;
        });
      }
    } catch (_) {
      if (mounted && _lease.isCurrent) setState(() => _error = true);
    } finally {
      _fetching = false;
      if (mounted && _canRead) setState(() => _loading = false);
    }
  }

  Future<void> _openSession(QuizSession session) async {
    if (!_canRead || _opening || _fetching) return;
    setState(() => _opening = true);
    try {
      await context.push(
          '/profile/history/${Uri.encodeComponent(session.deckId)}/${Uri.encodeComponent(session.id)}',
          extra: {'launchLease': _lease});
      if (mounted && _canRead) await _load();
    } finally {
      if (mounted && _canRead) setState(() => _opening = false);
    }
  }

  String _quizTitle(QuizSession session) {
    final label = _privateLabels[session.deckId];
    if (label?.removed == true) return 'Quiz · Bộ thẻ đã bỏ';
    final name = label?.name;
    if (name != null) return 'Quiz · $name';
    if (FlashcardProgressService.isPersonalQuizDeckId(session.deckId)) {
      return 'Quiz · Chưa xác minh tên bộ thẻ';
    }
    return 'Quiz ${session.deckId}';
  }

  String _date(DateTime date) =>
      date.toLocal().toIso8601String().split('T').first;
  @override
  Widget build(BuildContext context) {
    final detail = widget.sessionId != null;
    final sessions = _canRead ? _sessions : <QuizSession>[];
    final selected = sessions
        .where((s) => s.id == widget.sessionId && s.deckId == widget.deckId)
        .firstOrNull;
    final type = Theme.of(context).textTheme;
    return LearningPage(
        title: detail ? 'Chi tiết Quiz' : 'Lịch sử Quiz',
        showBackButton: true,
        onRefresh: _canRead && !_opening ? _load : null,
        actions: [
          if (_canRead)
            IconButton(
              tooltip: 'Tải lại lịch sử Quiz',
              onPressed: _loading || _opening ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
        children: [
          if (!_lease.isCurrent)
            const LearningStatePanel(
                kind: LearningStateKind.sessionExpired,
                title: 'Phiên đăng nhập đã thay đổi',
                message:
                    'Mở lại lịch sử Quiz từ Cá nhân để xem dữ liệu của tài khoản hiện tại.')
          else if (_lease.owner == null)
            const LearningStatePanel(
                kind: LearningStateKind.unauthorized,
                message:
                    'Đăng nhập để xem kết quả Quiz đã lưu của tài khoản trên thiết bị.')
          else if (_loading)
            const LearningStatePanel(kind: LearningStateKind.loading)
          else if (_error)
            LearningStatePanel(
                kind: LearningStateKind.error,
                message:
                    'Chưa đọc được lịch sử. Bản lưu của bạn không bị thay đổi.',
                onRetry: _load)
          else if (detail && selected == null) ...[
            const LearningStatePanel(
                kind: LearningStateKind.empty,
                title: 'Không tìm thấy kết quả',
                message:
                    'Kết quả không còn trong lịch sử của tài khoản này trên thiết bị.'),
            OutlinedButton(
                onPressed: () {
                  if (_canRead) {
                    context.go('/profile/history',
                        extra: {'launchLease': _lease});
                  }
                },
                child: const Text('Xem lịch sử Quiz')),
          ] else if (detail) ...[
            LearningPageHeader(
                title: _quizTitle(selected!),
                description: _date(selected.completedAt)),
            const SizedBox(height: AppSpace.s24),
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(AppSpace.s24),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '${selected.correctAnswers}/${selected.totalQuestions} câu đúng',
                              style: type.headlineSmall),
                          const SizedBox(height: AppSpace.s12),
                          Text(
                              'Điểm Quiz đã lưu: ${selected.score.toStringAsFixed(1)}/100',
                              style: type.bodyLarge),
                          const SizedBox(height: AppSpace.s12),
                          const Text(
                              'Kết quả luyện tập trên thiết bị, không phải điểm IELTS hay đánh giá trình độ chính thức.'),
                        ]))),
            const SizedBox(height: AppSpace.s16),
            const Text(
                'Lần luyện này chỉ lưu tổng kết. Chưa có bản lưu từng câu trả lời để xem lại.'),
          ] else ...[
            const LearningPageHeader(
                title: 'Những lần luyện đã lưu',
                description:
                    'Quiz từ các bộ thẻ của tài khoản này trên thiết bị. Mới nhất hiển thị trước.'),
            const SizedBox(height: AppSpace.s16),
            if (sessions.isEmpty)
              const LearningStatePanel(
                  kind: LearningStateKind.empty,
                  title: 'Chưa có kết quả Quiz',
                  message:
                      'Hoàn thành một lượt Quiz trong bộ thẻ để lưu kết quả.'),
            if (sessions.isEmpty)
              OutlinedButton(
                  onPressed: () {
                    if (_canRead) context.go('/learning/vocabulary');
                  },
                  child: const Text('Mở thư viện từ vựng')),
            for (final session in sessions.take(_limit))
              Card(
                  child: ListTile(
                      title: Text(_quizTitle(session)),
                      subtitle: Text(
                          '${_date(session.completedAt)} · ${session.correctAnswers}/${session.totalQuestions} câu đúng'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _opening ? null : () => _openSession(session))),
            if (sessions.length > _limit)
              OutlinedButton(
                  onPressed: () {
                    if (_canRead) setState(() => _limit += 30);
                  },
                  child: const Text('Xem thêm kết quả')),
          ],
        ]);
  }
}
