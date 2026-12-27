import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/learn_hub.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../data/writing_translation_repository.dart';
import '../models/writing_translation_model.dart';
import 'writing_translation_practice_screen.dart';

class WritingTranslationTopicsScreen extends StatefulWidget {
  final WritingTranslationStepMeta stepMeta;
  final Future<List<WritingTranslationExercise>> Function(int step)?
      loadExercises;
  final WritingTranslationRepository? repository;

  const WritingTranslationTopicsScreen({
    super.key,
    required this.stepMeta,
    this.loadExercises,
    this.repository,
  });

  @override
  State<WritingTranslationTopicsScreen> createState() =>
      _WritingTranslationTopicsScreenState();
}

class _WritingTranslationTopicsScreenState
    extends State<WritingTranslationTopicsScreen> {
  final _lease = UserScope.instance.capture();
  late final _repository =
      widget.repository ?? WritingTranslationRepository.instance;
  final _search = TextEditingController();
  bool _isLoading = true;
  bool _failed = false;
  bool _opening = false;
  bool _refreshing = false;
  int _loadGeneration = 0;
  List<WritingTranslationExercise> _exercises = [];
  Map<String, int?> _completedCounts = {};

  @override
  void initState() {
    super.initState();
    _lease.scope.addListener(_scopeChanged);
    _loadExercises();
  }

  @override
  void dispose() {
    _lease.scope.removeListener(_scopeChanged);
    _search.dispose();
    super.dispose();
  }

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    setState(() {
      _exercises = [];
      _completedCounts = {};
      _search.clear();
    });
  }

  Future<void> _loadExercises() async {
    if (!mounted || !_lease.isCurrent) return;
    final generation = ++_loadGeneration;
    final preserve = _exercises.isNotEmpty;
    setState(() {
      _isLoading = !preserve;
      _refreshing = preserve && _lease.owner != null;
      _failed = false;
    });
    try {
      final list = await (widget.loadExercises ??
              _repository.getExercisesByStep)(widget.stepMeta.step);
      final counts = <String, int?>{};
      for (final exercise in list) {
        int? count;
        if (_lease.owner != null) {
          try {
            final saved = await _repository.getCompletedSentenceIndices(
                exercise.exerciseId, strict: true);
            count = saved
                .where((index) => index < exercise.sentences.length)
                .length;
          } catch (_) {
            // The lesson remains accessible; never show a false zero.
          }
        }
        if (!mounted || !_lease.isCurrent || generation != _loadGeneration) {
          return;
        }
        counts[exercise.exerciseId] = count;
      }
      if (mounted && _lease.isCurrent && generation == _loadGeneration) {
        setState(() {
          _exercises = list;
          _completedCounts = counts;
          _isLoading = false;
          _refreshing = false;
        });
      }
    } catch (_) {
      if (mounted && _lease.isCurrent && generation == _loadGeneration) {
        setState(() {
          _isLoading = false;
          _refreshing = false;
          _failed = !preserve;
          if (preserve) {
            _completedCounts = {for (final ex in _exercises) ex.exerciseId: null};
          }
        });
      }
    }
  }

  Future<void> _open(WritingTranslationExercise exercise) async {
    if (_opening || !_lease.isCurrent || exercise.sentences.isEmpty) return;
    _opening = true;
    FocusScope.of(context).unfocus();
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          settings: activeStudyRouteSettings,
          builder: (_) => WritingTranslationPracticeScreen(
              exercise: exercise, repository: _repository, launchLease: _lease),
        ),
      );
    } finally {
      _opening = false;
      if (mounted && _lease.isCurrent) await _loadExercises();
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = widget.stepMeta;
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final query = _search.text.trim().toLowerCase();
    final visible = _exercises.where((exercise) =>
        exercise.title.toLowerCase().contains(query) ||
        exercise.topic.en.toLowerCase().contains(query)).toList();
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: colors.surface,
        leading: const AppBackButton(),
        title: Text(meta.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: !_lease.isCurrent
          ? const Center(child: Text('Phiên học đã kết thúc vì tài khoản thay đổi.'))
          : ResponsiveContent(
              child: _isLoading
                  ? const Center(child: CustomLoading())
                  : _failed
                      ? Center(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            const Text('Chưa tải được bài luyện dịch.'),
                            TextButton(
                                onPressed: _loadExercises,
                                child: const Text('Thử lại')),
                          ]),
                        )
                      : _exercises.isEmpty
                          ? const Center(child: Text('Chưa có bài luyện dịch.'))
                          : SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TextField(
                                    controller: _search,
                                    onChanged: (_) => setState(() {}),
                                    decoration: InputDecoration(
                                      hintText: 'Tìm chủ đề',
                                      prefixIcon: const Icon(Icons.search_rounded),
                                      suffixIcon: query.isNotEmpty
                                          ? IconButton(
                                              tooltip: 'Xóa tìm kiếm',
                                              onPressed: () => setState(_search.clear),
                                              icon: const Icon(Icons.close_rounded),
                                            )
                                          : null,
                                      filled: true,
                                      fillColor: colors.surface,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                            AppRadius.input),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: AppSpace.s12),
                                  Text('${visible.length}/${_exercises.length} chủ đề',
                                      style: type.bodySmall),
                                  if (_lease.owner != null &&
                                      _completedCounts.values.any((v) => v == null))
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton(
                                        onPressed: _loadExercises,
                                        child: const Text('Thử lại tiến độ'),
                                      ),
                                    ),
                                  const SizedBox(height: AppSpace.s12),
                                  if (visible.isEmpty)
                                    const Text('Không tìm thấy chủ đề phù hợp.')
                                  else
                                    for (final exercise in visible)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 12),
                                        child: _exerciseCard(
                                            exercise, _exercises.indexOf(exercise) + 1),
                                      ),
                                ],
                              ),
                            ),
            ),
    );
  }

  Widget _exerciseCard(WritingTranslationExercise exercise, int index) {
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final done = _completedCounts[exercise.exerciseId];
    final total = exercise.sentences.length;
    final complete = done != null && total > 0 && done >= total;
    return Semantics(
      button: true,
      child: DecoratedBox(
        decoration: LearnHub.surface(context, radius: AppRadius.card),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.card),
            onTap: total > 0 ? () => _open(exercise) : null,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: LearnHub.surface(context,
                          color: complete ? LearnHub.mint : LearnHub.sky,
                          radius: 8, depth: 0),
                      child: Text('$index',
                          style: type.titleSmall?.copyWith(color: LearnHub.ink)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(exercise.title, style: type.titleSmall),
                          Text('$total ${exercise.unitLabel} dịch',
                              style: type.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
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
                      style: type.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant)),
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
