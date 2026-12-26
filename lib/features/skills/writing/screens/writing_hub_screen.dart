import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/learn_hub.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import 'writing_tests_list_screen.dart';
import 'writing_translation_hub_screen.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../ai_tutor/services/ai_gateway.dart';

class WritingHubScreen extends StatelessWidget {
  const WritingHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pilot = AiGateway.writingPilotEnabled;
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        leading: const AppBackButton(),
        title: const Text('IELTS Writing Lab'),
      ),
      body: ResponsiveContent(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(
            AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Chế độ luyện tập',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpace.s12),
              HubTile(
                icon: Icons.edit_note_rounded,
                title: 'Luyện Viết IELTS',
                description: pilot
                    ? 'Task 1 & 2 · Pilot AI Task 2 giới hạn'
                    : 'Task 1 & 2 · Tự luyện viết',
                tint: LearnHub.peach,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const WritingTestsListScreen()),
                  );
                },
              ),
              const SizedBox(height: AppSpace.s12),
              HubTile(
                icon: Icons.translate_rounded,
                title: 'Luyện Dịch IELTS',
                description: 'Việt – Anh · 5 bước luyện dịch',
                tint: LearnHub.sky,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const WritingTranslationHubScreen()),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
