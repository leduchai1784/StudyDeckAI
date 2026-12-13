import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../services/survey_service.dart';
import '../../../shared/widgets/survey_step_layout.dart';

class SurveyGoalScreen extends StatefulWidget {
  const SurveyGoalScreen({super.key});

  @override
  State<SurveyGoalScreen> createState() => _SurveyGoalScreenState();
}

class _SurveyGoalScreenState extends State<SurveyGoalScreen> {
  final SurveyService _surveyService = SurveyService();

  final List<Map<String, dynamic>> _goals = [
    {
      'title': 'Cơ hội nghề nghiệp & Thăng tiến',
      'subtitle': 'Phỏng vấn, giao tiếp công sở, email, đàm phán',
      'icon': Icons.work_outline,
      'emoji': '💼',
    },
    {
      'title': 'Luyện thi chứng chỉ quốc tế',
      'subtitle': 'IELTS, TOEIC, TOEFL, VSTEP',
      'icon': Icons.school_outlined,
      'emoji': '🎓',
    },
    {
      'title': 'Du lịch & Định cư nước ngoài',
      'subtitle': 'Tự tin giao tiếp tại sân bay, khách sạn, nhà hàng',
      'icon': Icons.flight_takeoff_outlined,
      'emoji': '✈️',
    },
    {
      'title': 'Giao tiếp hàng ngày trôi chảy',
      'subtitle': 'Tự tin trò chuyện với bạn bè quốc tế, xem phim',
      'icon': Icons.chat_bubble_outline,
      'emoji': '💬',
    },
    {
      'title': 'Phát triển bản thân & Rèn luyện trí não',
      'subtitle': 'Học thêm một ngôn ngữ để mở rộng tư duy',
      'icon': Icons.psychology_outlined,
      'emoji': '🧠',
    },
  ];

  int _selectedIndex = 0;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final saved = _surveyService.draft?.answers[SurveyStep.goal]?.title;
    final index = _goals.indexWhere((option) => option['title'] == saved);
    if (index >= 0) _selectedIndex = index;
  }

  Future<void> _onContinue() async {
    if (_saving) return;
    final edit =
        GoRouterState.of(context).uri.queryParameters['edit'] == 'true';
    final selected = _goals[_selectedIndex];
    setState(() => _saving = true);
    try {
      await _surveyService.answer(SurveyStep.goal, selected['title'] as String,
          selected['emoji'] as String);
      if (!mounted) return;
      if (edit && context.canPop()) {
        context.pop();
      } else {
        await context.push('/survey-level');
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Chưa thể lưu câu trả lời. Vui lòng thử lại.'),
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => SurveyStepLayout(
        step: 1,
        title: titleForStep(1),
        description: descriptionForStep(1),
        options: _goals,
        selectedIndex: _selectedIndex,
        saving: _saving,
        onChanged: (index) => setState(() => _selectedIndex = index),
        onContinue: _onContinue,
      );
}
