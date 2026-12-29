import '../../../core/storage/user_scope.dart';
import '../../../models/user_deck_progress.dart';
import '../../../services/entry_check_recommendation.dart';
import '../../../services/entry_check_service.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../services/grammar_review_recommendation.dart';
import '../../../services/current_dictation_review_recommendation.dart';
import '../../../services/ipa_exact_review_recommendation.dart';
import '../../../services/reading_review_recommendation.dart';
import '../../../services/recommendation_service.dart';
import '../../../services/roadmap_preferences_service.dart';
import '../../../services/roadmap_progress_service.dart';
import '../../../services/vocabulary_review_recommendation.dart';
import '../../../services/hybrid_review_ranker.dart';
import '../../../services/hybrid_next_action_recommendation.dart';
import '../../../services/learning_choice_service.dart';

/// An explicit, read-only lookup through the same deterministic policy as Home.
/// A result never grants permission or creates a plan. Optional bounded
/// model arbitration is admitted only through the independent consent gate.
class AiRuleSuggestion {
  const AiRuleSuggestion({this.recommendation, this.priorityAction = false})
      : assert(recommendation == null || !priorityAction);

  final EntryCheckRecommendation? recommendation;
  final bool priorityAction;
}

Future<AiRuleSuggestion> loadAiRuleSuggestion(
  UserLease lease, {
  RecommendationService Function(Map<String, UserDeckProgress>)?
      recommendationForDecks,
  LearningChoiceService? selector,
  bool modelConsent = false,
  String? pinnedModelChoice,
}) async {
  lease.validate();
  if (lease.owner == null) return const AiRuleSuggestion();
  // Capture owner-scoped services before the first asynchronous operation.
  final progress = FlashcardProgressService();
  final preferencesService = RoadmapPreferencesService();
  final roadmap = RoadmapProgressService();
  final entryCheckService = EntryCheckService();
  final grammar = GrammarReviewRecommendation();
  final reading = ReadingReviewRecommendation();
  final dictation = CurrentDictationReviewRecommendation();
  final ipa = IpaExactReviewRecommendation();

  final preferences = await preferencesService.load();
  lease.validate();
  final goal = await roadmap.getDailyGoalSummary(
      preferences: preferences, includeNextLesson: false);
  lease.validate();
  int? dueCount;
  try {
    dueCount = (await progress.getGlobalDueFlashcardsSummary(
      strict: true,
      excludeRetiredSampleDeck: true,
    ))
        .totalDueCount;
  } on UserScopeException {
    rethrow;
  } catch (_) {
    // Unknown is not zero. The existing Home policy only prioritizes a
    // known positive schedule; do not display a fabricated count.
  }
  lease.validate();
  final decks = await progress.getAllDeckProgress();
  lease.validate();
  final personal = await progress.getPersonalHomeResume();
  lease.validate();
  // Match Home's resume policy: PERSONAL is resolved from its own current
  // membership, while SM2_REVIEW is a virtual queue, never a real deck.
  // Retired SAMPLE_LIBRARY progress remains historical, not a current Home
  // action; the same due filter above preserves the archived stats.
  final regular = decks.values.any((deck) =>
      !const {'PERSONAL', 'SM2_REVIEW', 'SAMPLE_LIBRARY'}
          .contains(deck.deckId.toUpperCase()) &&
      deck.status == DeckStatus.inProgress);
  if (regular || personal.latest != null ||
      personal.needsSelection || (dueCount ?? 0) > 0) {
    return const AiRuleSuggestion(priorityAction: true);
  }

  // Unlike "no assessment", an unreadable assessment is an error; the
  // caller can retry without inventing a proficiency or completion status.
  final entryCheck = await entryCheckService.load();
  lease.validate();
  final rankPreferences = HybridReviewPreferences(
      goal: preferences.goal, skills: preferences.skills);
  Future<bool> validateNewActionContext() async {
    if (!lease.isCurrent) return false;
    final fresh = await preferencesService.load();
    if (!rankPreferences.sameContent(HybridReviewPreferences(
        goal: fresh.goal, skills: fresh.skills))) {
      return false;
    }
    final currentDecks = await progress.getAllDeckProgress(strict: true);
    if (currentDecks.values.any((deck) =>
        !const {'PERSONAL', 'SM2_REVIEW', 'SAMPLE_LIBRARY'}
            .contains(deck.deckId.toUpperCase()) &&
        deck.status == DeckStatus.inProgress)) {
      return false;
    }
    final currentPersonal = await progress.getPersonalHomeResume();
    if (currentPersonal.latest != null || currentPersonal.needsSelection) {
      return false;
    }
    final due = await progress.getGlobalDueFlashcardsSummary(
      strict: true, excludeRetiredSampleDeck: true);
    return lease.isCurrent && due.totalDueCount == 0;
  }
  final service = recommendationForDecks?.call(decks) ??
      RecommendationService(
        rankNewAction: dueCount == null ? null : (deadline) =>
            HybridNextActionRecommendation(lease,
                validateContext: validateNewActionContext)
                .suggest(rankPreferences, deadline, selector: selector,
                    modelConsent: modelConsent, pinnedModelChoice: pinnedModelChoice),
        practiceReviewWithIpa: (allowed, allowGrammar, allowReading, allowDictation, _, allowIpa) {
          lease.validate();
          return VocabularyReviewRecommendation(decks: decks).suggest(
            allowed,
            grammar: allowGrammar ? grammar : null,
            reading: allowReading ? reading : null,
            currentDictation: allowDictation ? dictation : null,
            ipa: allowIpa ? ipa : null,
            hybrid: dueCount == null ? null : rankPreferences,
            readFreshDecks: () => progress.getAllDeckProgress(strict: true),
            validateHybridContext: () async {
              if (!lease.isCurrent) return false;
              final fresh = await preferencesService.load();
              return lease.isCurrent &&
                  rankPreferences.sameContent(HybridReviewPreferences(
                      goal: fresh.goal, skills: fresh.skills));
            },
          );
        },
      );
  final suggestion = await service.suggest(
    entryCheck: entryCheck,
    priority: preferences.surveyPriority,
    goal: preferences.goal,
    studyMinutes: preferences.minutes,
    remainingMinutes: goal.studyTime.remainingMinutes,
    roadmapSkills: preferences.savedSkills,
    dueCount: dueCount ?? 0,
  );
  lease.validate();
  return AiRuleSuggestion(recommendation: suggestion);
}
