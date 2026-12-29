import 'package:flutter/material.dart';

import '../../services/learning_choice_service.dart';

/// Independent personalization consent; normal chat consent is not reused.
class LearningChoiceConsentControl extends StatefulWidget {
  const LearningChoiceConsentControl({
    super.key, required this.service, required this.onChanged,
    this.busy = false,
  });
  final LearningChoiceService service;
  final ValueChanged<bool> onChanged;
  final bool busy;

  @override
  State<LearningChoiceConsentControl> createState() =>
      _LearningChoiceConsentControlState();
}

class _LearningChoiceConsentControlState extends State<LearningChoiceConsentControl> {
  LearningChoiceAvailability? _status;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final status = await widget.service.availability();
    if (!mounted || !widget.service.lease.isCurrent) {
      return;
    }
    setState(() => _status = status);
    widget.onChanged(status.available && status.consent);
  }

  Future<void> _change() async {
    final status = _status;
    if (status == null || _saving || widget.busy ||
        !widget.service.lease.isCurrent) {
      return;
    }
    final allowed = status.available && !status.consent &&
        !widget.service.revokePending;
    if (allowed) {
      final approved = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Bật gợi ý AI?'),
            content: Text(
              'Gemini chỉ nhận nhóm kỹ năng, trạng thái tiến độ và thời gian '
              'còn lại dưới dạng giới hạn; không gửi tên, câu trả lời, '
              'lịch sử hội thoại hay tệp. '
              '${widget.service.publicLane ? "Tối đa 10 lượt/tài khoản và không quá 100 lượt chung trong 24 giờ. " : ""}'
              'Khi AI không khả dụng, app vẫn gợi ý theo thuật toán.',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false),
                  child: const Text('Bỏ qua')),
              FilledButton(onPressed: () => Navigator.pop(context, true),
                  child: const Text('Đồng ý')),
            ],
          ));
      if (!mounted || approved != true || !widget.service.lease.isCurrent) {
      return;
    }
    }
    setState(() { _saving = true; _error = null; });
    // Immediately stop model requests on a revoke attempt even if offline.
    if (!allowed) widget.onChanged(false);
    final result = await widget.service.setConsent(allowed);
    if (!mounted || !widget.service.lease.isCurrent) {
      return;
    }
    setState(() {
      _saving = false;
      if (result == null) {
        _error = 'Chưa lưu được lựa chọn. Thử lại.';
      } else {
        _status = (available: status.available, consent: result);
      }
    });
    widget.onChanged(result == true && status.available);
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null) {
      return const SizedBox.shrink();
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextButton(
        onPressed: _saving || widget.busy ? null : _change,
        child: Text(widget.service.revokePending ? 'Thử tắt gợi ý AI lại' :
            status.consent || !status.available ? 'Tắt gợi ý AI' : 'Bật gợi ý AI',
            textAlign: TextAlign.center),
      ),
      if (_error != null) Text(_error!, textAlign: TextAlign.center),
    ]);
  }
}
