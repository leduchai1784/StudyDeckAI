import 'dart:async';

import '../../../core/widgets/custom_loading.dart';
import '../../../core/storage/user_scope.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../../models/vocabulary_completeness.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/flashcard_progress_service.dart';
import '../topic_flashcard_entry.dart';
import '../vocabulary_topic_launch.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/learn_hub.dart';

import 'ielts_vocabulary_topic_card.dart';
import 'learning_module_icons.dart';
import 'vocabulary_progress_indicator.dart';

typedef _CefrProgress = ({String label, ({int reviewed, int total})? counts});

/// Selecting a topic opens the existing typed detail route. CEFR rows hydrate
/// only verified progress counts, not a copy of the deck payload.
class VocabularyCatalogBrowser extends StatefulWidget {
  const VocabularyCatalogBrowser({super.key, required this.cefr, this.catalog});
  final bool cefr;
  final CloudLearningCatalog? catalog;
  @override
  State<VocabularyCatalogBrowser> createState() =>
      _VocabularyCatalogBrowserState();
}

class _VocabularyCatalogBrowserState extends State<VocabularyCatalogBrowser> {
  late VocabularyCollection _collection;
  CloudLearningCatalog get _catalog =>
      widget.catalog ?? CloudLearningCatalog.instance;
  final _scroll = ScrollController();
  final _ieltsReads = IeltsTopicReadQueue();
  final _items = <VocabularyTopicSummary>[];
  bool _loading = true;
  bool _restartRequired = false;
  String? _error, _release;
  int? _next;
  int _total = 0, _revision = 0;
  final _counts = <String, _CefrProgress>{};
  final _queuedCounts = <String, VocabularyTopicSummary>{};
  bool _loadingCounts = false;
  int? _countsGeneration;
  bool? _wasCurrent;
  VocabularyTopicSummary? _lastVisitedCefr;
  bool _openingTopicEntry = false;

  bool _reserveTopicEntry() {
    if (!mounted || _openingTopicEntry) return false;
    final router = GoRouter.of(context);
    final source = GoRouterState.of(context).matchedLocation;
    if (router.routerDelegate.currentConfiguration.last.matchedLocation !=
        source) {
      return false;
    }
    // The first visible catalog tile owns the outgoing frame. This also
    // prevents a competing IELTS card from opening a different topic.
    _openingTopicEntry = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openingTopicEntry = false;
    });
    return true;
  }

  void _openCefrEntry(VocabularyTopicSummary topic) {
    if (!_reserveTopicEntry()) return;
    // The CEFR loader replaces itself with the study screen. A second tap
    // must not leave an extra loader behind when the learner returns.
    _lastVisitedCefr = topic;
    GoRouter.of(context).push<void>('/ielts-topic',
        extra: VocabularyTopicLaunch(topic, UserScope.instance.capture()));
  }

  Future<bool> _openIeltsEntry(VocabularyTopicSummary topic) async {
    if (!_reserveTopicEntry()) return false;
    // The loader can replace itself with the flashcard route. Waiting on
    // the old route's completer can never release the original card after
    // one Back. Observe the actual route return instead.
    unawaited(GoRouter.of(context).push<void>('/ielts-topic',
        extra: VocabularyTopicLaunch(topic, UserScope.instance.capture())));
    return true;
  }

  void _accountChanged() {
    if (!mounted || !widget.cefr) return;
    setState(_counts.clear);
    _queuedCounts.clear();
    _queueCounts(_items);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context);
    final returned = current == true && _wasCurrent == false;
    _wasCurrent = current;
    final topic = _lastVisitedCefr;
    if (returned && topic != null) {
      _lastVisitedCefr = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.cefr && _items.contains(topic)) {
          setState(() => _counts.remove(topic.lessonId));
          _queueCounts([topic]);
        }
      });
    }
  }

  void _queueCounts(Iterable<VocabularyTopicSummary> topics) {
    if (!mounted || !widget.cefr || UserScope.instance.owner == null) return;
    for (final topic in topics) {
      if (topic.cefrLevel != null && topic.collection.isCefr) {
        _queuedCounts[topic.lessonId] = topic;
      }
    }
    _drainCounts();
  }

  Future<void> _drainCounts() async {
    if (_loadingCounts) return;
    _loadingCounts = true;
    try {
      // One detail hydration at a time. Direct navigation always remains
      // available and shares the production catalog's in-flight request.
      while (mounted && _queuedCounts.isNotEmpty) {
        final entry = _queuedCounts.entries.first;
        _queuedCounts.remove(entry.key);
        final lease = UserScope.instance.capture();
        if (lease.owner == null) break;
        final revision = _revision;
        final summary = entry.value;
        final level = summary.cefrLevel!;
        String label;
        ({int reviewed, int total})? counts;
        try {
          final topic = await _catalog
              .vocabularyTopic(summary)
              .timeout(const Duration(seconds: 12));
          if (!mounted || !lease.isCurrent || revision != _revision) continue;
          if (topic['id'] != level) {
            throw const FormatException('Unexpected deck');
          }
          final words = (topic['words'] as List).cast<Map<String, dynamic>>();
          if (isVocabularyTopicPreview(topic)) {
            label = 'Chỉ xem trước';
          } else if (words.isEmpty) {
            label = 'Chưa có từ vựng';
          } else {
            final ids = words.map((word) => word['id'] as int).toSet();
            final stats = await FlashcardProgressService()
                .getCardStats(level, strict: true);
            final reviewed =
                ids.where((id) => stats[id]?.lastReviewedAt != null).length;
            label = '$reviewed/${ids.length} từ đã học';
            if (ids.isNotEmpty) counts = (reviewed: reviewed, total: ids.length);
          }
        } catch (_) {
          label = 'Chưa xác định tiến độ';
        }
        if (mounted && lease.isCurrent && revision == _revision) {
          setState(() {
            _countsGeneration = lease.generation;
            _counts[entry.key] = (label: label, counts: counts);
          });
        }
      }
    } finally {
      _loadingCounts = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _collection = widget.cefr
        ? VocabularyCollection.cefr
        : VocabularyCollection.expandedTopic;
    _scroll.addListener(_loadNearEnd);
    UserScope.instance.addListener(_accountChanged);
    _load(reset: true);
  }

  @override
  void didUpdateWidget(covariant VocabularyCatalogBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cefr != widget.cefr || oldWidget.catalog != widget.catalog) {
      _collection = widget.cefr
          ? VocabularyCollection.cefr
          : VocabularyCollection.expandedTopic;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      _load(reset: true);
    }
  }

  @override
  void dispose() {
    _revision++;
    UserScope.instance.removeListener(_accountChanged);
    _queuedCounts.clear();
    _scroll.dispose();
    super.dispose();
  }

  void _loadNearEnd() {
    if (_scroll.hasClients &&
        _scroll.position.extentAfter < 180 &&
        !_loading &&
        _error == null &&
        _next != null) {
      _load();
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading && !reset) return;
    if (!reset && _next == null) return;
    final revision = reset ? ++_revision : _revision;
    final collection = _collection;
    final offset = reset ? 0 : _next!;
    setState(() {
      _loading = true;
      _error = null;
      _restartRequired = false;
      if (reset) {
        _items.clear();
        _queuedCounts.clear();
        _counts.clear();
        _lastVisitedCefr = null;
        _next = null;
        _release = null;
        _total = 0;
      }
    });
    try {
      final page = await (widget.cefr
              ? _catalog.combinedCefrPage(offset: offset)
              : _catalog.vocabularyPage(collection, offset: offset))
          .timeout(const Duration(seconds: 30));
      if (!mounted || revision != _revision) return;
      final known = _items.map((item) => item.lessonId).toSet();
      if ((_release != null && _release != page.releaseDescription) ||
          page.items.any((item) => known.contains(item.lessonId))) {
        _restartRequired = true;
        throw const FormatException('Catalog changed during paging');
      }
      setState(() {
        _items.addAll(page.items);
        _release = page.releaseDescription;
        _total = page.totalTopics;
        _next = page.nextOffset;
      });
      _queueCounts(page.items);
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(
          () => _error = 'Không thể tải danh sách từ vựng. Vui lòng thử lại.',
        );
      }
    } finally {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  _CefrProgress _cefrProgress(VocabularyTopicSummary topic) {
    final scope = UserScope.instance;
    if (topic.cefrLevel == null || scope.owner == null) {
      return (label: 'Chưa xác định tiến độ', counts: null);
    }
    return (_countsGeneration == scope.generation
            ? _counts[topic.lessonId]
            : null) ??
        (label: 'Đang tải tiến độ…', counts: null);
  }

  static (String, Color) _cefrAppearance(String? level) => switch (level) {
        'A1' => ('Trình độ căn bản', const Color(0xFFF7D0DB)),
        'A2' => ('Trình độ sơ cấp', const Color(0xFFBEDDFF)),
        'B1' => ('Trình độ trung cấp', const Color(0xFFFFE39A)),
        'B2' => ('Trình độ trung cao cấp', const Color(0xFFFFC197)),
        'C1' => ('Trình độ cao cấp', const Color(0xFF91DCCF)),
        'C2' => ('Trình độ thành thạo', const Color(0xFFD9CCFA)),
        _ => ('Từ vựng theo cấp độ', LearnHub.mint),
      };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) =>
            _buildList(context, constraints.maxHeight),
      );

  Widget _buildList(BuildContext context, double viewportHeight) {
    final pagePadding = AppSpace.pagePadding(MediaQuery.sizeOf(context).width);
    const levelBadgeHeight = 36.0;
    const levelGap = AppSpace.s12;
    const footerHeight = 16.0;
    final fillLevels = widget.cefr &&
        !_loading &&
        _error == null &&
        _next == null &&
        _items.length == cefrLevels.length &&
        viewportHeight.isFinite;
    // Reserve a little more breathing room for the verified progress bar
    // without reducing the six full-height card labels/badges.
    final cardGap = fillLevels ? AppSpace.s8 : levelGap;
    final minLevelHeight = fillLevels
        ? ((viewportHeight -
                        2 * pagePadding -
                        levelBadgeHeight -
                        AppSpace.s16 -
                        footerHeight) /
                    _items.length -
                levelGap)
            .clamp(0.0, 144.0)
            .toDouble()
        : 0.0;
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView.builder(
        key: ValueKey(_collection),
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(pagePadding),
        itemCount: _items.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            if (widget.cefr) {
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.s16),
                child: Row(children: [
                  Container(
                    width: levelBadgeHeight,
                    height: levelBadgeHeight,
                    decoration: LearnHub.surface(context,
                        color: LearnHub.mint, radius: 10, depth: 0),
                    child: const Icon(cefrVocabularyIcon,
                        size: 19, color: LearnHub.ink),
                  ),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Text('Từ vựng CEFR',
                        style: Theme.of(context).textTheme.headlineSmall),
                  ),
                ]),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Khám phá chủ đề',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpace.s8),
                Text(
                  'Chọn chủ đề để xem từ hoặc học bộ thẻ khi có sẵn.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpace.s16),
                if (!_loading || _items.isNotEmpty) Text('$_total chủ đề'),
                const SizedBox(height: AppSpace.s16),
              ],
            );
          }
          if (index == _items.length + 1) {
            if (_loading) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CustomLoading()),
              );
            }
            if (_error != null) {
              return LearningStatePanel(
                kind: LearningStateKind.error,
                message: _error,
                onRetry: () => _load(reset: _items.isEmpty || _restartRequired),
              );
            }
            if (_items.isEmpty) {
              return LearningStatePanel(
                kind: LearningStateKind.empty,
                title: widget.cefr
                    ? 'Chưa có cấp độ trong bộ từ vựng'
                    : 'Chưa có chủ đề trong bộ này',
                message: widget.cefr
                    ? 'Tải lại để cập nhật bộ từ vựng CEFR.'
                    : 'Tải lại để cập nhật danh sách chủ đề IELTS.',
                onRetry: () => _load(reset: true),
              );
            }
            return _next == null
                ? const SizedBox(height: footerHeight)
                : OutlinedButton(
                    onPressed: () => _load(),
                    child: Text(
                      widget.cefr ? 'Tải thêm cấp độ' : 'Tải thêm chủ đề',
                    ),
                  );
          }
          final topic = _items[index - 1];
          final (difficulty, accent) = _cefrAppearance(topic.cefrLevel);
          final progress = _cefrProgress(topic);
          final counts = progress.counts;
          return Padding(
            padding: EdgeInsets.only(bottom: cardGap, right: 3),
            child: !widget.cefr
                ? IeltsVocabularyTopicCard(
                    key: ValueKey((topic.lessonId, topic.releaseDescription)),
                    summary: topic,
                    catalog: _catalog,
                    reads: _ieltsReads,
                    onOpenDetails: _openIeltsEntry,
                  )
                : ConstrainedBox(
                    constraints: BoxConstraints(minHeight: minLevelHeight),
                    child: HubTile(
                      icon: Icons.menu_book_rounded,
                      badgeLabel: widget.cefr ? topic.cefrLevel : null,
                      prominent: minLevelHeight >= 80,
                      title: topic.cefrLevel != null ? difficulty : topic.title,
                      description: progress.label,
                      tint: accent,
                      footer: counts == null
                          ? null
                          : VocabularyProgressIndicator(
                              reviewed: counts.reviewed,
                              total: counts.total,
                              label: topic.cefrLevel!,
                            ),
                      onTap: () => _openCefrEntry(topic),
                    ),
                  ),
          );
        },
      ),
    );
  }
}
