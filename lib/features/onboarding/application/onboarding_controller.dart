import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../services/survey_service.dart';
import '../../../services/learner_setup.dart';
import '../domain/onboarding_questions.dart';
import '../../../core/storage/user_scope.dart';

final onboardingSurveyProvider =
    Provider<SurveyService>((ref) => SurveyService());
final onboardingSetupProvider =
    Provider<LearnerSetup>((ref) => LearnerSetup.instance);
final onboardingControllerProvider = StateNotifierProvider.autoDispose<
        OnboardingController, AsyncValue<OnboardingDraft?>>(
    (ref) => OnboardingController(ref.watch(onboardingSurveyProvider)));

class OnboardingController extends StateNotifier<AsyncValue<OnboardingDraft?>> {
  OnboardingController(this.service) : super(const AsyncLoading()) {
    UserScope.instance.addListener(_accountChanged);
    service.addListener(_surveyChanged);
  }
  final SurveyService service;
  bool saving = false;
  int _accountGeneration = 0;
  void _surveyChanged() {
    unawaited(load());
  }

  void _accountChanged() {
    ++_accountGeneration;
    saving = false;
    state = const AsyncLoading();
    unawaited(load());
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_accountChanged);
    service.removeListener(_surveyChanged);
    super.dispose();
  }

  Future<void> load() async {
    final generation = _accountGeneration;
    try {
      await service.loadSurveyData();
      if (mounted && generation == _accountGeneration) {
        state = AsyncData(service.selectedAccountId == UserScope.instance.owner
            ? service.draft
            : null);
      }
    } catch (error, stack) {
      if (mounted && generation == _accountGeneration) {
        state = AsyncError(error, stack);
      }
    }
  }

  Future<void> select(OnboardingQuestion question, String option) async {
    if (saving || !question.options.contains(option)) return;
    saving = true;
    final generation = _accountGeneration;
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
      await service.setAnswer(question.step, title, '', confirmed: false);
      if (mounted && generation == _accountGeneration) {
        state = AsyncData(service.draft);
      }
    } finally {
      if (generation == _accountGeneration) saving = false;
    }
  }
}
