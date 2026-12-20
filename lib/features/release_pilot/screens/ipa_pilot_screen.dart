import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../services/ipa_progress_service.dart';
import '../../../services/ipa_review_recommendation.dart';
import '../../../services/listening_service.dart';
import '../../../shared/widgets/foundation_buttons.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../skills/listening/models/dictation_model.dart';
import '../../skills/listening/models/ipa_practice_attempt.dart';

typedef IpaPilotAttemptsLoader = Future<List<IpaPracticeAttempt>> Function(
    UserLease lease);
typedef IpaPilotApprovedPairLoader = Future<IpaMinimalPairCategory?> Function(
    String pairId);

/// Internal QA surface: mount only after the production pilot confirms access.
class IpaPilotScreen extends StatefulWidget {
  const IpaPilotScreen({
    super.key,
    required this.lease,
    this.loadAttempts,
    this.loadApprovedPair,
  });

  final UserLease lease;
  final IpaPilotAttemptsLoader? loadAttempts;
  final IpaPilotApprovedPairLoader? loadApprovedPair;

  @override
  State<IpaPilotScreen> createState() => _IpaPilotScreenState();
}

class _IpaPilotScreenState extends State<IpaPilotScreen> {
  static const _maxPairs = 5;
  var _waiting = false;
  String? _fromHistory, _fromExample;

  bool get _mayShow =>
      widget.lease.owner != null && widget.lease.isCurrent;

  @override
  void initState() {
    super.initState();
    widget.lease.scope.addListener(_scopeChanged);
  }

  @override
  void didUpdateWidget(covariant IpaPilotScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.lease, widget.lease)) {
      oldWidget.lease.scope.removeListener(_scopeChanged);
      widget.lease.scope.addListener(_scopeChanged);
      _clear();
    }
  }

  void _scopeChanged() {
    if (mounted && !_mayShow) setState(_clear);
  }

  void _clear() {
    _waiting = false;
    _fromHistory = null;
    _fromExample = null;
  }

  @override
  void dispose() {
    widget.lease.scope.removeListener(_scopeChanged);
    super.dispose();
  }

  bool _stillOwns(UserLease lease) =>
      mounted && identical(widget.lease, lease) && _mayShow;

  static Future<List<IpaPracticeAttempt>> _localAttempts(UserLease lease) async {
    lease.validate(writing: true);
    final progress = IpaProgressService(scope: lease.scope);
    try {
      // Local history is evidence; the pilot does not synchronize it.
      await progress.load(synchronize: false);
      lease.validate(writing: true);
      if (progress.localError != null) {
        throw StateError('Local IPA history is unavailable');
      }
      return progress.attempts;
    } finally {
      progress.dispose();
    }
  }

  Future<void> _checkHistory() async {
    if (!_mayShow || _waiting) return;
    final lease = widget.lease;
    setState(() {
      _waiting = true;
      _fromHistory = null;
    });
    String message;
    try {
      final attempts =
          await (widget.loadAttempts ?? _localAttempts).call(lease);
      if (!_stillOwns(lease)) return;
      final now = DateTime.now().toUtc();
      final oldest = now.subtract(const Duration(days: 14));
      final recent = attempts.where((a) {
        final completedAt = a.completedAt;
        return a.parentId == null &&
            completedAt != null &&
            !completedAt.isBefore(a.startedAt) &&
            !completedAt.isBefore(oldest) &&
            !completedAt.isAfter(now);
      }).toList()
        ..sort((a, b) {
          final time = b.completedAt!.compareTo(a.completedAt!);
          return time == 0 ? a.id.compareTo(b.id) : time;
        });

      if (recent.isEmpty) {
        message = 'Thiết bị này chưa có lượt IPA gốc hoàn tất trong 14 ngày.';
      } else {
        final ids = recent.map((a) => a.categoryId).toSet().take(_maxPairs);
        final load = widget.loadApprovedPair ??
            ListeningService.effective.fetchApprovedIpaReviewPair;
        final pairs = await Future.wait(ids.map((id) async {
          final pair = await load(id).timeout(const Duration(seconds: 8));
          return pair?.id == id ? pair : null;
        }));
        if (!_stillOwns(lease)) return;
        final recommendation = selectIpaReviewPair(
          lease: lease,
          ownerAttempts: attempts,
          publishedPairs: pairs.whereType<IpaMinimalPairCategory>(),
          now: now,
        );
        message = recommendation == null
            ? 'Không có gợi ý từ dữ liệu kiểm được: chưa xác minh được cặp đã duyệt phù hợp hoặc lượt mới nhất đã đúng.'
            : 'Gợi ý từ dữ liệu thật: ${recommendation.soundPairTitle}. Lượt gốc mới nhất của cặp này còn câu sai.';
      }
    } catch (_) {
      message = 'Chưa kiểm tra được dữ liệu IPA. Vui lòng thử lại.';
    }
    if (!_stillOwns(lease)) return;
    setState(() {
      _fromHistory = message;
      _waiting = false;
    });
  }

  void _runExample({required bool latestCorrect}) {
    if (!_mayShow) return;
    const pair = IpaMinimalPairCategory(
      id: 'ipa-pilot-example',
      soundPairTitle: '/b/ – /p/',
      wordPairLabel: 'bat / pat',
      description: 'Dữ liệu giả lập',
      questions: [
        IpaQuestion(
          id: 'example-item',
          wordA: 'bat',
          ipaA: '/bæt/',
          wordB: 'pat',
          ipaB: '/pæt/',
          targetWord: 'bat',
        ),
      ],
    );
    final now = DateTime.now().toUtc();
    IpaPracticeAttempt example(String id, String answer, int minutesAgo) {
      final completedAt = now.subtract(Duration(minutes: minutesAgo));
      return IpaPracticeAttempt(
        id: id,
        categoryId: pair.id,
        questionIds: const ['example-item'],
        answers: {'example-item': answer},
        targetWords: const {'example-item': 'bat'},
        cursor: 0,
        startedAt: completedAt.subtract(const Duration(minutes: 1)),
        completedAt: completedAt,
      );
    }

    final result = selectIpaReviewPair(
      lease: widget.lease,
      ownerAttempts: [
        example('earlier-example', 'pat', 3),
        example('latest-example', latestCorrect ? 'bat' : 'pat', 1),
      ],
      publishedPairs: const [pair],
      now: now,
    );
    setState(() {
      _fromExample = result == null
          ? 'Giả lập: Không gợi ý cặp âm vì lượt gần nhất đã đúng.'
          : 'Giả lập: Gợi ý ${result.soundPairTitle} vì lượt gần nhất còn sai.';
    });
  }

  @override
  Widget build(BuildContext context) => LearningPage(
        title: 'Kiểm thử gợi ý IPA',
        showBackButton: true,
        children: [
          if (!_mayShow)
            const Text('Phiên kiểm thử này không còn hiệu lực.')
          else ...[
            const LearningPageHeader(
              title: 'Gợi ý luyện lại IPA',
              description:
                  'Chỉ kiểm thử cách gợi ý. Không đổi Trang chủ, không lưu kết quả, không tính điểm IELTS.',
            ),
            const LearningSection(
              'Dữ liệu thật trên thiết bị',
              description:
                  'Đọc lịch sử trên máy này, kiểm tối đa 5 cặp từ các lượt gốc hoàn tất trong 14 ngày. Chỉ dùng học liệu đã duyệt.',
            ),
            SecondaryButton(
              label: 'Kiểm tra dữ liệu thật',
              loading: _waiting,
              onPressed: _waiting ? null : _checkHistory,
            ),
            if (_fromHistory case final message?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s12),
                child: Semantics(liveRegion: true, child: Text(message)),
              ),
            const LearningSection(
              'Dữ liệu giả lập',
              description:
                  'Hai tình huống mẫu, không phải lịch sử của bạn. Không phát âm thanh hay mở bài luyện.',
            ),
            Wrap(
              spacing: AppSpace.s8,
              runSpacing: AppSpace.s8,
              children: [
                SecondaryButton(
                  label: 'Lượt gần nhất sai',
                  onPressed: () => _runExample(latestCorrect: false),
                ),
                SecondaryButton(
                  label: 'Lượt gần nhất đúng',
                  onPressed: () => _runExample(latestCorrect: true),
                ),
              ],
            ),
            if (_fromExample case final message?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s12),
                child: Semantics(liveRegion: true, child: Text(message)),
              ),
          ],
        ],
      );
}
