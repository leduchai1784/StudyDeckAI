import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../ai_tutor/screens/ai_tutor_chat_screen.dart';
import '../../ai_tutor/services/ai_gateway.dart';
import '../../skills/reading/screens/reading_local_qa_screen.dart';
import 'ipa_pilot_screen.dart';

typedef PilotAccessCheck = Future<bool> Function();

Future<bool> _hasPilotAccess(UserLease lease, PilotAccessCheck check) async {
  if (lease.owner == null || !lease.isCurrent) return false;
  try {
    return await check() && lease.isCurrent;
  } catch (_) {
    return false;
  }
}

class ReleasePilotShortcut extends StatefulWidget {
  const ReleasePilotShortcut({super.key})
      : scope = null,
        checkAccess = AiGateway.mayUseTutorRag;

  @visibleForTesting
  const ReleasePilotShortcut.forTesting({
    super.key,
    required this.scope,
    required this.checkAccess,
  });

  final UserScope? scope;
  final PilotAccessCheck checkAccess;

  @override
  State<ReleasePilotShortcut> createState() => _ReleasePilotShortcutState();
}

class _ReleasePilotShortcutState extends State<ReleasePilotShortcut> {
  late final UserScope _scope = widget.scope ?? UserScope.instance;
  UserLease? _approved;
  int _revision = 0;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _scope.addListener(_refresh);
    _refresh();
  }

  void _refresh() {
    final revision = ++_revision;
    final lease = _scope.capture();
    if (_approved != null && !_approved!.isCurrent) {
      setState(() => _approved = null);
    }
    unawaited(_update(lease, revision));
  }

  Future<void> _update(UserLease lease, int revision) async {
    final approved = await _hasPilotAccess(lease, widget.checkAccess);
    if (!mounted || _revision != revision) return;
    setState(() => _approved = approved ? lease : null);
  }

  @override
  void dispose() {
    _scope.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _open(UserLease lease) async {
    if (_opening) return;
    setState(() => _opening = true);
    final allowed = await _hasPilotAccess(lease, widget.checkAccess);
    if (!mounted) return;
    setState(() {
      _opening = false;
      if (!allowed) _approved = null;
    });
    if (!allowed) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _PilotOwnerGuard(
          lease: lease,
          builder: (_) => _ReleasePilotHub(
            lease: lease,
            checkAccess: widget.checkAccess,
          ),
        ),
      ),
    );
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final lease = _approved;
    if (lease == null || !lease.isCurrent) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s12),
      child: OutlinedButton.icon(
        onPressed: _opening ? null : () => _open(lease),
        icon: const Icon(Icons.science_outlined),
        label: const Text('Kiểm thử tính năng'),
      ),
    );
  }
}

class _PilotOwnerGuard extends StatelessWidget {
  const _PilotOwnerGuard({required this.lease, required this.builder});
  final UserLease lease;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: lease.scope,
        builder: (context, _) => lease.isCurrent
            ? builder(context)
            : Scaffold(
                appBar: AppBar(),
                body: const Center(child: Text('Phiên kiểm thử đã kết thúc.')),
              ),
      );
}

class _ReleasePilotHub extends StatefulWidget {
  const _ReleasePilotHub({required this.lease, required this.checkAccess});
  final UserLease lease;
  final PilotAccessCheck checkAccess;

  @override
  State<_ReleasePilotHub> createState() => _ReleasePilotHubState();
}

class _ReleasePilotHubState extends State<_ReleasePilotHub> {
  bool _opening = false;

  Future<void> _open(WidgetBuilder builder) async {
    if (_opening) return;
    setState(() => _opening = true);
    final allowed = await _hasPilotAccess(widget.lease, widget.checkAccess);
    if (!mounted) return;
    setState(() => _opening = false);
    if (!allowed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Quyền kiểm thử hiện không khả dụng.')),
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _PilotOwnerGuard(lease: widget.lease, builder: builder),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Kiểm thử tính năng')),
        body: ListView(
          padding: const EdgeInsets.all(AppSpace.s16),
          children: [
            Text(
              'Chỉ dành cho tài khoản được cấp quyền. Reading và IPA dùng dữ liệu thử, không tính vào tiến độ.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpace.s12),
            _row(Icons.menu_book_outlined, 'Reading: làm bài và xem điểm',
                'Bài luyện mẫu, có chấm đáp án.', (_) => const ReadingLocalQaScreen()),
            _row(Icons.hearing_outlined, 'IPA: kiểm tra gợi ý ôn',
                'Kiểm trường hợp có và không có gợi ý.',
                (_) => IpaPilotScreen(lease: widget.lease)),
            _row(Icons.library_books_outlined, 'AI Tutor: hỏi theo học liệu',
                'Gửi câu hỏi rồi mở trích đoạn nguồn.', (_) => const AiTutorChatScreen()),
          ],
        ),
      );

  Widget _row(IconData icon, String title, String detail, WidgetBuilder builder) =>
      Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(detail),
          trailing: const Icon(Icons.chevron_right),
          enabled: !_opening,
          onTap: _opening ? null : () => _open(builder),
        ),
      );
}
