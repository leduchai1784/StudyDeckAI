import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../services/survey_service.dart';
import '../../../shared/widgets/survey_step_layout.dart';

class SurveyCurrentLevelScreen extends StatefulWidget {
  const SurveyCurrentLevelScreen({super.key});

  @override
  State<SurveyCurrentLevelScreen> createState() =>
      _SurveyCurrentLevelScreenState();
}

class _SurveyCurrentLevelScreenState extends State<SurveyCurrentLevelScreen> {
  int _selectedIndex = 0;
  final SurveyService _surveyService = SurveyService();

  final List<Map<String, dynamic>> _levels = [
    {
      'icon': Icons.psychology_alt_outlined,
      'emoji': '💡',
      'title': 'Mới bắt đầu hoàn toàn',
      'subtitle': 'Chưa từng học hoặc quên gần hết.',
    },
    {
      'icon': Icons.translate_outlined,
      'emoji': '🔤',
      'title': 'Biết một vài từ cơ bản',
      'subtitle': 'Có thể hiểu những câu rất đơn giản.',
    },
    {
      'icon': Icons.chat_bubble_outline_sharp,
      'emoji': '💬',
      'title': 'Giao tiếp được câu đơn giản',
      'subtitle': 'Hiểu và phản hồi được trong tình huống quen thuộc.',
    },
    {
      'icon': Icons.language_outlined,
      'emoji': '🌐',
      'title': 'Tự tin nói nhiều chủ đề',
      'subtitle': 'Sử dụng tiếng Anh khá linh hoạt và trôi chảy.',
    },
  ];

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final saved = _surveyService.draft?.answers[SurveyStep.level]?.title;
    final index = _levels.indexWhere((option) => option['title'] == saved);
    if (index >= 0) _selectedIndex = index;
  }

  Future<void> _onContinue() async {
    if (_saving) return;
    final edit =
        GoRouterState.of(context).uri.queryParameters['edit'] == 'true';
    final selected = _levels[_selectedIndex];
    setState(() => _saving = true);
    try {
      await _surveyService.answer(SurveyStep.level, selected['title'] as String,
          selected['emoji'] as String);
      if (!mounted) return;
      if (edit && context.canPop()) {
        context.pop();
      } else {
        await context.push('/survey-time');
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
        step: 2,
        title: titleForStep(2),
        description: descriptionForStep(2),
        options: _levels,
        selectedIndex: _selectedIndex,
        saving: _saving,
        onChanged: (index) => setState(() => _selectedIndex = index),
        onContinue: _onContinue,
      );
}
