import '../../../../core/storage/user_scope.dart';
import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/learn_hub.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../data/writing_translation_repository.dart';
import '../models/writing_translation_model.dart';
import 'writing_translation_topics_screen.dart';

class WritingTranslationHubScreen extends StatefulWidget {
  final int initialStep;
  final WritingTranslationRepository? repository;

  const WritingTranslationHubScreen({
    super.key,
    this.initialStep = 1,
    this.repository,
  });

  @override
  State<WritingTranslationHubScreen> createState() =>
      _WritingTranslationHubScreenState();
}

class _WritingTranslationHubScreenState
    extends State<WritingTranslationHubScreen> {
  final _lease = UserScope.instance.capture();
  late final _repository =
      widget.repository ?? WritingTranslationRepository.instance;
  final _completedCounts = <int, int?>{};
  final _totalCounts = <int, int>{};
  final _topicCounts = <int, int>{};
  bool _loading = true;
  bool _failed = false;
  bool _opening = false;
  bool _refreshing = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _lease.scope.addListener(_scopeChanged);
    _loadProgress();
  }

  @override
  void dispose() {
    _lease.scope.removeListener(_scopeChanged);
    super.dispose();
  }

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    setState(() {
      _completedCounts.clear();
      _totalCounts.clear();
      _topicCounts.clear();
    });
  }

  Future<void> _loadProgress() async {
    if (!mounted || !_lease.isCurrent) return;
    final generation = ++_loadGeneration;
    final preserve = _topicCounts.isNotEmpty;
    setState(() {
      _loading = !preserve;
      _refreshing = preserve && _lease.owner != null;
      _failed = false;
    });
    final comp = <int, int?>{};
    final tot = <int, int>{};
    final topics = <int, int>{};
    try {
      for (final meta in WritingTranslationStepMeta.allSteps) {
        final list = await _repository.getExercisesByStep(meta.step);
        var done = 0;
        var progressAvailable = _lease.owner != null;
        var total = 0;
        for (final exercise in list) {
          total += exercise.sentences.length;
          if (progressAvailable) {
            try {
              final saved = await _repository.getCompletedSentenceIndices(
                  exercise.exerciseId, strict: true);
              done += saved
                  .where((index) => index < exercise.sentences.length)
                  .length;
            } catch (_) {
              progressAvailable = false;
            }
          }
          if (!mounted || !_lease.isCurrent || generation != _loadGeneration) {
            return;
          }
        }
        comp[meta.step] = progressAvailable ? done : null;
        tot[meta.step] = total;
        topics[meta.step] = list.length;
      }
      if (mounted && _lease.isCurrent && generation == _loadGeneration) {
        setState(() {
          _completedCounts
            ..clear()
            ..addAll(comp);
          _totalCounts
            ..clear()
            ..addAll(tot);
          _topicCounts
            ..clear()
            ..addAll(topics);
          _loading = false;
          _refreshing = false;
        });
      }
    } catch (_) {
      if (mounted && _lease.isCurrent && generation == _loadGeneration) {
        setState(() {
          _failed = !preserve;
          _loading = false;
          _refreshing = false;
          if (preserve) {
            for (final step in _topicCounts.keys) {
              _completedCounts[step] = null;
            }
          }
        });
      }
    }
  }

  Future<void> _open(WritingTranslationStepMeta meta) async {
    if (_opening || !_lease.isCurrent) return;
    _opening = true;
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => WritingTranslationTopicsScreen(
            stepMeta: meta,
            repository: _repository,
          ),
        ),
      );
    } finally {
      _opening = false;
      if (mounted && _lease.isCurrent) await _loadProgress();
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        leading: const AppBackButton(),
        title: const Text('Luyện Dịch IELTS'),
      ),
      body: !_lease.isCurrent
          ? const Center(child: Text('Phiên học đã kết thúc vì tài khoản thay đổi.'))
          : _loading
              ? const Center(child: CustomLoading())
              : _failed
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text('Chưa tải được nội dung luyện dịch.'),
                        TextButton(
                            onPressed: _loadProgress,
                            child: const Text('Thử lại')),
                      ]),
                    )
                  : ResponsiveContent(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('5 bước luyện dịch', style: type.titleMedium),
                            const SizedBox(height: AppSpace.s4),
                            Text(
                              '${_topicCounts.values.fold(0, (a, b) => a + b)} chủ đề · '
                              '${_totalCounts.values.fold(0, (a, b) => a + b)} mục dịch',
                              style: type.bodySmall,
                            ),
                            if (_lease.owner != null &&
                                _completedCounts.values.any((v) => v == null))
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: _loadProgress,
                                  child: const Text('Thử lại tiến độ'),
                                ),
                              ),
                            const SizedBox(height: AppSpace.s12),
                            for (final meta in WritingTranslationStepMeta.allSteps)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _stepCard(meta),
                              ),
                          ],
                        ),
                      ),
                    ),
    );
  }

  Widget _stepCard(WritingTranslationStepMeta meta) {
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final done = _completedCounts[meta.step];
    final total = _totalCounts[meta.step] ?? 0;
    final count = _topicCounts[meta.step] ?? 0;
    final tint = switch (meta.step) {
      1 => LearnHub.sky,
      2 => LearnHub.mint,
      3 => LearnHub.gold,
      4 => LearnHub.sky,
      _ => LearnHub.peach,
    };
    return Semantics(
      button: true,
      child: DecoratedBox(
        decoration: LearnHub.surface(context, radius: AppRadius.card),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.card),
            onTap: count > 0 ? () => _open(meta) : null,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: LearnHub.surface(
                          context, color: tint, radius: 9, depth: 0),
                      child: Text('${meta.step}',
                          style: type.titleMedium?.copyWith(color: LearnHub.ink)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(meta.title, style: type.titleSmall),
                          Text('$count chủ đề · $total ${meta.unitLabel}',
                              style: type.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right_rounded,
                        color: colors.onSurfaceVariant),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                    _refreshing
                        ? 'Đang cập nhật tiến độ'
                        : done != null
                        ? 'Khớp mẫu đã lưu $done/$total'
                        : _lease.owner == null
                            ? 'Không lưu tiến độ ở chế độ khách'
                            : 'Chưa đọc được tiến độ',
                    style: type.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                  ),
                  if (total > 0) ...[
                    const SizedBox(height: 6),
                    if (done == null)
                      const SizedBox(height: 5)
                    else
                    LinearProgressIndicator(
                      value: (done / total).clamp(0.0, 1.0).toDouble(),
                      minHeight: 5,
                      semanticsLabel: 'Khớp mẫu đã lưu $done trên $total',
                      backgroundColor: colors.surfaceContainerHighest,
                      color: colors.primary,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
