import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;

import '../../../../app/theme.dart';
import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../core/widgets/custom_loading.dart';
import '../../../../services/listening_service.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../data/listening_original_practice.dart';
import '../models/listening_test_model.dart';
import 'cambridge_tests_list_screen.dart';
import 'listening_test_screen.dart';

class ListeningHubScreen extends StatefulWidget {
  const ListeningHubScreen({super.key, this.originalSpeechFactory,
    this.originalAudioFactory, this.archivedFixtureIds = const []});

  @visibleForTesting
  final List<String> archivedFixtureIds;

  /// Injectable media boundary used for deterministic widget checks.
  final ListeningReferenceSpeech Function()? originalSpeechFactory;
  final ListeningReferenceAudio Function()? originalAudioFactory;

  @override
  State<ListeningHubScreen> createState() => _ListeningHubScreenState();
}

class _ListeningHubScreenState extends State<ListeningHubScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  List<ListeningTest> _allTests = const [];
  bool _isLoading = true;
  bool _openingVolume = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadTests();
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _loadTests({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      if (forceRefresh) ListeningService.effective.clearCache();
      final tests = await ListeningService.effective
          .fetchTests(forceRefresh: forceRefresh);
      if (mounted) {
        setState(() {
          _allTests = tests;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không thể tải danh sách bài nghe từ máy chủ.';
          _isLoading = false;
        });
      }
    }
  }

  bool _matchesVolume(int volume, List<ListeningTest> tests) {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return true;
    final compact = query.replaceAll(RegExp(r'\s+'), '');
    return 'cambridge ielts $volume'.contains(query) ||
        'cam$volume'.contains(compact) ||
        tests.any((test) =>
            test.title.toLowerCase().contains(query) ||
            test.id.toLowerCase().contains(compact));
  }

  Future<void> _openFromSearch(MaterialPageRoute<void> route) async {
    if (_openingVolume || !mounted) return;
    setState(() => _openingVolume = true);
    // Avoid restoring the search's keyboard focus when returning from a
    // book. Preserve the query; only an intentional tap reopens the IME.
    _searchFocus.unfocus(disposition: UnfocusDisposition.scope);
    _searchFocus.canRequestFocus = false;
    FocusScope.of(context).unfocus();
    try {
      await Navigator.of(context).push(route);
      // The push future resolves when popping starts, not when the covered
      // route has finished restoring its focus scope.
      await route.completed;
    } finally {
      if (mounted) {
        _searchFocus.unfocus(disposition: UnfocusDisposition.scope);
        setState(() => _openingVolume = false);
        _searchFocus.canRequestFocus = true;
      }
    }
  }

  Future<void> _openVolume(int volume, List<ListeningTest> tests) =>
      _openFromSearch(MaterialPageRoute<void>(
        builder: (_) => CambridgeTestsListScreen(
          volume: volume, tests: tests, loadCatalogParts: true),
      ));

  Future<void> _openOriginal(String sourceId) {
    final lease = UserScope.instance.capture();
    return _openFromSearch(MaterialPageRoute<void>(
      settings: activeStudyRouteSettings,
      builder: (_) => ListeningTestScreen.original(
        launchLease: lease,
        speechFactory: widget.originalSpeechFactory,
        audioFactory: widget.originalAudioFactory,
        sourceId: sourceId,
      ),
    ));
  }

  bool _matchesOriginal(String sourceId) {
    final query = _search.text.trim().toLowerCase();
    final title = ListeningOriginalPractice.sourceTitles[sourceId]!.toLowerCase();
    return query.isEmpty || '$title 40 câu bản đọc máy'.contains(query);
  }

  @override
  Widget build(BuildContext context) {
    // Keep original machine-read practice visibly distinct from Cambridge
    // book groups and never substitute it for any stored exam.
    final cambridgeVolumes = <int, List<ListeningTest>>{};
    for (final test in _allTests) {
      int? volume = test.bookSeries;
      if (volume == null) {
        final match = RegExp(r'^cam(\d+)(?:_|$)').firstMatch(test.id);
        if (match != null) volume = int.tryParse(match.group(1)!);
      }
      if (volume != null && volume > 0) {
        cambridgeVolumes.putIfAbsent(volume, () => []).add(test);
      }
    }
    final sortedVolumes = cambridgeVolumes.keys.toList()..sort();
    final visibleVolumes = sortedVolumes
        .where((volume) => _matchesVolume(volume, cambridgeVolumes[volume]!))
        .toList(growable: false);

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Listening'),
      ),
      body: ResponsiveContent(
        child: SafeArea(
          child: SingleChildScrollView(
            key: const PageStorageKey('listening-books'),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const ValueKey('listening-book-search'),
                  controller: _search,
                  focusNode: _searchFocus,
                  canRequestFocus: !_openingVolume,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Tìm bộ đề',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Xóa từ khóa',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _search.clear();
                              setState(() {});
                            },
                          ),
                  ),
                ),
                const SizedBox(height: 16),
                for (final sourceId in kDebugMode ? widget.archivedFixtureIds : const <String>[])
                  if (ListeningOriginalPractice.sourceTitles.containsKey(sourceId) && _matchesOriginal(sourceId)) ...[
                    HubTile(
                      key: ValueKey(sourceId == ListeningOriginalPractice.id
                          ? 'listening-studydeck-original'
                          : 'listening-studydeck-original-02'),
                      icon: Icons.headphones_rounded,
                      title: ListeningOriginalPractice.sourceTitles[sourceId]!,
                      description: '4 Part · 40 câu có chấm · Đọc máy có sẵn',
                      tint: LearnHub.sky,
                      onTap: () => _openOriginal(sourceId),
                    ),
                    const SizedBox(height: 12),
                  ],
                Text('Đề thi Cambridge',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(child: CustomLoading()),
                  )
                else if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      children: [
                        Text(_errorMessage!, textAlign: TextAlign.center),
                        TextButton(
                          onPressed: () => _loadTests(forceRefresh: true),
                          child: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  )
                else if (visibleVolumes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      sortedVolumes.isEmpty
                          ? 'Chưa có bộ đề Cambridge.'
                          : 'Không tìm thấy bộ đề phù hợp.',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  for (final volume in visibleVolumes) ...[
                    HubTile(
                      key: ValueKey('listening-book-$volume'),
                      icon: Icons.menu_book_outlined,
                      title: 'Cambridge IELTS $volume',
                      description: '${cambridgeVolumes[volume]!.length} đề',
                      tint: LearnHub.sky,
                      onTap: () =>
                          _openVolume(volume, cambridgeVolumes[volume]!),
                    ),
                    const SizedBox(height: 12),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
