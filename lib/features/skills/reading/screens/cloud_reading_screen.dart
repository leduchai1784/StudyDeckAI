import 'package:flutter/material.dart';
import '../../../../services/reading_catalog_service.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learning_ui.dart';
import '../models/cloud_reading_models.dart';

/// Real Cloud catalog viewing; trusted assessment remains a separate flow.
class CloudReadingScreen extends StatefulWidget {
  const CloudReadingScreen({super.key, this.service, this.initialTestId});
  final ReadingCatalogService? service;
  final String? initialTestId;
  @override
  State<CloudReadingScreen> createState() => _CloudReadingScreenState();
}

class _CloudReadingScreenState extends State<CloudReadingScreen> {
  late final _service = widget.service ?? ReadingCatalogService();
  final _search = TextEditingController();
  final List<ReadingCatalogItem> _items = [];
  List<ReadingCatalogPassage>? _passages;
  ReadingCatalogItem? _selected;
  bool _loading = true, _more = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _service
          .listTests(offset: more ? _items.length : 0)
          .timeout(const Duration(seconds: 30));
      if (!mounted) return;
      setState(() {
        if (!more) _items.clear();
        _items.addAll(rows);
        _more = rows.length == ReadingCatalogService.pageSize;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tải danh sách Reading.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (mounted && !more && _error == null && _selected == null) {
      final matches = _items.where((item) => item.id == widget.initialTestId);
      if (matches.isNotEmpty) await _open(matches.first);
    }
  }

  Future<void> _open(ReadingCatalogItem item) async {
    if (_loading) return;
    setState(() {
      _selected = item;
      _loading = true;
      _error = null;
    });
    try {
      final passages =
          await _service.loadTest(item).timeout(const Duration(seconds: 30));
      if (mounted) setState(() => _passages = passages);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải đủ bài đọc và câu hỏi.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _back() => setState(() {
        _selected = null;
        _passages = null;
        _error = null;
      });

  // Treat stored HTML as untrusted text, never executable HTML/web content.
  String _plain(Object? raw) => (raw?.toString() ?? '')
      .replaceAll(
          RegExp(r'<(script|style)\b[^>]*>[\s\S]*?</\1>', caseSensitive: false),
          '')
      .replaceAll(
          RegExp(r'<br\s*/?>|</(?:p|div|h[1-6]|li|tr)>', caseSensitive: false),
          '\n')
      .replaceAll(RegExp(r'</t[dh]>', caseSensitive: false), ' | ')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .trim();

  Widget _question(Map<String, dynamic> q, bool showGroup) {
    final prompt = _plain(q['question_text']);
    return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showGroup && _plain(q['group_html']).isNotEmpty)
              SelectableText(_plain(q['group_html'])),
            const SizedBox(height: 8),
            Text('Câu ${q['question_number']}',
                style: Theme.of(context).textTheme.titleSmall),
            if (prompt.isNotEmpty) SelectableText(prompt),
            if (prompt.isEmpty && _plain(q['question_html']).isEmpty)
              const Text('Nguồn chưa có nội dung riêng cho câu này.'),
            if (_plain(q['question_html']).isNotEmpty &&
                _plain(q['question_html']) != prompt)
              SelectableText(_plain(q['question_html'])),
          ],
        ));
  }

  @override
  Widget build(BuildContext context) {
    final visible = _items
        .where((item) =>
            '${item.title} Cambridge ${item.book} Test ${item.number}'
                .toLowerCase()
                .contains(_search.text.trim().toLowerCase()))
        .toList();
    return Scaffold(
      appBar: AppBar(
          title: Text(_selected == null
              ? 'Reading'
              : 'Cambridge ${_selected!.book} · Test ${_selected!.number}'),
          leading: AppBackButton(
              onPressed: _selected == null ? null : _back, enabled: !_loading)),
      body: ResponsiveContent(
          reading: true,
          child: _loading
              ? const LearningStatePanel(kind: LearningStateKind.loading)
              : _error != null
                  ? LearningStatePanel(
                      kind: LearningStateKind.error,
                      message: _error,
                      onRetry: () =>
                          _selected == null ? _load() : _open(_selected!))
                  : _selected == null
                      ? ListView(padding: const EdgeInsets.all(20), children: [
                          Text('Reading · ${_items.length} đề',
                              style: Theme.of(context).textTheme.headlineSmall),
                          const Text(
                              'Xem bài đọc và câu hỏi · Chưa mở chấm bài'),
                          const SizedBox(height: 16),
                          TextField(
                              controller: _search,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                  labelText: 'Tìm đề Reading',
                                  prefixIcon: Icon(Icons.search))),
                          if (visible.isEmpty)
                            const Padding(
                                padding: EdgeInsets.all(20),
                                child: Text('Chưa có bài Reading phù hợp.')),
                          for (final item in visible)
                            Card(
                                child: ListTile(
                                    title: Text(
                                        'Cambridge ${item.book} · Test ${item.number}'),
                                    subtitle: Text(
                                        '${item.title}\n${item.questionCount} câu hỏi'),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () => _open(item))),
                          if (_more)
                            TextButton(
                                onPressed: () => _load(more: true),
                                child: const Text('Tải thêm')),
                        ])
                      : ListView(padding: const EdgeInsets.all(20), children: [
                          const Text(
                              'Nội dung chờ duyệt · Chế độ xem, chưa chấm điểm hoặc lưu tiến độ.'),
                          for (final passage
                              in _passages ?? <ReadingCatalogPassage>[]) ...[
                            const SizedBox(height: 24),
                            Text('Passage ${passage.part}: ${passage.title}',
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(height: 12),
                            SelectableText(_plain(passage.html)),
                            const Divider(height: 32),
                            for (var i = 0; i < passage.questions.length; i++)
                              _question(
                                  passage.questions[i],
                                  i == 0 ||
                                      passage.questions[i]['group_html'] !=
                                          passage.questions[i - 1]
                                              ['group_html']),
                          ],
                        ])),
    );
  }
}
