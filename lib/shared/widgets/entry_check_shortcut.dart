import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../features/placement_test/domain/entry_check.dart';
import '../../services/entry_check_service.dart';
import 'stitch_bento_card.dart';

/// Optional, account-scoped self-check. Its failures never block the learning hub.
class EntryCheckShortcut extends StatefulWidget {
  const EntryCheckShortcut({super.key, this.load, this.onReturned});
  final Future<EntryCheckState?> Function()? load;
  final Future<void> Function()? onReturned;
  @override
  State<EntryCheckShortcut> createState() => _EntryCheckShortcutState();
}

class _EntryCheckShortcutState extends State<EntryCheckShortcut> {
  EntryCheckState? _state;
  bool _failed = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final value = await (widget.load?.call() ?? EntryCheckService().load());
      if (mounted) {
        setState(() {
          _state = value;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final started = _state?.formId != null && _state?.isComplete != true;
    final colors = AppColors.of(context);
    return StitchBentoCard(
      margin: EdgeInsets.zero,
      icon: Icons.fact_check_outlined,
      title: _failed
          ? 'Chưa tải được bài kiểm tra'
          : _state?.isComplete == true
              ? 'Xem kết quả bài kiểm tra'
              : started
                  ? 'Tiếp tục bài kiểm tra'
                  : 'Làm bài kiểm tra đầu vào',
      description: _failed
          ? 'Thử lại khi bạn sẵn sàng; bạn vẫn có thể học bình thường.'
          : 'Không bắt buộc. Kết quả chỉ gợi ý điểm bắt đầu, không quy thành CEFR hay IELTS.',
      iconBackgroundColor: colors.primaryContainer,
      iconColor: colors.primary,
      showArrow: true,
      onTap: () async {
        if (_failed) {
          await _load();
          return;
        }
        await context.push('/entry-check');
        if (!mounted) return;
        await _load();
        await widget.onReturned?.call();
      },
    );
  }
}
