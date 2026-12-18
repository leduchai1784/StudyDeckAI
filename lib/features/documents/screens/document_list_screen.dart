import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/learning_ui.dart';

class DocumentListScreen extends StatelessWidget {
  const DocumentListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return LearningPage(
        title: 'Hỏi đáp tài liệu',
        showBackButton: true,
        children: [
          const LearningPageHeader(
              title: 'Học cùng tài liệu của bạn',
              description:
                  'Chức năng tải tài liệu và hỏi đáp có dẫn nguồn chưa khả dụng.'),
          const SizedBox(height: AppSpace.s24),
          const LearningStatePanel(
              kind: LearningStateKind.empty,
              title: 'Chưa thể tải lên tài liệu',
              message:
                  'Hiện chưa có thư viện tài liệu hoặc hệ thống truy xuất được kết nối. Ứng dụng không giả lập tài liệu, nguồn trích dẫn hay câu trả lời.'),
          const SizedBox(height: AppSpace.s16),
          FilledButton.icon(
              onPressed: () => context.go('/learning'),
              icon: const Icon(Icons.auto_stories_outlined),
              label: const Text('Mở học liệu hiện có')),
          const SizedBox(height: AppSpace.s12),
          OutlinedButton(
              onPressed: () => context.push('/ai-tutor/chat'),
              child: const Text('Hỏi kiến thức với AI Tutor')),
          const SizedBox(height: AppSpace.s12),
          const Text(
              'AI Tutor hiện không đọc tài liệu của bạn. Hãy kiểm tra thông tin quan trọng trong câu trả lời.'),
        ]);
  }
}
