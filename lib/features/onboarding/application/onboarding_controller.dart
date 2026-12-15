import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../services/survey_service.dart';
import '../domain/onboarding_questions.dart';

final onboardingSurveyProvider =
    Provider<SurveyService>((ref) => SurveyService());
final onboardingControllerProvider = StateNotifierProvider.autoDispose<
        OnboardingController, AsyncValue<OnboardingDraft?>>(
    (ref) => OnboardingController(ref.watch(onboardingSurveyProvider)));

class OnboardingController extends StateNotifier<AsyncValue<OnboardingDraft?>> {
  OnboardingController(this.service) : super(const AsyncLoading());
  final SurveyService service;
  bool saving = false;

  Future<void> load() async {
    try {
      await service.loadSurveyData();
      if (mounted) state = AsyncData(service.draft);
    } catch (error, stack) {
      if (mounted) state = AsyncError(error, stack);
    }
  }

  Future<void> select(OnboardingQuestion question, String option) async {
    if (saving || !question.options.contains(option)) return;
    saving = true;
    final selected = OnboardingQuestion.selections(
            service.draft?.answers[question.step]?.title)
        .toSet();
    if (question.multiple) {
      selected.contains(option)
          ? selected.remove(option)
          : selected.add(option);
    } else {
      selected
        ..clear()
        ..add(option);
    }
    // Keep option order stable so sync/retry comparisons remain deterministic.
    final title = question.options
        .where(selected.contains)
        .join(OnboardingQuestion.separator);
    try {
      await service.setAnswer(question.step, title, '');
      if (mounted) state = AsyncData(service.draft);
    } finally {
      saving = false;
    }
  }
}
