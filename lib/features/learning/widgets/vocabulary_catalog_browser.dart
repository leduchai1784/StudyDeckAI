import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../shared/widgets/learning_ui.dart';
import 'content_sources_button.dart';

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
        : VocabularyCollection.ieltsLegacy;
    _scroll.addListener(_loadNearEnd);
    _load(reset: true);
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
      final page = await _catalog
          .vocabularyPage(collection, offset: offset)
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

  void _select(VocabularyCollection value) {
    if (value == _collection) return;
    _collection = value;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final choices = widget.cefr
        ? [VocabularyCollection.cefr, VocabularyCollection.expandedCefr]
        : [
            VocabularyCollection.ieltsLegacy,
            VocabularyCollection.ieltsOpen,
            VocabularyCollection.expandedTopic
          ];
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
                Wrap(spacing: AppSpace.s8, runSpacing: AppSpace.s8, children: [
                  for (final choice in choices)
                    ChoiceChip(
                        label: Text(choice.label),
                        selected: _collection == choice,
                        onSelected: (_) => _select(choice)),
                ]),
                const SizedBox(height: AppSpace.s16),
                Text(
                    _collection.previewOnly
                        ? 'Chờ duyệt nội dung · Chỉ xem trước'
                        : 'Bộ học hiện có · Tự ôn và lưu tiến độ trên thiết bị',
                    style: Theme.of(context).textTheme.bodyMedium),
                if (!_loading || _items.isNotEmpty) Text('$_total chủ đề'),
                if (_collection == VocabularyCollection.expandedCefr)
                  const Text('CEFR-J Wordlist v1.6 · Yukio Tono / TUFS'),
                ContentSourcesButton(
                    wordAtlas: _collection != VocabularyCollection.cefr &&
                        _collection != VocabularyCollection.ieltsLegacy),
                const SizedBox(height: AppSpace.s16),
              ],
            );
          }
          if (index == _items.length + 1) {
            if (_loading) {
              return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()));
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
                  title: 'Chưa có chủ đề trong bộ này',
                  message: 'Chọn bộ khác hoặc tải lại danh sách.',
                  onRetry: () => _load(reset: true));
            }
            return _next == null
                ? const SizedBox(height: 16)
                : OutlinedButton(
                    onPressed: () => _load(),
                    child: const Text('Tải thêm chủ đề'));
          }
          final topic = _items[index - 1];
          return Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s8),
              child: Card(
                  child: ListTile(
                title: Text(topic.title),
                subtitle: Text(
                    topic.previewOnly ? 'Xem trước · Chờ duyệt' : 'Mở bộ thẻ'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/ielts-topic', extra: topic),
              )));
        },
      ),
    );
  }
}
