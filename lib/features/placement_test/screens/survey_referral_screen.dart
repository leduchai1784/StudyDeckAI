import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../services/survey_service.dart';
import '../../../shared/widgets/survey_step_layout.dart';

class SurveyReferralScreen extends StatefulWidget {
  const SurveyReferralScreen({super.key});

  @override
  State<SurveyReferralScreen> createState() => _SurveyReferralScreenState();
}

class _SurveyReferralScreenState extends State<SurveyReferralScreen> {
  int _selectedIndex = 0;
  final SurveyService _surveyService = SurveyService();

  final List<Map<String, dynamic>> _referralChannels = [
    {
      'icon': Icons.smartphone_outlined,
      'emoji': '📱',
      'title': 'TikTok',
    },
    {
      'icon': Icons.people_outline,
      'emoji': '👥',
      'title': 'Bạn bè hoặc người thân giới thiệu',
    },
    {
      'icon': Icons.search,
      'emoji': '🔍',
      'title': 'Tìm kiếm trên Google',
    },
    {
      'icon': Icons.camera_alt_outlined,
      'emoji': '📷',
      'title': 'Facebook / Instagram',
    },
    {
      'icon': Icons.shopping_bag_outlined,
      'emoji': '🛍️',
      'title': 'Kho ứng dụng (App Store / Google Play)',
    },
    {
      'icon': Icons.article_outlined,
      'emoji': '📰',
      'title': 'Tin tức, báo chí hoặc bài viết review',
    },
  ];

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final saved = _surveyService.draft?.answers[SurveyStep.referral]?.title;
    final index =
        _referralChannels.indexWhere((option) => option['title'] == saved);
    if (index >= 0) _selectedIndex = index;
  }

  Future<void> _onContinue() async {
    if (_saving) return;
    final edit =
        GoRouterState.of(context).uri.queryParameters['edit'] == 'true';
    final selected = _referralChannels[_selectedIndex];
    setState(() => _saving = true);
    try {
      await _surveyService.answer(SurveyStep.referral,
          selected['title'] as String, selected['emoji'] as String);
      if (!mounted) return;
      if (edit && context.canPop()) {
        context.pop();
      } else {
        await context.push('/survey-summary');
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
        step: 4,
        title: titleForStep(4),
        description: descriptionForStep(4),
        options: _referralChannels,
        selectedIndex: _selectedIndex,
        saving: _saving,
        onChanged: (index) => setState(() => _selectedIndex = index),
        onContinue: _onContinue,
      );
}
