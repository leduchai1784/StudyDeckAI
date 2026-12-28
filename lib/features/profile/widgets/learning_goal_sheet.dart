import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/storage/user_scope.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../services/roadmap_preferences_service.dart';

typedef LearningGoalResult = ({double? band, int minutes, Set<String> skills});

/// Null means dismissed. A result is already persisted, including a cleared
/// band. Refresh the parent snapshot without performing a second write.
Future<LearningGoalResult?> showLearningGoalSheet(BuildContext context) async {
  final lease = UserScope.instance.capture();
  if (lease.owner == null) return null;
  final hasRouter = GoRouter.maybeOf(context) != null;
  final result = await showModalBottomSheet<LearningGoalResult>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final sheet = _GoalSheet(lease);
        // A system Back in the tab shell must dismiss the modal rather
        // than switch tabs. maybePop also respects the saving PopScope.
        if (!hasRouter) return sheet;
        return BackButtonListener(
          onBackButtonPressed: () async {
            final route = ModalRoute.of(sheetContext);
            // Consume repeated Back while this sheet is closing, but let
            // a newer route above it handle its own Back.
            if (route?.isCurrent != true) return route?.isActive == false;
            await Navigator.of(sheetContext).maybePop();
            return true;
          },
          child: sheet,
        );
      });
  return lease.isCurrent ? result : null;
}

class _GoalSheet extends StatefulWidget {
  const _GoalSheet(this.lease);
  final UserLease lease;
  @override
  State<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends State<_GoalSheet> {
  final roadmap = RoadmapPreferencesService();
  final progress = FlashcardProgressService();
  final skills = <String>{};
  double? band, originalBand;
  int? minutes;
  bool loading = true, failed = false, saving = false, readError = false;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_checkOwner);
    _load();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_checkOwner);
    super.dispose();
  }

  void _checkOwner() {
    if (!mounted || widget.lease.isCurrent) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context);
      }
    });
  }

  Future<void> _load() async {
    if (!widget.lease.isCurrent) return;
    try {
      final data = await roadmap.load();
      final target = await progress.getSavedTargetBand();
      if (!mounted || !widget.lease.isCurrent) return;
      setState(() {
        minutes = data.minutes;
        skills.addAll(data.skills);
        originalBand = band = target;
        loading = false;
        readError = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          readError = true;
        });
      }
    }
  }

  Future<void> _save() async {
    final duration = minutes;
    if (saving || duration == null || !widget.lease.isCurrent) return;
    final result = (
      minutes: duration,
      band: band,
      skills: Set<String>.unmodifiable(skills)
    );
    setState(() {
      saving = true;
      failed = false;
    });
    try {
      await roadmap.save(
          minutes: duration,
          skills: result.skills,
          saveTargetBand: originalBand == band
              ? null
              : () => result.band == null
                  ? progress.clearTargetBand()
                  : progress.setTargetBand(result.band!));
      if (mounted &&
          widget.lease.isCurrent &&
          ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context, result);
      }
    } catch (_) {
      if (mounted && widget.lease.isCurrent) {
        setState(() {
          saving = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.lease.isCurrent) return const SizedBox.shrink();
    if (loading) {
      return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(heightFactor: 1, child: CircularProgressIndicator()));
    }
    if (readError) {
      return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Chưa đọc được mục tiêu.'),
        TextButton(
            onPressed: () {
              setState(() => loading = true);
              _load();
            },
            child: const Text('Thử lại'))
      ]));
    }
    final type = Theme.of(context).textTheme;
    final bands = {
      for (double b = 5; b <= 9; b += .5) b,
      if (originalBand != null) originalBand!
    };
    Widget heading(String title) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(title, style: type.titleMedium));
    return PopScope(
        canPop: !saving,
        child: SafeArea(
            top: false,
            child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Mục tiêu học tập', style: type.headlineSmall),
                      heading('Thời gian mỗi ngày'),
                      Wrap(spacing: 8, children: [
                        for (final m in RoadmapPreferencesService.durations)
                          ChoiceChip(
                              label: Text('$m phút'),
                              selected: minutes == m,
                              onSelected: saving
                                  ? null
                                  : (_) => setState(() => minutes = m))
                      ]),
                      heading('Kỹ năng ưu tiên'),
                      const Text('Bạn có thể chọn nhiều kỹ năng.'),
                      Wrap(spacing: 8, children: [
                        FilterChip(
                            label: const Text('Không ưu tiên'),
                            selected: skills.isEmpty,
                            onSelected:
                                saving ? null : (_) => setState(skills.clear)),
                        for (final entry
                            in RoadmapPreferencesService.skillLabels.entries)
                          FilterChip(
                              label: Text(entry.value),
                              selected: skills.contains(entry.key),
                              onSelected: saving
                                  ? null
                                  : (selected) => setState(() {
                                        if (selected) {
                                          skills.add(entry.key);
                                        } else {
                                          skills.remove(entry.key);
                                        }
                                      }))
                      ]),
                      heading('Mục tiêu IELTS'),
                      const Text('Band tự chọn, không phải điểm đánh giá.'),
                      Wrap(spacing: 8, children: [
                        for (final b in bands)
                          ChoiceChip(
                              label: Text('Band ${b.toStringAsFixed(1)}'),
                              selected: band == b,
                              onSelected: saving
                                  ? null
                                  : (_) => setState(() => band = b)),
                      ]),
                      if (band != null)
                        TextButton(
                            onPressed: saving
                                ? null
                                : () => setState(() => band = null),
                            child: const Text('Bỏ mục tiêu IELTS')),
                      const SizedBox(height: 12),
                      if (minutes == null)
                        const Text('Chọn thời gian học mỗi ngày để lưu.'),
                      if (failed)
                        Semantics(
                            liveRegion: true,
                            child: Text(
                                'Chưa lưu được mục tiêu. Lựa chọn của bạn vẫn còn ở đây.',
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.error))),
                      FilledButton(
                          onPressed: saving || minutes == null ? null : _save,
                          child: Text(saving
                              ? 'Đang lưu…'
                              : failed
                                  ? 'Thử lại'
                                  : 'Lưu mục tiêu'))
                    ]))));
  }
}
