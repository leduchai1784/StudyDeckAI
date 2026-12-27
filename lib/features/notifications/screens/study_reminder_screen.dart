import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../shared/widgets/foundation_buttons.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../services/study_reminder_service.dart';

class StudyReminderScreen extends StatefulWidget {
  const StudyReminderScreen({super.key, this.service});

  final StudyReminderService? service;

  @override
  State<StudyReminderScreen> createState() => _StudyReminderScreenState();
}

class _StudyReminderScreenState extends State<StudyReminderScreen>
    with WidgetsBindingObserver {
  late final StudyReminderService _service;
  late final UserLease _lease;
  StudyReminderStatus? _status;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  int _hour = 19;
  int _minute = 0;

  bool get _current => _lease.isCurrent && _lease.owner != null;
  int get _chosen => _hour * 60 + _minute;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? StudyReminderService.instance;
    _lease = _service.scope.capture();
    _service.scope.addListener(_scopeChanged);
    WidgetsBinding.instance.addObserver(this);
    if (_service.supported && _current) _load();
  }

  void _scopeChanged() {
    if (!mounted || _current) return;
    setState(() {
      _status = null;
      _error = null;
      _hour = 19;
      _minute = 0;
      _loading = false;
      _saving = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _service.supported &&
        _current &&
        !_saving &&
        !_loading) {
      _load(keepDraft: true);
    }
  }

  Future<void> _load({bool keepDraft = false}) async {
    if (!_current || _loading || _saving) return;
    final oldStatus = _status;
    final hadDraft = oldStatus != null && oldStatus.minuteOfDay != _chosen;
    setState(() {
      _loading = true;
      _status = null;
      _error = null;
    });
    try {
      final result = await _service.status(_lease);
      if (!mounted || !_current) return;
      setState(() {
        _status = result;
        final minute = result.minuteOfDay;
        if (minute != null && (!keepDraft || !hadDraft)) {
          _hour = minute ~/ 60;
          _minute = minute % 60;
        }
      });
    } catch (_) {
      if (mounted && _current) {
        setState(() => _error = 'Chưa thể kiểm tra nhắc nhở trên thiết bị.');
      }
    } finally {
      if (mounted && _current) setState(() => _loading = false);
    }
  }

  Future<void> _save({required bool enable}) async {
    if (!_current || _saving || _loading || _status == null) return;
    final minute = _chosen;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = enable
          ? await _service.enableAt(_lease, minute)
          : await _service.disable(_lease);
      if (!mounted || !_current) return;
      setState(() {
        _status = result;
        if (enable && !result.enabled) {
          _error = 'Chưa bật được nhắc nhở. Kiểm tra quyền thông báo '
              'trong Cài đặt Android rồi thử lại.';
        }
      });
    } catch (_) {
      if (mounted && _current) {
        // A failed platform operation can have canceled a prior alarm.
        // Never maintain a potentially stale "enabled" badge; re-read.
        setState(() {
          _status = null;
          _error = 'Chưa thể xác nhận thay đổi. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted && _current) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _service.scope.removeListener(_scopeChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String _two(int value) => value.toString().padLeft(2, '0');

  Widget _valuePicker({
    required String label,
    required int value,
    required int count,
    required ValueChanged<int> onChanged,
  }) =>
      InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            key: ValueKey(label),
            value: value,
            isExpanded: true,
            items: [
              for (var i = 0; i < count; i++)
                DropdownMenuItem<int>(value: i, child: Text(_two(i))),
            ],
            onChanged: _saving
                ? null
                : (next) {
                    if (next != null && _current) onChanged(next);
                  },
          ),
        ),
      );

  List<Widget> _controls(BuildContext context, StudyReminderStatus status) {
    final saved = status.minuteOfDay;
    final canSave = !_saving && (!status.enabled || saved != _chosen);
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  status.enabled && saved != null
                      ? 'Đã đặt · ${_two(saved ~/ 60)}:${_two(saved % 60)}'
                      : 'Đang tắt',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (!status.permissionGranted) ...[
                const SizedBox(height: AppSpace.s8),
                const Text('Android chưa cho phép thông báo. '
                    'Quyền chỉ được hỏi khi bạn chọn bật nhắc nhở.'),
              ],
            ],
          ),
        ),
      ),
      const LearningSection('Giờ nhắc mỗi ngày'),
      Row(
        children: [
          Expanded(
            child: _valuePicker(
              label: 'Giờ',
              value: _hour,
              count: 24,
              onChanged: (value) => setState(() => _hour = value),
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: _valuePicker(
              label: 'Phút',
              value: _minute,
              count: 60,
              onChanged: (value) => setState(() => _minute = value),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpace.s16),
      if (_error != null) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            _error!,
            style: TextStyle(color: AppColors.of(context).error),
          ),
        ),
        const SizedBox(height: AppSpace.s12),
      ],
      PrimaryButton(
        label: status.enabled ? 'Lưu giờ nhắc' : 'Bật nhắc nhở',
        onPressed: canSave ? () => _save(enable: true) : null,
      ),
      if (status.enabled) ...[
        const SizedBox(height: AppSpace.s8),
        OutlinedButton(
          onPressed: _saving ? null : () => _save(enable: false),
          child: const Text('Tắt nhắc nhở'),
        ),
      ],
      if (_saving)
        const Padding(
          padding: EdgeInsets.only(top: AppSpace.s8),
          child: LinearProgressIndicator(),
        ),
      const SizedBox(height: AppSpace.s12),
      const Text(
        'Android có thể gửi muộn do tiết kiệm pin hoặc hạn chế nền. '
        'Nhắc nhở chỉ lưu trên thiết bị và dừng khi đổi hoặc đăng xuất tài khoản.',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    final status = current ? _status : null;
    return LearningPage(
      title: 'Nhắc nhở học tập',
      showBackButton: true,
      children: [
        const LearningPageHeader(
          title: 'Học đều mỗi ngày',
          description: 'Chọn giờ để nhận một thông báo nhắc học mỗi ngày. '
              'Không tự bật thông báo khi mở màn này.',
        ),
        const SizedBox(height: AppSpace.s16),
        if (!_service.supported)
          const LearningStatePanel(
            kind: LearningStateKind.unavailable,
            title: 'Chỉ hỗ trợ trên Android',
            message: 'Bản Web và các nền tảng khác chưa có nhắc nhở nền. '
                'Bạn có thể tiếp tục học bình thường.',
          )
        else if (!current)
          const LearningStatePanel(
            kind: LearningStateKind.unauthorized,
            title: 'Cần đăng nhập lại',
            message: 'Đăng nhập để đặt nhắc nhở cho tài khoản đang dùng.',
          )
        else if (_loading)
          const LearningStatePanel(kind: LearningStateKind.loading)
        else if (status == null)
          LearningStatePanel(
            kind: LearningStateKind.error,
            title: 'Chưa xác nhận được nhắc nhở',
            message: _error,
            onRetry: _load,
          )
        else
          ..._controls(context, status),
      ],
    );
  }
}
