import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../features/placement_test/domain/entry_check.dart';
import '../../services/entry_check_service.dart';
import 'stitch_bento_card.dart';
import 'learn_hub.dart';

/// Optional, account-scoped self-check. Its failures never block the learning hub.
class EntryCheckShortcut extends StatefulWidget {
  const EntryCheckShortcut({
    super.key,
    this.load,
    this.onReturned,
    this.onOpen,
    this.homeStyle = false,
    this.stacked = false,
  });
  final bool homeStyle;
  final bool stacked;
  final Future<EntryCheckState?> Function()? load;
  final Future<void> Function()? onReturned;
  /// Optional launch guard shared by Home's competing activities.
  final Future<void> Function(Future<void> Function())? onOpen;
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
    final title = _failed
        ? 'Chưa tải được bài kiểm tra'
        : _state?.isComplete == true
            ? 'Xem kết quả bài kiểm tra'
            : started
                ? 'Tiếp tục bài kiểm tra'
                : 'Làm bài kiểm tra đầu vào';
    final description = _failed
        ? 'Thử lại khi bạn sẵn sàng; bạn vẫn có thể học bình thường.'
        : 'Không bắt buộc. Kết quả chỉ gợi ý điểm bắt đầu, không quy thành CEFR hay IELTS.';
    Future<void> open() async {
      if (_failed) {
        await _load();
        return;
      }
      await context.push('/entry-check');
      if (!mounted) return;
      await _load();
      await widget.onReturned?.call();
    }

    Future<void> openHome() async {
      if (!mounted) return;
      final guard = widget.onOpen;
      if (guard == null) {
        await open();
      } else {
        await guard(open);
      }
    }

    if (widget.homeStyle) {
      return HubTile(
        icon: Icons.fact_check_outlined,
        title: _failed || started
            ? title
            : _state?.isComplete == true
                ? 'Kết quả bài kiểm tra'
                : 'Kiểm tra đầu vào',
        description: _failed
            ? 'Chạm để thử lại.'
            : started
                ? 'Đang làm'
                : _state?.isComplete == true
                    ? 'Xem lại'
                    : 'Tự nguyện',
        tint: LearnHub.gold,
        stacked: widget.stacked,
        onTap: openHome,
      );
    }
    return StitchBentoCard(
      margin: EdgeInsets.zero,
      icon: Icons.fact_check_outlined,
      title: title,
      description: description,
      iconBackgroundColor: colors.primaryContainer,
      iconColor: colors.primary,
      showArrow: true,
      onTap: open,
    );
  }
}
