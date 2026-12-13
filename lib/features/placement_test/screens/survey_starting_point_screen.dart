import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/custom_button.dart';
import '../../../app/theme.dart';

/// Retained legacy entry. Never presents a survey as a verified placement test.
class SurveyStartingPointScreen extends StatelessWidget {
  const SurveyStartingPointScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      LearningPage(title: 'Điểm khởi đầu', showBackButton: true, children: [
        const LearningStatePanel(
            kind: LearningStateKind.unavailable,
            title: 'Bài kiểm tra xếp lớp chưa khả dụng',
            message:
                'Bạn có thể chọn mục tiêu và tự đánh giá trình độ qua khảo sát. Không có điểm IELTS hoặc CEFR được tạo từ câu trả lời này.'),
        const SizedBox(height: AppSpace.s24),
        CustomButton(
            label: 'Mở khảo sát mục tiêu',
            onPressed: () => context.push('/survey-goal')),
        const SizedBox(height: AppSpace.s12),
        TextButton(
            onPressed: () => context.go('/'),
            child: const Text('Về trang chủ')),
      ]);
}
