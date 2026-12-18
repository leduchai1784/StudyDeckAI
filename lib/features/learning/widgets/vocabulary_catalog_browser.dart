import '../../../core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../shared/widgets/learning_ui.dart';

/// Metadata pages only. Selecting a topic opens the existing topic viewer via
/// a typed reference; this list never owns a namespace of word payloads.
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
  final _items = <VocabularyTopicSummary>[];
  bool _loading = true;
  bool _restartRequired = false;
  String? _error, _release;
  int? _next;
  int _total = 0, _revision = 0;

  @override
  void initState() {
    super.initState();
    _collection = widget.cefr
        ? VocabularyCollection.cefr
        : VocabularyCollection.expandedTopic;
    _scroll.addListener(_loadNearEnd);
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
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(() =>
            _error = 'Không thể tải danh sách từ vựng. Vui lòng thử lại.');
      }
    } finally {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView.builder(
        key: ValueKey(_collection),
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(
            AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
        itemCount: _items.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.cefr ? 'Từ vựng theo trình độ' : 'Khám phá chủ đề',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: AppSpace.s8),
                Text(
                    widget.cefr
                        ? 'Chọn cấp độ phù hợp để khám phá từ vựng.'
                        : 'Chọn chủ đề để xem từ vựng, phiên âm và ví dụ.',
                    style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: AppSpace.s16),
                if (!_loading || _items.isNotEmpty)
                  Text('$_total ${widget.cefr ? 'cấp độ' : 'chủ đề'}'),
                const SizedBox(height: AppSpace.s16),
              ],
            );
          }
          if (index == _items.length + 1) {
            if (_loading) {
              return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CustomLoading()));
            }
            if (_error != null) {
              return LearningStatePanel(
                  kind: LearningStateKind.error,
                  message: _error,
                  onRetry: () =>
                      _load(reset: _items.isEmpty || _restartRequired));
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
                  onRetry: () => _load(reset: true));
            }
            return _next == null
                ? const SizedBox(height: 16)
                : OutlinedButton(
                    onPressed: () => _load(),
                    child: Text(
                        widget.cefr ? 'Tải thêm cấp độ' : 'Tải thêm chủ đề'));
          }
          final topic = _items[index - 1];
          return Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s8),
              child: Card(
                  child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.s16, vertical: AppSpace.s8),
                leading: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12)),
                    child: Icon(
                        widget.cefr
                            ? Icons.school_outlined
                            : Icons.menu_book_rounded,
                        color:
                            Theme.of(context).colorScheme.onPrimaryContainer)),
                title: Text(topic.title),
                subtitle: Text(widget.cefr
                    ? 'Từ vựng theo cấp độ'
                    : 'Từ vựng · Phiên âm · Ví dụ'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/ielts-topic', extra: topic),
              )));
        },
      ),
    );
  }
}
