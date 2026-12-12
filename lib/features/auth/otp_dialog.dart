import 'package:flutter/material.dart';
import '../../services/auth_service.dart';

Future<bool> showEmailOtpDialog(BuildContext context, {required String email, required bool recovery}) async {
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _EmailOtpDialog(email: email, recovery: recovery),
      ) ??
      false;
}

class _EmailOtpDialog extends StatefulWidget {
  const _EmailOtpDialog({required this.email, required this.recovery});

  final String email;
  final bool recovery;

  @override
  State<_EmailOtpDialog> createState() => _EmailOtpDialogState();
}

class _EmailOtpDialogState extends State<_EmailOtpDialog> {
  final _controller = TextEditingController();
  final _auth = AuthService();
  bool _loading = false;
  String? _message;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_controller.text.trim().isEmpty) {
      setState(() => _message = 'Vui lòng nhập mã xác nhận.');
      return;
    }
    setState(() { _loading = true; _message = null; });
    final result = await _auth.verifyEmailOtp(
      email: widget.email, code: _controller.text, recovery: widget.recovery,
    );
    if (!mounted) return;
    if (result['success'] == true) {
      setState(() => _loading = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop(true);
      });
    } else {
      setState(() { _loading = false; _message = result['message'] as String?; });
    }
  }

  Future<void> _resend() async {
    setState(() { _loading = true; _message = null; });
    final result = widget.recovery
        ? await _auth.sendPasswordResetEmail(email: widget.email)
        : await _auth.resendSignupOtp(widget.email);
    if (!mounted) return;
    setState(() { _loading = false; _message = result['message'] as String?; });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_loading,
      child: AlertDialog(
      title: const Text('Nhập mã xác nhận'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Nhập mã gửi tới ${widget.email}, hoặc chọn gửi lại mã.'),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            decoration: const InputDecoration(labelText: 'Mã xác nhận'),
          ),
          if (_message != null) Text(_message!),
        ],
      ),
      actions: [
        TextButton(onPressed: _loading ? null : () => Navigator.pop(context, false), child: const Text('Hủy')),
        TextButton(onPressed: _loading ? null : _resend, child: const Text('Gửi lại mã')),
        TextButton(onPressed: _loading ? null : _verify, child: const Text('Xác nhận')),
      ],
      ),
    );
  }
}
