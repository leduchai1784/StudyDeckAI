import '../core/storage/user_scope.dart';
import '../models/roadmap_section_progress.dart';
import 'grammar_original_receipts.dart';
import 'reading_original_receipts.dart';
import 'reading_typed_original_receipts.dart';
import '../features/grammar/data/grammar_original_practice.dart';
import '../features/skills/listening/data/listening_original_practice.dart';
import '../features/skills/reading/data/reading_original_practice.dart';
import '../features/skills/reading/data/reading_typed_original_practice.dart';

/// A private local result projection; never carries answer text or option IDs.
class OriginalPracticeScoreEntry {
  const OriginalPracticeScoreEntry({
    required this.date,
    required this.correct,
    required this.wrong,
    required this.blank,
    required this.total,
    this.label,
  });
  final DateTime date;
  final int correct, wrong, blank, total;
  final String? label;

  int get answered => correct + wrong;
  String get coverage =>
      'Đã trả lời $answered/$total · Sai $wrong · Bỏ trống $blank';
}

/// Device-local original-practice evidence. Never joins IELTS/cloud scores or
/// treats a saved answer as mastery. Only exact versioned receipts are read.
class OriginalPracticeProfileRepository {
  OriginalPracticeProfileRepository({UserLease? lease})
      : lease = lease ?? UserScope.instance.capture();

  final UserLease lease;

  Future<Map<OriginalPracticeSection, ProfileCoverageEvidence>>
      readCoverage() async {
    lease.validate(writing: true);
    final result = <OriginalPracticeSection, ProfileCoverageEvidence>{};
    for (final section in OriginalPracticeSection.values) {
      try {
        result[section] = await _coverage(section);
      } on UserScopeException {
        rethrow;
      } catch (_) {
        result[section] = const ProfileCoverageEvidence.readFailed();
      }
      lease.validate(writing: true);
    }
    return Map.unmodifiable(result);
  }

  /// Latest first, retaining each original release's own history semantics.
  /// Listening only has one first-submission receipt; do not infer retakes.
  Future<List<OriginalPracticeScoreEntry>> readHistory(
      OriginalPracticeSection section) async {
    lease.validate(writing: true);
    final entries = <OriginalPracticeScoreEntry>[];
    switch (section) {
      case OriginalPracticeSection.reading:
        final rows = await ReadingOriginalReceipts(scope: lease.scope).read();
        for (final row in rows) {
          entries.add(OriginalPracticeScoreEntry(
            date: row.receivedAt,
            correct: row.correct,
            wrong: row.wrong,
            blank: row.blank,
            total: row.total,
          ));
        }
        break;
      case OriginalPracticeSection.readingTyped:
        final typed = await ReadingTypedOriginalReceipts(scope: lease.scope).read();
        for (final row in typed) {
          entries.add(OriginalPracticeScoreEntry(
            date: row.receivedAt,
            correct: row.correct,
            wrong: row.wrong,
            blank: row.blank,
            total: row.total,
            label: ReadingTypedOriginalPractice.title,
          ));
        }
        break;
      case OriginalPracticeSection.listening:
        for (final row in await _listeningReceipts()) {
          entries.add(OriginalPracticeScoreEntry(
            date: row.submittedAt,
            correct: row.correct,
            wrong: row.wrong,
            blank: row.blank,
            total: row.total,
            label: ListeningOriginalPractice.sourceTitles[row.sourceId],
          ));
        }
        entries.sort((a, b) {
          final date = b.date.compareTo(a.date);
          return date == 0 ? a.label!.compareTo(b.label!) : date;
        });
        break;
      case OriginalPracticeSection.grammar:
        final rows = await GrammarOriginalReceipts(scope: lease.scope).read();
        for (final row in rows) {
          final label = GrammarOriginalPractice.labelFor(
              row.lessonId, row.sectionId);
          if (label == null || label.trim().isEmpty) {
            throw const FormatException('Unknown original Grammar topic');
          }
          entries.add(OriginalPracticeScoreEntry(
            date: row.receivedAt,
            correct: row.correct,
            wrong: row.wrong,
            blank: row.blank,
            total: row.total,
            label: label,
          ));
        }
        break;
    }
    lease.validate(writing: true);
    _validateReceiptDates(entries.map((entry) => entry.date));
    // Source APIs already order newest-first with stable ties.
    return List.unmodifiable(entries);
  }

  /// Parse-time UTC shape alone does not prove a currently confirmed
  /// completion. A future-dated record may reflect a changed device clock.
  /// Fence each source snapshot *after* reading it, so an ordinary concurrent
  /// submission is not compared against a stale pre-read cutoff. Keep its
  /// bytes intact and reuse the source-specific read-failure contract.
  static void _validateReceiptDates(Iterable<DateTime> dates) {
    final now = DateTime.now().toUtc();
    if (dates.any((date) => date.isAfter(now))) {
      throw const FormatException('Future original practice receipt time');
    }
  }

  Future<List<ListeningOriginalReceipt>> _listeningReceipts() async {
    lease.validate(writing: true);
    const totals = ListeningOriginalPractice.sourceTotals;
    const titles = ListeningOriginalPractice.sourceTitles;
    if (totals.isEmpty ||
        totals.keys.toSet().length != titles.keys.toSet().length ||
        totals.entries.any((entry) =>
            entry.key.trim().isEmpty ||
            entry.value <= 0 ||
            titles[entry.key]?.trim().isNotEmpty != true)) {
      throw const FormatException('Invalid original Listening manifest');
    }
    final rows = <ListeningOriginalReceipt>[];
    for (final entry in totals.entries) {
      lease.validate(writing: true);
      final row = await ListeningOriginalReceipt.loadFirst(
        lease.scope, sourceId: entry.key,
      );
      lease.validate(writing: true);
      if (row == null) continue;
      if (row.sourceId != entry.key || row.total != entry.value) {
        throw const FormatException('Original Listening receipt/catalog mismatch');
      }
      rows.add(row);
    }
    return List.unmodifiable(rows);
  }

  Future<ProfileCoverageEvidence> _coverage(
      OriginalPracticeSection section) async {
    lease.validate(writing: true);
    switch (section) {
      case OriginalPracticeSection.reading:
        final receipts = await ReadingOriginalReceipts(scope: lease.scope).read();
        lease.validate(writing: true);
        _validateReceiptDates(receipts.map((receipt) => receipt.receivedAt));
        // Use the largest coverage of a single confirmed retained submission.
        // Do not union answers across retakes into an artificial full attempt.
        var answered = 0;
        for (final receipt in receipts) {
          if (receipt.answered > answered) answered = receipt.answered;
        }
        return ProfileCoverageEvidence.count(
          answered,
          total: ReadingOriginalExtended.questions.length,
        );
      case OriginalPracticeSection.readingTyped:
        final typed = await ReadingTypedOriginalReceipts(scope: lease.scope).read();
        lease.validate(writing: true);
        _validateReceiptDates(typed.map((receipt) => receipt.receivedAt));
        var mostAnswered = 0;
        for (final receipt in typed) {
          if (receipt.answered > mostAnswered) mostAnswered = receipt.answered;
        }
        return ProfileCoverageEvidence.count(
          mostAnswered, total: ReadingTypedOriginalPractice.questions.length,
        );
      case OriginalPracticeSection.listening:
        final receipts = await _listeningReceipts();
        lease.validate(writing: true);
        _validateReceiptDates(receipts.map((receipt) => receipt.submittedAt));
        // Each authored set contributes only its own immutable first-answer
        // coverage. A retake or another set cannot erase or alias a receipt.
        final answered = receipts.fold<int>(
            0, (count, row) => count + row.correct + row.wrong);
        final total = ListeningOriginalPractice.sourceTotals.values
            .fold<int>(0, (count, item) => count + item);
        return ProfileCoverageEvidence.count(answered, total: total);
      case OriginalPracticeSection.grammar:
        final available = <(String, String)>{
          for (final entry in GrammarOriginalPractice.lessonSections.entries)
            for (final id in entry.value) (entry.key, id),
        };
        final declaredCount = GrammarOriginalPractice.lessonSections.values
            .fold<int>(0, (count, sections) => count + sections.length);
        if (available.isEmpty ||
            available.length != declaredCount ||
            available.any((pair) =>
                GrammarOriginalPractice.totalFor(pair.$1, pair.$2) <= 0)) {
          throw const FormatException('Invalid original Grammar catalog');
        }
        final receipts = await GrammarOriginalReceipts(scope: lease.scope).read();
        lease.validate(writing: true);
        _validateReceiptDates(receipts.map((receipt) => receipt.receivedAt));
        final completed = <(String, String)>{};
        for (final receipt in receipts) {
          final key = (receipt.lessonId, receipt.sectionId);
          if (!available.contains(key) ||
              receipt.total != GrammarOriginalPractice.totalFor(key.$1, key.$2)) {
            throw const FormatException('Original Grammar receipt/catalog mismatch');
          }
          if (receipt.answered == receipt.total) completed.add(key);
        }
        return ProfileCoverageEvidence.count(
          completed.length,
          total: available.length,
        );
    }
  }
}
