import '../../../app/theme.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../ai_tutor/services/ai_error.dart';

// Retained entry point; no timer may turn unavailable AI into a successful plan.
class AiAssessmentScreen extends StatelessWidget {
  const AiAssessmentScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('AI Assessment')),
        body: SafeArea(
            child: Center(
                child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(const AiException(AiErrorCode.serviceUnavailable).message,
                textAlign: TextAlign.center),
            const SizedBox(height: AppSpace.s16),
            TextButton(
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/onboarding');
                  }
                },
                child: const Text('Quay l\u1ea1i')),
          ]),
        ))),
      );
}
