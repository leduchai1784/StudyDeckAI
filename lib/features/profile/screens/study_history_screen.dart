import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../services/study_activity_days_service.dart';
import '../../../shared/widgets/learning_ui.dart';

/// Read-only list of the same local activity-day evidence as the calendar.
/// A day does not establish which lesson was completed or a score.
class StudyHistoryScreen extends StatefulWidget {
  const StudyHistoryScreen({super.key, this.launchLease});

  final UserLease? launchLease;

  @override
  State<StudyHistoryScreen> createState() => _StudyHistoryScreenState();
}

class _StudyHistoryScreenState extends State<StudyHistoryScreen> {
  late final _lease = widget.launchLease ?? UserScope.instance.capture();
  late final _activityDays = StudyActivityDaysService();
  List<String> _dates = const [];
  bool _loading = true, _error = false, _fetching = false;
  int _version = 0, _limit = 30;

  bool get _canRead => _lease.isCurrent && _lease.owner != null;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _load();
  }

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    ++_version;
    setState(() {
      _dates = const [];
      _loading = false;
      _error = false;
    });
  }

  @override
  void dispose() {
    ++_version;
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted || !_canRead || _fetching) return;
    _fetching = true;
    final version = ++_version;
    setState(() {
      _loading = true;
      _error = false;
      _dates = const [];
      _limit = 30;
    });
    bool current() => mounted && _canRead && version == _version;
    try {
      final snapshot = await _activityDays.load();
      final dates = snapshot.days.toList()..sort((a, b) => b.compareTo(a));
      if (current()) setState(() => _dates = List.unmodifiable(dates));
    } catch (_) {
      if (current()) setState(() => _error = true);
    } finally {
      _fetching = false;
      if (current()) setState(() => _loading = false);
    }
  }

  // Strict YYYY-MM-DD validation happened before publication. Format a civil
  // date directly without converting it through UTC or inferring a time.
  String _displayDate(String day) =>
      '${day.substring(8, 10)}/${day.substring(5, 7)}/${day.substring(0, 4)}';

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return LearningPage(
      title: 'Lịch sử ngày học',
      showBackButton: true,
      onRefresh: _canRead ? _load : null,
      actions: [
        if (_canRead)
          IconButton(
            tooltip: 'Tải lại lịch sử ngày học',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
      ],
      children: [
        if (!_lease.isCurrent)
          const LearningStatePanel(
            kind: LearningStateKind.sessionExpired,
            title: 'Phiên đăng nhập đã thay đổi',
            message:
                'Mở lại lịch sử ngày học từ Cá nhân để xem dữ liệu tài khoản hiện tại.',
          )
        else if (_lease.owner == null)
          const LearningStatePanel(
            kind: LearningStateKind.unauthorized,
            message: 'Đăng nhập để xem ngày học đã lưu của tài khoản này.',
          )
        else if (_loading)
          const LearningStatePanel(kind: LearningStateKind.loading)
        else if (_error)
          LearningStatePanel(
            kind: LearningStateKind.error,
            title: 'Chưa đọc được lịch sử ngày học',
            message: 'Dữ liệu đã lưu được giữ nguyên. Vui lòng thử lại.',
            onRetry: _load,
          )
        else ...[
          const LearningPageHeader(
            title: 'Ngày học đã lưu',
            description:
                'Chỉ ghi nhận ngày có hoạt động học trên thiết bị này. Chưa có thống kê bài hoặc điểm theo từng ngày.',
          ),
          const SizedBox(height: AppSpace.s16),
          if (_dates.isEmpty)
            const LearningStatePanel(
              kind: LearningStateKind.empty,
              title: 'Chưa có ngày học đã lưu',
              message:
                  'Những ngày có hoạt động học được ghi nhận sẽ xuất hiện tại đây.',
            )
          else ...[
            Text('${_dates.length} ngày đã lưu', style: type.titleMedium),
            const SizedBox(height: AppSpace.s12),
            for (final day in _dates.take(_limit))
              Card(
                child: ListTile(
                  key: ValueKey('study-history-$day'),
                  leading: Icon(Icons.local_fire_department_outlined,
                      color: LearningArea.grammar.foregroundFor(context)),
                  title: Text(_displayDate(day), style: type.titleMedium),
                  subtitle: const Text('Đã ghi nhận hoạt động học'),
                ),
              ),
            if (_dates.length > _limit)
              OutlinedButton(
                onPressed: () {
                  if (_canRead) setState(() => _limit += 30);
                },
                child: const Text('Xem thêm ngày'),
              ),
          ],
        ],
      ],
    );
  }
}
