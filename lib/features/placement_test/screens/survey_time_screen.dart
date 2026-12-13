import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../services/survey_service.dart';
import '../../../shared/widgets/survey_step_layout.dart';

class SurveyTimeScreen extends StatefulWidget {
  const SurveyTimeScreen({super.key});

  @override
  State<SurveyTimeScreen> createState() => _SurveyTimeScreenState();
}

class _SurveyTimeScreenState extends State<SurveyTimeScreen> {
  int _selectedIndex = 2; // Default 15 phút/ngày
  final SurveyService _surveyService = SurveyService();

  final List<Map<String, dynamic>> _times = [
    {
      'icon': Icons.hourglass_empty_outlined,
      'emoji': '⏱️',
      'title': '5 phút/ngày',
      'subtitle': 'Nhẹ nhàng',
    },
    {
      'icon': Icons.access_time_outlined,
      'emoji': '⏱️',
      'title': '10 phút/ngày',
      'subtitle': 'Vừa sức',
    },
    {
      'icon': Icons.timer_outlined,
      'emoji': '⏱️',
      'title': '15 phút/ngày',
      'subtitle': 'Nghiêm túc',
    },
    {
      'icon': Icons.alarm_outlined,
      'emoji': '⏱️',
      'title': '30 phút/ngày',
      'subtitle': 'Cấp tốc',
    },
  ];

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final saved = _surveyService.draft?.answers[SurveyStep.time]?.title;
    final index = _times.indexWhere((option) => option['title'] == saved);
    if (index >= 0) _selectedIndex = index;
  }

  Future<void> _onContinue() async {
    if (_saving) return;
    final edit =
        GoRouterState.of(context).uri.queryParameters['edit'] == 'true';
    final selected = _times[_selectedIndex];
    setState(() => _saving = true);
    try {
      await _surveyService.answer(SurveyStep.time, selected['title'] as String,
          selected['emoji'] as String);
      if (!mounted) return;
      if (edit && context.canPop()) {
        context.pop();
      } else {
        await context.push('/survey-referral');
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
        step: 3,
        title: titleForStep(3),
        description: descriptionForStep(3),
        options: _times,
        selectedIndex: _selectedIndex,
        saving: _saving,
        onChanged: (index) => setState(() => _selectedIndex = index),
        onContinue: _onContinue,
      );
}
