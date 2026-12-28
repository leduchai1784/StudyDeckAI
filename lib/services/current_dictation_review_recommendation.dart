import '../core/storage/user_scope.dart';
import 'dictation_score_repository.dart';
import 'entry_check_recommendation.dart';
import 'listening_service.dart';
import 'practice_review_deadline.dart';

class CurrentDictationReviewRecommendation {
  CurrentDictationReviewRecommendation({
    UserScope? scope,
    DateTime Function()? now,
    DictationScoreRepository? repository,
    ListeningService? source,
  });

  Future<DictationPracticeScore?> readCandidate(
      PracticeReviewDeadline deadline, DateTime now) async => null;

  Future<EntryCheckRecommendation?> resolve(
      DictationPracticeScore candidate, PracticeReviewDeadline deadline) async => null;
}
