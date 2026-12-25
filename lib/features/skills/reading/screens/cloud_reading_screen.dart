import '../../../../app/routes/study_time_tracking.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../core/network/supabase_service.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../services/assessment_service.dart';
import '../../../../services/reading_catalog_service.dart';
import '../../../../services/reading_cam15_three_service.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learning_ui.dart';
import '../../../../shared/widgets/foundation_buttons.dart';
import '../models/cloud_reading_models.dart';
import '../models/reading_full_exam.dart';
import '../models/reading_cam15_three_pin.dart';
import 'reading_full_exam_screen.dart';
import 'reading_original_practice_screen.dart';

/// Real Cloud catalog viewing; trusted assessment remains a separate flow.
class CloudReadingScreen extends StatefulWidget {
  const CloudReadingScreen({
    super.key,
    this.service,
    this.assessmentService,
    this.cam15ThreeService,
    this.initialTestId,
  });
  final ReadingCatalogService? service;
  final AssessmentService? assessmentService;
  final ReadingCam15ThreeService? cam15ThreeService;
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
  final _available = <int, List<String>>{};
  final _choices = <int, String>{};
  final _anchors = <String, GlobalKey>{};
  bool _questionsTab = false, _reviewOpen = false;
  String? _currentPart;
  int _readinessRevision = 0;
  bool _checkingScoring = false;
  bool _openingScoredExam = false;
  ({ReadingFullExam exam, AssessmentService? service,
    ReadingCam15ThreeService? cam15ThreeService, UserLease lease})? _ready;

  List<ReadingCatalogPassage> get _sections => _passages ?? const [];
  String get _testTitle =>
      'Cambridge ${_selected!.book} · Test ${_selected!.number}';

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scoringOwnerChanged);
    _load();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_scoringOwnerChanged);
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
      _invalidateScoring();
      _loading = true;
      _error = null;
    });
    try {
      final passages =
          await _service.loadTest(item).timeout(const Duration(seconds: 30));
      if (mounted) {
        setState(() {
          _passages = passages;
          for (final passage in passages) {
            for (var i = 0; i < passage.questions.length; i++) {
              final options = _options(passage, i);
              if (options.isNotEmpty) {
                _available[passage.questions[i]['question_number'] as int] = options;
              }
            }
          }
          _anchors
            ..clear()
            ..addEntries(passages.map((p) => MapEntry(p.id, GlobalKey())));
          _currentPart = passages.isEmpty ? null : passages.first.id;
        });
        unawaited(_checkScoring(item, passages));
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
        _available.clear();
        _anchors.clear();
        _questionsTab = false;
        _reviewOpen = false;
        _currentPart = null;
        _invalidateScoring();
        _selected = null;
        _passages = null;
        _error = null;
      });

  void _invalidateScoring() {
    ++_readinessRevision;
    _ready = null;
    _checkingScoring = false;
  }

  void _scoringOwnerChanged() {
    setState(_invalidateScoring);
    final item = _selected;
    final passages = _passages;
    if (!_loading && item != null && passages != null) {
      unawaited(_checkScoring(item, passages));
    }
  }

  Future<void> _checkScoring(
      ReadingCatalogItem item, List<ReadingCatalogPassage> passages) async {
    final lease = UserScope.instance.capture();
    if (item.questionCount != ReadingFullExam.length || lease.owner == null ||
        (item.id != 'cam-15-4' && item.id != ReadingCam15ThreePin.testId)) {
      return;
    }
    final revision = ++_readinessRevision;
    setState(() => _checkingScoring = true);
    try {
      final isCandidate = item.id == ReadingCam15ThreePin.testId;
      final AssessmentService? service = isCandidate
          ? null
          : widget.assessmentService ??
              AssessmentService(SupabaseService.instance.client);
      final ReadingCam15ThreeService? cam15ThreeService = isCandidate
          ? widget.cam15ThreeService ?? ReadingCam15ThreeService(_service.client)
          : null;
      final payload = await (isCandidate
              ? cam15ThreeService!.getContent()
              : service!.getFullReadingContent(item.id))
          .timeout(const Duration(seconds: 8));
      final exam = ReadingFullExam.parse(item, passages, payload);
      if (mounted && revision == _readinessRevision && lease.isCurrent) {
        setState(() => _ready = (
              exam: exam, service: service,
              cam15ThreeService: cam15ThreeService, lease: lease));
      }
    } catch (_) {
      // Content, key eligibility and authorization each fail closed to preview.
    } finally {
      if (mounted && revision == _readinessRevision) {
        setState(() => _checkingScoring = false);
      }
    }
  }

  Future<void> _openScoredExam() async {
    final ready = _ready;
    if (_openingScoredExam || ready == null || !ready.lease.isCurrent) return;
    // A stale CTA callback can be delivered twice before the pushed route
    // paints. Each new route would otherwise begin a distinct attempt.
    setState(() => _openingScoredExam = true);
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          settings: activeStudyRouteSettings,
          builder: (_) => ReadingFullExamScreen(
            exam: ready.exam,
            service: ready.service,
            cam15ThreeService: ready.cam15ThreeService,
            lease: ready.lease,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _openingScoredExam = false);
    }
  }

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

  // Only use labels printed in the public instructions. Editor defaults
  // in block_config can be unrelated to the actual question.
  List<String> _options(ReadingCatalogPassage passage, int index) {
    final rows = passage.questions;
    final q = rows[index];
    if (q['question_type'] == 'multiple-choice') {
      final config = q['block_config'];
      final metadata = config is Map ? config['studydeck_question'] : null;
      final display = metadata is Map ? metadata['displayType'] : null;
      if (display != null && display != '' && display != 'multiple-choice') {
        return [];
      }
      if (_plain(q['question_text']).isEmpty) return [];
      // Only offer a complete set printed with this public prompt.
      for (final field in ['question_text', 'question_html']) {
        final matches = RegExp(r'^([A-Z])[.)][ \t]+\S', multiLine: true)
            .allMatches(_plain(q[field]));
        final labels = matches.map((m) => m[1]!).toList();
        if (labels.join() == 'ABCD') return labels;
      }
      return [];
    }
    final expected = switch (q['question_type']) {
      'tfng' => 'TRUE|FALSE|NOT GIVEN',
      'ynng' => 'YES|NO|NOT GIVEN',
      _ => '',
    };
    if (expected.isEmpty || _plain(q['question_text']).isEmpty) return [];
    var start = index;
    final group = q['group_id'];
    while (start > 0 &&
        group is String &&
        group.trim().isNotEmpty &&
        _plain(rows[start]['group_html']).isEmpty &&
        rows[start - 1]['group_id'] == group &&
        rows[start - 1]['question_type'] == q['question_type']) {
      start--;
    }
    final labels =
        RegExp(r'^(TRUE|FALSE|YES|NO|NOT GIVEN)(?=\s|$)', multiLine: true)
            .allMatches(_plain(rows[start]['group_html']))
            .map((match) => match[1]!)
            .toList();
    return labels.join('|') == expected ? labels : [];
  }

  void _returnToQuestions() => setState(() {
        _reviewOpen = false;
        _questionsTab = true;
      });

  void _backFromDetail() => _reviewOpen ? _returnToQuestions() : _back();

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

  Widget _review() {
    final selectable = _available.keys.toList()..sort();
    final viewOnly = _sections.fold<int>(
        0, (total, part) => total + part.questions.length) - selectable.length;
    Widget stat(String count, String label) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Column(children: [
                Text(count, style: Theme.of(context).textTheme.headlineSmall),
                Text(label, textAlign: TextAlign.center),
              ]),
            ),
          ),
        );
    return ListView(padding: const EdgeInsets.all(20), children: [
      const Text('Bản xem trước'),
      Text(_testTitle, style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 12),
      Row(children: [
        stat('${_choices.length}/${selectable.length}', 'Đã trả lời'),
        stat('$viewOnly', 'Câu chỉ xem'),
      ]),
      const SizedBox(height: 12),
      const Text('Không chấm điểm hoặc lưu tiến độ.'),
      const Divider(height: 28),
      Text('Lựa chọn của bạn', style: Theme.of(context).textTheme.titleLarge),
      for (final number in selectable) ...[
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Câu $number'),
          trailing: Text(_choices[number] ?? 'Chưa trả lời'),
        ),
        const Divider(height: 1),
      ],
    ]);
  }

  Widget _exercise() {
    final selectedColor = Theme.of(context).brightness == Brightness.light
        ? AppTheme.secondaryContainer
        : Theme.of(context).colorScheme.secondaryContainer;
    final notice = Text(_ready != null
        ? 'Máy chủ đã xác nhận chấm đủ 40 câu. Lựa chọn xem trước không chuyển sang lượt thi.'
        : _checkingScoring
            ? 'Đang xác minh điều kiện chấm đề. Bạn vẫn có thể xem bài.'
            : _available.isEmpty
                ? 'Đề chỉ xem · Không chấm điểm hoặc lưu tiến độ.'
                : 'Đề chỉ xem · Không chấm điểm hoặc lưu tiến độ. '
                    'Bạn có thể đổi lựa chọn trước khi rời đề.');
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
                    _available[passage.questions[i]['question_number']] ?? const [],
                  ),
            ],
          ),
        ]),
      ),
    ]);
  }

  Widget _question(
      Map<String, dynamic> q, bool showGroup, List<String> options) {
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
            Text('Câu ${q['question_number']}',
                style: Theme.of(context).textTheme.titleSmall),
            if (prompt.isNotEmpty) SelectableText(prompt),
            if (prompt.isEmpty && _plain(q['question_html']).isEmpty)
              const Text('Nguồn chưa có nội dung riêng cho câu này.'),
            if (_plain(q['question_html']).isNotEmpty &&
                _plain(q['question_html']) != prompt)
              SelectableText(_plain(q['question_html'])),
            const SizedBox(height: 8),
            if (options.isEmpty)
              Text('Chỉ xem', style: Theme.of(context).textTheme.labelMedium)
            else
              Wrap(spacing: 8, children: [
                for (final label in options)
                  ChoiceChip(
                      label: Text(label),
                      selected: _choices[number] == label,
                      onSelected: (selected) => setState(() {
                            if (selected) {
                              _choices[number] = label;
                            } else {
                              _choices.remove(number);
                            }
                          })),
              ]),
          ],
        ));
  }

  Widget _catalog(List<ReadingCatalogItem> visible) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Card(
              child: ListTile(
                key: const ValueKey('reading-original-entry'),
                leading: const Icon(Icons.fact_check_outlined),
                title: const Text('Luyện đọc có chấm'),
                subtitle: const Text('Bài luyện StudyDeck · 6 câu'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    settings: activeStudyRouteSettings,
                    builder: (_) => const ReadingOriginalPracticeScreen(),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const LearningStatePanel(kind: LearningStateKind.loading)
                : _error != null
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: LearningStatePanel(
                          kind: LearningStateKind.error,
                          message: _error,
                          onRetry: _load,
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          Text(_more
                              ? 'Reading · Đã tải ${_items.length} đề'
                              : 'Reading · ${_items.length} đề',
                              style: Theme.of(context).textTheme.headlineSmall),
                          const Text(
                              'Chọn đề để xem bài và kiểm tra khả năng chấm.'),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _search,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'Tìm đề Reading',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _search.text.isNotEmpty
                                  ? IconButton(
                                      tooltip: 'Xóa tìm kiếm',
                                      onPressed: () => setState(_search.clear),
                                      icon: const Icon(Icons.close),
                                    )
                                  : null,
                            ),
                          ),
                          if (_items.isEmpty)
                            LearningStatePanel(
                              kind: LearningStateKind.empty,
                              title: 'Chưa có đề Reading',
                              message: 'Tải lại để cập nhật danh sách đề.',
                              onRetry: _load,
                            )
                          else if (visible.isEmpty)
                            LearningStatePanel(
                              kind: LearningStateKind.empty,
                              title: 'Chưa có bài Reading phù hợp.',
                              message: _more
                                  ? 'Tải thêm đề hoặc thử từ khóa khác.'
                                  : 'Thử từ khóa khác hoặc xóa tìm kiếm.',
                            ),
                          for (final item in visible)
                            Card(
                              child: ListTile(
                                title: Text(
                                    'Cambridge ${item.book} · Test ${item.number}'),
                                subtitle:
                                    Text('${item.title}\n${item.questionCount} câu hỏi'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => _open(item),
                              ),
                            ),
                          if (_more)
                            TextButton(
                              onPressed: () => _load(more: true),
                              child: const Text('Tải thêm'),
                            ),
                        ],
                      ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final visible = _items
        .where((item) =>
            '${item.title} Cambridge ${item.book} Test ${item.number}'
                .toLowerCase()
                .contains(_search.text.trim().toLowerCase()))
        .toList();
    return StudyTimeRoutePhase(
      active: _selected != null && !_loading && _error == null && _sections.isNotEmpty,
      child: PopScope(
        canPop: _selected == null,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && _selected != null && !_loading) _backFromDetail();
        },
        child: Scaffold(
          bottomNavigationBar: _reviewOpen
              ? _footer([
                  PrimaryButton(
                      label: 'Xem lại câu hỏi', onPressed: _returnToQuestions),
                  const SizedBox(height: 10),
                  SecondaryButton(label: 'Về danh sách đề', onPressed: _back),
                ])
              : _ready != null && _error == null
                  ? _footer([
                      PrimaryButton(
                        label: 'Làm đề 40 câu',
                        onPressed: _openingScoredExam ? null : _openScoredExam,
                      ),
                    ])
                  : !_loading && _error == null && _questionsTab &&
                          _available.isNotEmpty
                      ? _footer([
                          PrimaryButton(
                            label: 'Xem lại lựa chọn',
                            onPressed: () => setState(() => _reviewOpen = true),
                          ),
                        ])
                      : null,
          appBar: AppBar(
              title: Text(_reviewOpen
                  ? 'Xem lại lựa chọn'
                  : _selected == null
                      ? 'Reading'
                      : _testTitle),
              leading: AppBackButton(
                  onPressed: _selected == null ? null : _backFromDetail,
                  enabled: !_loading)),
          body: ResponsiveContent(
              reading: true,
              child: _selected == null
                  ? _catalog(visible)
                  : _loading
                      ? const LearningStatePanel(kind: LearningStateKind.loading)
                      : _error != null
                          ? LearningStatePanel(
                              kind: LearningStateKind.error,
                              message: _error,
                              onRetry: () => _open(_selected!),
                            )
                          : _reviewOpen
                              ? _review()
                              : _exercise()),
        )));
  }
}
