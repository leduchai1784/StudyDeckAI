import 'package:flutter/material.dart';

import '../../../../app/routes/study_time_tracking.dart';
import '../../../../app/theme.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../services/listening_service.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../data/listening_full_exam_repository.dart';
import '../models/listening_full_exam.dart';
import '../models/listening_test_model.dart';
import 'listening_full_exam_screen.dart';
import 'listening_test_screen.dart';

class CambridgeTestsListScreen extends StatefulWidget {
  final int volume;
  final List<ListeningTest> tests;
  final bool loadCatalogParts;

  const CambridgeTestsListScreen({
    super.key,
    required this.volume,
    required this.tests,
    this.loadCatalogParts = false,
  });

  @override
  State<CambridgeTestsListScreen> createState() => _CambridgeTestsListScreenState();
}

class _CambridgeTestsListScreenState extends State<CambridgeTestsListScreen> {
  bool _openingPractice = false;
  late UserLease _lease;
  int _metadataEpoch = 0;
  Map<String, List<int>> _catalogParts = const {};

  @override
  void initState() {
    super.initState();
    _lease = UserScope.instance.capture();
    UserScope.instance.addListener(_ownerChanged);
    _loadMetadata();
  }

  @override
  void didUpdateWidget(covariant CambridgeTestsListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.volume != widget.volume ||
        oldWidget.tests != widget.tests ||
        oldWidget.loadCatalogParts != widget.loadCatalogParts) {
      _loadMetadata();
    }
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_ownerChanged);
    ++_metadataEpoch;
    super.dispose();
  }

  void _ownerChanged() {
    if (!mounted || _lease.isCurrent) return;
    _lease = UserScope.instance.capture();
    ++_metadataEpoch;
    setState(() => _catalogParts = const {});
  }

  Future<void> _loadMetadata() async {
    final epoch = ++_metadataEpoch;
    _catalogParts = const {};
    if (!widget.loadCatalogParts || !_lease.isCurrent) return;
    final lease = _lease;
    final volume = widget.volume;
    final ids = widget.tests
        .where((test) => test.sections.isEmpty)
        .map((test) => test.id)
        .toList(growable: false);
    final parts = await ListeningService.effective.fetchCatalogParts(ids);
    if (!mounted || !lease.isCurrent || !identical(lease, _lease) ||
        epoch != _metadataEpoch || volume != widget.volume) {
      return;
    }
    setState(() => _catalogParts = parts);
  }

  String _title(ListeningTest test) {
    final match = RegExp(r'^cam(\d+)_test(\d+)$').firstMatch(test.id);
    if (match != null && int.tryParse(match.group(1)!) == widget.volume) {
      final number = int.tryParse(match.group(2)!);
      if (number != null && number > 0) return 'Test $number';
    }
    return test.title.trim().isNotEmpty ? test.title : 'Bài nghe';
  }

  String _parts(ListeningTest test) {
    final numbers = test.sections.isEmpty
        ? _catalogParts[test.id] ?? const <int>[]
        : (test.sections.map((s) => s.partNumber).toSet().toList()..sort());
    // A declared question total or common IELTS format cannot prove that
    // four Parts are available; use only fetched section-number identities.
    if (numbers.isEmpty ||
        (test.sections.isNotEmpty && numbers.length != test.sections.length) ||
        numbers.first < 1 || numbers.last > 4) {
      return 'Số Part chưa xác minh';
    }
    if (numbers.length == 1) return 'Part ${numbers.single}';
    if (numbers.last - numbers.first + 1 == numbers.length) {
      return 'Part ${numbers.first}–${numbers.last}';
    }
    return 'Part ${numbers.join(', ')}';
  }

  String _questions(ListeningTest test) {
    final count = test.totalQuestions;
    return count > 0 ? '$count câu hỏi' : 'Số câu chưa xác minh';
  }

  Future<void> _openPractice(ListeningTest test) async {
    if (_openingPractice || !mounted || !_lease.isCurrent) return;
    final lease = _lease;
    _openingPractice = true;
    try {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        settings: activeStudyRouteSettings,
        builder: (_) => ListeningTestScreen(
          test: test, isRealTest: false, launchLease: lease,
        ),
      ));
    } finally {
      _openingPractice = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.backgroundOf(context),
        appBar: AppBar(
          leading: const AppBackButton(),
          title: Text(widget.volume <= 0
              ? 'Bài nghe'
              : 'Cambridge IELTS ${widget.volume}'),
        ),
        body: ResponsiveContent(
          child: SafeArea(
            child: SingleChildScrollView(
              key: PageStorageKey('listening-tests-${widget.volume}'),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.tests.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text('Chưa có đề nghe.', textAlign: TextAlign.center),
                    )
                  else
                    for (final test in widget.tests) ...[
                      _buildTestCard(context, test),
                      const SizedBox(height: 12),
                    ],
                ],
              ),
            ),
          ),
        ),
      );

  Widget _buildTestCard(BuildContext context, ListeningTest test) {
    final typography = Theme.of(context).textTheme;
    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: LearnHub.sky,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(_title(test),
              style: typography.titleMedium?.copyWith(color: LearnHub.ink)),
        ),
        const SizedBox(height: 5),
        Text(_parts(test), style: typography.bodySmall),
        Text(_questions(test), style: typography.bodySmall),
      ],
    );
    final practice = FilledButton(
      key: ValueKey('listening-practice-${test.id}'),
      onPressed: () => _openPractice(test),
      child: const Text('Luyện nghe'),
    );
    return Container(
      key: ValueKey('listening-test-${test.id}'),
      padding: const EdgeInsets.all(12),
      decoration: LearnHub.surface(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            if (constraints.maxWidth < 300 || scale > 1.3) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [labels, const SizedBox(height: 8), practice],
              );
            }
            return Row(
              children: [
                Expanded(child: labels),
                const SizedBox(width: 10),
                practice,
              ],
            );
          }),
          // Keep the separate, existing authenticated availability gate. The
          // ordinary 'Luyện nghe' action is reference-only, never a scored test.
          if (test.id == ListeningFullExam.candidate)
            _ListeningScoredEntry(key: ValueKey(test.id), title: test.title),
        ],
      ),
    );
  }
}

/// No scoreable CTA until the current learner's exact server release is
/// available. Public reference cards and their practice route are unchanged.
class _ListeningScoredEntry extends StatefulWidget {
  const _ListeningScoredEntry({super.key, required this.title});
  final String title;

  @override
  State<_ListeningScoredEntry> createState() => _ListeningScoredEntryState();
}

class _ListeningScoredEntryState extends State<_ListeningScoredEntry> {
  late Future<ListeningFullExamRepository?> _ready;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_ownerChanged);
    _ready = _check();
  }

  Future<ListeningFullExamRepository?> _check() async {
    if (UserScope.instance.owner == null) return null;
    try {
      final repository = ListeningFullExamRepository(ListeningService.effective.client);
      if (await repository.available() && repository.lease.isCurrent) {
        return repository;
      }
    } catch (_) {
      // Older backend or unavailable account: reference-only.
    }
    return null;
  }

  void _ownerChanged() {
    if (!mounted) return;
    final next = _check();
    setState(() {
      _ready = next;
    });
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_ownerChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ListeningFullExamRepository?>(
        future: _ready,
        builder: (context, snapshot) {
          final repository = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done ||
              repository == null || !repository.lease.isCurrent) {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  if (!repository.lease.isCurrent) return;
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    settings: activeStudyRouteSettings,
                    builder: (_) => ListeningFullExamScreen(
                      title: widget.title,
                      repository: repository,
                    ),
                  ));
                },
                child: const Text('Làm bài chấm điểm (40 câu)'),
              ),
            ),
          );
        },
      );
}
