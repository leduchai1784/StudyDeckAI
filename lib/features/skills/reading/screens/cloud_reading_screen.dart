import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../services/reading_catalog_service.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learning_ui.dart';
import '../../../../shared/widgets/foundation_buttons.dart';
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
  final _choices = <int, String>{};
  Map<int, String>? _submitted;
  int _attempt = 0;
  Map<int, String> get _responses => _submitted ?? _choices;
  final _anchors = <String, GlobalKey>{};
  bool _questionsTab = false, _summaryOpen = false;
  String? _currentPart;

  List<ReadingCatalogPassage> get _sections => _passages ?? const [];
  String get _testTitle =>
      'Cambridge ${_selected!.book} · Test ${_selected!.number}';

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
      if (mounted) {
        setState(() {
          _passages = passages;
          _anchors
            ..clear()
            ..addEntries(passages.map((p) => MapEntry(p.id, GlobalKey())));
          _currentPart = passages.isEmpty ? null : passages.first.id;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải đủ bài đọc và câu hỏi.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _back() => setState(() {
        _choices.clear();
        _submitted = null;
        _anchors.clear();
        _questionsTab = false;
        _summaryOpen = false;
        _currentPart = null;
        _selected = null;
        _passages = null;
        _error = null;
      });

  // Treat stored HTML as untrusted text, never executable HTML/web content.
  String _plain(Object? raw) => (raw?.toString() ?? '')
      .replaceAll(
        RegExp(r'<(script|style)\b[^>]*>[\s\S]*?</\1>', caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(r'<br\s*/?>|</(?:p|div|h[1-6]|li|tr)>', caseSensitive: false),
        '\n',
      )
      .replaceAll(RegExp(r'</t[dh]>', caseSensitive: false), ' | ')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .trim();

  Map<dynamic, dynamic> _metadata(Map<String, dynamic> q) {
    final config = q['block_config'];
    final metadata = config is Map ? config['studydeck_question'] : null;
    return metadata is Map ? metadata : const {};
  }

  Map<String, dynamic> _group(ReadingCatalogPassage passage, int i) {
    final rows = passage.questions;
    final q = rows[i];
    final group = q['group_id'];
    final block = _metadata(q)['blockId'];
    while (i > 0 && _plain(rows[i]['group_html']).isEmpty) {
      final previous = rows[i - 1];
      if (previous['question_type'] != q['question_type'] ||
          !((group is String &&
                  group.isNotEmpty &&
                  previous['group_id'] == group) ||
              (block is String &&
                  block.isNotEmpty &&
                  _metadata(previous)['blockId'] == block))) {
        break;
      }
      i--;
    }
    return rows[i];
  }

  bool _hasPrompt(Map<String, dynamic> q) =>
      _plain(q['question_text']).isNotEmpty ||
      _plain(q['question_html']).isNotEmpty;

  List<String> _options(ReadingCatalogPassage passage, int i) {
    final q = passage.questions[i];
    if (!_hasPrompt(q)) return const [];
    final group = _group(passage, i);
    final metadata = _metadata(q), groupMetadata = _metadata(group);
    final type = q['question_type'];
    final presentation =
        metadata['displayType'] ?? groupMetadata['displayType'];
    if (type == 'matching-info' &&
        (presentation == null ||
            presentation == '' ||
            presentation == 'matching-info')) {
      final raw = metadata['sectionOptions'] ?? groupMetadata['sectionOptions'];
      if (raw is List &&
          raw.length >= 2 &&
          raw.every(
            (value) => value is String && RegExp(r'^[A-Z]$').hasMatch(value),
          ) &&
          raw.toSet().length == raw.length) {
        return raw.cast<String>();
      }
    }
    if (type == 'multiple-choice' &&
        (presentation == null ||
            presentation == '' ||
            presentation == 'multiple-choice')) {
      // Only use alternatives explicitly printed with this public question.
      for (final field in ['question_text', 'question_html']) {
        final choices = RegExp(
          r'^([A-D])[.)]\s+(\S[^\n]*)$',
          multiLine: true,
        ).allMatches(_plain(q[field])).toList();
        if (choices.map((m) => m[1]).join() == 'ABCD') {
          return [for (final m in choices) '${m[1]}. ${m[2]}'];
        }
      }
    }
    final expected = switch (type) {
      'tfng' => 'TRUE|FALSE|NOT GIVEN',
      'ynng' => 'YES|NO|NOT GIVEN',
      _ => '',
    };
    if (expected.isEmpty) return const [];
    final labels =
        RegExp(r'^(TRUE|FALSE|YES|NO|NOT GIVEN)(?=\s|$)', multiLine: true)
            .allMatches(_plain(group['group_html']))
            .map((match) => match[1]!)
            .toList();
    return labels.join('|') == expected ? labels : const [];
  }

  bool _isTextInput(ReadingCatalogPassage passage, int i) {
    final q = passage.questions[i];
    if (q['question_type'] != 'fill-blank' || !_hasPrompt(q)) return false;
    final group = _group(passage, i);
    final presentation =
        _metadata(q)['displayType'] ?? _metadata(group)['displayType'];
    if (const {
      'note-completion',
      'sentence-completion',
      'table-completion',
    }.contains(presentation)) {
      return true;
    }
    if (presentation == 'summary-completion') {
      final config = group['block_config'];
      return config is Map && config['summaryMode'] == 'passage';
    }
    if (presentation != null && presentation != '') return false;
    final instructions =
        '${_plain(group['group_html'])}\n${_plain(q['question_text'])}';
    return RegExp(
          r'\b(?:no more than|not more than|one word only|two words only)\b',
          caseSensitive: false,
        ).hasMatch(instructions) &&
        !RegExp(
          r'\b(?:choose|select)\b.{0,36}\b(?:list|box|letters?)\b',
          caseSensitive: false,
        ).hasMatch(instructions);
  }

  List<int> get _answerable => [
        for (final part in _sections)
          for (var i = 0; i < part.questions.length; i++)
            if (_options(part, i).isNotEmpty || _isTextInput(part, i))
              part.questions[i]['question_number'] as int,
      ];

  void _setResponse(int number, String value) {
    if (_submitted != null) return;
    setState(() {
      if (value.trim().isEmpty) {
        _choices.remove(number);
      } else {
        _choices[number] = value.trim();
      }
    });
  }

  void _submit() {
    if (_submitted != null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitted = Map<int, String>.unmodifiable(_choices);
      _summaryOpen = true;
    });
  }

  void _restart() => setState(() {
        _attempt++;
        _choices.clear();
        _submitted = null;
        _summaryOpen = false;
        _questionsTab = true;
      });

  void _returnToQuestions() => setState(() {
        _summaryOpen = false;
        _questionsTab = true;
      });

  void _backFromDetail() => _summaryOpen ? _returnToQuestions() : _back();

  void _jump(ReadingCatalogPassage passage) {
    final target = _anchors[passage.id]?.currentContext;
    if (target == null) return;
    setState(() => _currentPart = passage.id);
    Scrollable.ensureVisible(target,
        duration: const Duration(milliseconds: 240), curve: Curves.easeOut);
  }

  Widget _footer(List<Widget> actions) => SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: actions,
              ),
            ),
          ),
        ),
      );

  Widget _summary() {
    final selectable = _answerable..sort();
    final viewOnly = _sections.fold<int>(0, (n, p) => n + p.questions.length) -
        selectable.length;
    Widget stat(String count, String label) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Column(
                children: [
                  Text(count, style: Theme.of(context).textTheme.headlineSmall),
                  Text(label, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        );
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Bản xem trước'),
        Text(_testTitle, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        Row(
          children: [
            stat('${_responses.length}/${selectable.length}', 'Đã trả lời'),
            stat('$viewOnly', 'Câu chỉ xem'),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'Chưa có đáp án đối chiếu. Không chấm điểm hoặc lưu tiến độ.',
        ),
        const Divider(height: 28),
        Text('Lựa chọn của bạn', style: Theme.of(context).textTheme.titleLarge),
        if (selectable.isEmpty) const Text('Đề này chỉ có câu hỏi để xem.'),
        for (final number in selectable) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Câu $number'),
            subtitle: Text(_responses[number] ?? 'Chưa trả lời'),
            isThreeLine: true,
            trailing: const Tooltip(
              message: 'Chưa có đáp án đối chiếu',
              child: Icon(Icons.info_outline),
            ),
          ),
          const Divider(height: 1),
        ],
      ],
    );
  }

  Widget _exercise() {
    final selectedColor = Theme.of(context).brightness == Brightness.light
        ? AppTheme.secondaryContainer
        : Theme.of(context).colorScheme.secondaryContainer;
    const notice = Text(
        'Nội dung chờ duyệt · Không chấm điểm hoặc lưu tiến độ. '
        'Chỉ có thể đổi câu trả lời trước khi nộp.');
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Bài đọc')),
              ButtonSegment(value: true, label: Text('Câu hỏi')),
            ],
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected) ? selectedColor : null),
              shape: WidgetStatePropertyAll(RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.input),
              )),
            ),
            selected: {_questionsTab},
            onSelectionChanged: (selected) =>
                setState(() => _questionsTab = selected.single),
          ),
        ),
      ),
      if (!_questionsTab && _sections.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            for (final passage in _sections)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: ChoiceChip(
                    labelPadding: EdgeInsets.zero,
                    label: Center(child: Text('Part ${passage.part}')),
                    showCheckmark: false,
                    selectedColor: selectedColor,
                    selected: _currentPart == passage.id,
                    onSelected: (_) => _jump(passage),
                  ),
                ),
              ),
          ]),
        ),
      Expanded(
        child: IndexedStack(index: _questionsTab ? 1 : 0, children: [
          LayoutBuilder(
            builder: (context, bounds) => SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  notice,
                  if (_sections.isEmpty) const Text('Đề này chưa có bài đọc.'),
                  for (final passage in _sections)
                    Padding(
                      key: _anchors[passage.id],
                      padding: const EdgeInsets.only(top: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Passage ${passage.part}: ${passage.title}',
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 12),
                          SelectableText(_plain(passage.html)),
                          const Divider(height: 32),
                        ],
                      ),
                    ),
                  if (_sections.length > 1) SizedBox(height: bounds.maxHeight),
                ],
              ),
            ),
          ),
          ListView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            children: [
              notice,
              if (!_sections.any((p) => p.questions.isNotEmpty))
                const Text('Đề này chưa có câu hỏi.'),
              for (final passage in _sections)
                for (var i = 0; i < passage.questions.length; i++)
                  _question(
                    passage.questions[i],
                    i == 0 ||
                        passage.questions[i]['group_html'] !=
                            passage.questions[i - 1]['group_html'],
                    _options(passage, i),
                    acceptsText: _isTextInput(passage, i),
                  ),
            ],
          ),
        ]),
      ),
    ]);
  }

  Widget _question(
    Map<String, dynamic> q,
    bool showGroup,
    List<String> options, {
    required bool acceptsText,
  }) {
    final number = q['question_number'] as int;
    final prompt = _plain(q['question_text']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showGroup && _plain(q['group_html']).isNotEmpty)
            SelectableText(_plain(q['group_html'])),
          const SizedBox(height: 8),
          Text(
            'Câu ${q['question_number']}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (prompt.isNotEmpty) SelectableText(prompt),
          if (prompt.isEmpty && _plain(q['question_html']).isEmpty)
            const Text('Nguồn chưa có nội dung riêng cho câu này.'),
          if (_plain(q['question_html']).isNotEmpty &&
              _plain(q['question_html']) != prompt)
            SelectableText(_plain(q['question_html'])),
          const SizedBox(height: 8),
          if (acceptsText)
            TextFormField(
              key: ValueKey('reading-answer-$_attempt-$number'),
              initialValue: _responses[number],
              readOnly: _submitted != null,
              decoration: const InputDecoration(labelText: 'Nhập đáp án'),
              onChanged: (value) => _setResponse(number, value),
            )
          else if (options.isEmpty)
            Text('Chỉ xem', style: Theme.of(context).textTheme.labelMedium)
          else
            Wrap(
              spacing: 8,
              children: [
                for (final label in options)
                  ChoiceChip(
                    label: Text(label),
                    selected: _responses[number] == label,
                    onSelected: _submitted != null
                        ? null
                        : (selected) =>
                            _setResponse(number, selected ? label : ''),
                  ),
              ],
            ),
          if (_submitted != null) const Text('Chưa có đáp án đối chiếu'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _items
        .where((item) =>
            '${item.title} Cambridge ${item.book} Test ${item.number}'
                .toLowerCase()
                .contains(_search.text.trim().toLowerCase()))
        .toList();
    return PopScope(
        canPop: _selected == null,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && _selected != null && !_loading) _backFromDetail();
        },
        child: Scaffold(
          bottomNavigationBar: _summaryOpen
              ? _footer([
                  PrimaryButton(
                      label: 'Xem lại câu hỏi', onPressed: _returnToQuestions),
                  const SizedBox(height: 8),
                  SecondaryButton(label: 'Làm lại', onPressed: _restart),
                  const SizedBox(height: 8),
                  SecondaryButton(label: 'Về danh sách đề', onPressed: _back),
                ])
              : !_loading && _error == null && _questionsTab &&
                      _sections.any((p) => p.questions.isNotEmpty)
                  ? _footer([
                      if (_submitted == null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            'Còn ${_answerable.length - _choices.length} câu trống',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      PrimaryButton(
                        label: _submitted == null ? 'Nộp bài' : 'Xem tổng kết',
                        onPressed: _submitted == null
                            ? _submit
                            : () => setState(() => _summaryOpen = true),
                      ),
                    ])
                  : null,
          appBar: AppBar(
              title: Text(_summaryOpen
                  ? 'Tổng kết bài đọc'
                  : _selected == null
                      ? 'Reading'
                      : _testTitle),
              leading: AppBackButton(
                  onPressed: _selected == null ? null : _backFromDetail,
                  enabled: !_loading)),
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
                          ? ListView(
                              padding: const EdgeInsets.all(20),
                              children: [
                                  Text('Reading · ${_items.length} đề',
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall),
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
                                        child: Text(
                                            'Chưa có bài Reading phù hợp.')),
                                  for (final item in visible)
                                    Card(
                                        child: ListTile(
                                            title: Text(
                                                'Cambridge ${item.book} · Test ${item.number}'),
                                            subtitle: Text(
                                                '${item.title}\n${item.questionCount} câu hỏi'),
                                            trailing:
                                                const Icon(Icons.chevron_right),
                                            onTap: () => _open(item))),
                                  if (_more)
                                    TextButton(
                                        onPressed: () => _load(more: true),
                                        child: const Text('Tải thêm')),
                                ])
                          : _summaryOpen ? _summary() : _exercise()),
        ));
  }
}
