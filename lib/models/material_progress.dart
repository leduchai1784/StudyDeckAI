import 'user_deck_progress.dart';

enum MaterialModule {
  ielts('Từ vựng IELTS', 'từ'),
  cefr('Từ vựng CEFR', 'từ'),
  grammar('Ngữ pháp', 'câu'),
  reading('Reading', 'câu'),
  listening('Listening', 'câu'),
  writing('Writing', 'bài'),
  speaking('Speaking', 'bài');

  const MaterialModule(this.label, this.unit);
  final String label, unit;
}

enum MaterialProgressStatus {
  notStarted('Chưa học'),
  inProgress('Đang học'),
  completed('Hoàn thành'),
  reviewDue('Cần ôn tập'),
  unavailable('Chưa khả dụng');

  const MaterialProgressStatus(this.label);
  final String label;
}

/// Read projection of existing ledgers. Does not create a second progress store.
class MaterialActivity {
  const MaterialActivity(
      {required this.id,
      required this.module,
      required this.title,
      required this.status,
      this.done,
      this.total,
      this.position,
      this.updatedAt,
      this.deck,
      this.ipaCategoryId,
      this.syncLabel = 'Lưu trên thiết bị',
      this.note});
  final String id, title, syncLabel;
  final MaterialModule module;
  final MaterialProgressStatus status;
  final int? done, total, position;
  final DateTime? updatedAt;
  final UserDeckProgress? deck;
  final String? ipaCategoryId, note;
  double? get fraction => done != null && total != null && total! > 0
      ? (done! / total!).clamp(0.0, 1.0)
      : null;
  bool get canOpen =>
      deck != null ||
      ipaCategoryId != null ||
      (module == MaterialModule.grammar &&
          status == MaterialProgressStatus.completed);
  bool get finished =>
      status == MaterialProgressStatus.completed ||
      status == MaterialProgressStatus.reviewDue;
}

class MaterialModuleProgress {
  const MaterialModuleProgress(this.module, this.activities, {this.error});
  final MaterialModule module;
  final List<MaterialActivity> activities;
  final String? error;
  int get completed => activities.where((a) => a.finished).length;
  int get unknownCount => activities
      .where((a) => a.status == MaterialProgressStatus.unavailable)
      .length;
  int get knownCount => activities.length - unknownCount;

  String get completionSummary {
    if (error != null) return error!;
    if (activities.isEmpty) return 'Chưa có dữ liệu theo dõi';
    final known = knownCount;
    if (known == 0) return 'Chưa xác định số học liệu đã hoàn thành';
    final summary = '$completed/$known học liệu đã hoàn thành';
    final unknown = activities.length - known;
    return unknown == 0
        ? '$summary trong phạm vi theo dõi'
        : '$summary trong nhóm đã xác minh. $unknown học liệu chưa xác định.';
  }

  // Historical answer totals do not establish current material coverage.
  double? get fraction => error == null &&
          activities.isNotEmpty &&
          unknownCount == 0 &&
          activities.every((a) => a.fraction != null)
      ? completed / activities.length
      : null;
}

class MaterialProgressSnapshot {
  const MaterialProgressSnapshot(
      {required this.modules,
      this.targetBand,
      required this.dueCards,
      required this.reviewedToday,
      required this.completedDecks,
      this.hasCompleteDeckEvidence = true,
      this.hasCompleteReviewedTodayEvidence = false});
  final List<MaterialModuleProgress> modules;
  final double? targetBand;
  /// Historical local due IDs; null means the schedule could not be read.
  /// Current playable eligibility is checked when opening the SM2 queue.
  final int? dueCards;
  /// Best-effort historical count for existing callers. Never present this
  /// as verified when the independent daily scan could not be read.
  final int reviewedToday;
  final bool hasCompleteReviewedTodayEvidence;
  int? get verifiedReviewedToday =>
      hasCompleteReviewedTodayEvidence ? reviewedToday : null;

  /// Confirmed completions only. Legacy callers use this lower bound even
  /// when some decks lack evidence. Display only the verified total.
  final int completedDecks;
  final bool hasCompleteDeckEvidence;
  int? get verifiedCompletedDecks =>
      hasCompleteDeckEvidence ? completedDecks : null;

  MaterialProgressSnapshot withDueCards(int? count) => MaterialProgressSnapshot(
      modules: modules,
      targetBand: targetBand,
      dueCards: count,
      reviewedToday: reviewedToday,
      completedDecks: completedDecks,
      hasCompleteDeckEvidence: hasCompleteDeckEvidence,
      hasCompleteReviewedTodayEvidence: hasCompleteReviewedTodayEvidence);
  List<MaterialActivity> get continuing => [
        for (final m in modules)
          ...m.activities.where((a) =>
              a.canOpen &&
              (a.status == MaterialProgressStatus.inProgress ||
                  (a.status == MaterialProgressStatus.notStarted &&
                      a.position != null)))
      ]..sort((a, b) => (b.updatedAt ?? DateTime(1970))
          .compareTo(a.updatedAt ?? DateTime(1970)));
}
