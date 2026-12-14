import 'package:flutter/material.dart';

import '../../services/auth_service.dart';

bool _signOutInProgress = false;

Future<void> confirmSignOut(BuildContext context) async {
  if (_signOutInProgress) return;
  _signOutInProgress = true;
  try {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Đăng xuất?'),
        content: const Text('Kết quả khảo sát trên thiết bị sẽ được giữ lại.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Đăng xuất')),
        ],
      ),
    );
    if (confirmed == true) await AuthService().signOut();
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa thể đăng xuất. Vui lòng thử lại.')),
      );
    }
  } finally {
    _signOutInProgress = false;
  }
}
