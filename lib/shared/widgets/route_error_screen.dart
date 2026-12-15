import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import 'learning_ui.dart';

/// Recovery destinations still pass through the normal session/consent router.
/// Do not show exception details, route extras or personal data on this page.
class RouteErrorScreen extends StatelessWidget {
  const RouteErrorScreen({super.key});

  @override
  Widget build(BuildContext context) => LearningPage(
        title: 'Không tìm thấy trang',
        children: [
          const LearningStatePanel(
            kind: LearningStateKind.error,
            title: 'Không thể mở trang này',
            message:
                'Liên kết có thể đã thay đổi. Hãy chọn nội dung từ Học tập.',
          ),
          const SizedBox(height: AppSpace.s16),
          FilledButton.icon(
            onPressed: () => context.go('/learning'),
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('Mở Học tập'),
          ),
          const SizedBox(height: AppSpace.s8),
          OutlinedButton.icon(
            onPressed: () => context.go('/'),
            icon: const Icon(Icons.home_outlined),
            label: const Text('Về Trang chủ'),
          ),
        ],
      );
}
