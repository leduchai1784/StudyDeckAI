import '../../../../app/routes/study_time_tracking.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import '../../../../app/theme.dart';
import '../../../../core/network/supabase_service.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../services/assessment_service.dart';
import '../../../../services/reading_catalog_service.dart';
import '../../../../services/reading_cam15_three_service.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learning_ui.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../../../../shared/widgets/foundation_buttons.dart';
import '../models/cloud_reading_models.dart';
import '../models/reading_full_exam.dart';
import '../models/reading_preview_format.dart';
import '../models/reading_cam15_three_pin.dart';
import 'reading_full_exam_screen.dart';
import 'reading_original_practice_screen.dart';
import 'reading_typed_original_screen.dart';

typedef _ReadyReading = ({ReadingFullExam exam, AssessmentService? service,
  ReadingCam15ThreeService? cam15ThreeService, UserLease lease});

/// Real Cloud catalog viewing; trusted assessment remains a separate flow.
class CloudReadingScreen extends StatefulWidget {
  const CloudReadingScreen({
    super.key,
    this.service,
    this.assessmentService,
    this.cam15ThreeService,
    this.initialTestId,
    this.archivedFixtureSizes = const {},
  });
  /// Explicit archived widget fixtures, never part of the learner catalog.
  @visibleForTesting
  final Set<int> archivedFixtureSizes;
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
  final _catalogScroll = ScrollController();
  final _bookScroll = ScrollController();
  final _catalogBucket = PageStorageBucket();
  final _bookBucket = PageStorageBucket();
  PageStorageBucket _previewBucket = PageStorageBucket();
  final List<ReadingCatalogItem> _items = [];
  List<ReadingCatalogPassage>? _passages;
  ReadingCatalogItem? _selected;
  int? _book;
  bool _loading = true, _more = false;
  String? _error;
  final _formats = <int, ReadingPreviewFormat>{};
  final _choices = <int, String>{};
  bool _questionsTab = false, _reviewOpen = false;
  String? _currentPart;
  int _readinessRevision = 0, _bookRevision = 0, _detailRevision = 0;
  bool _checkingScoring = false;
  Object? _scoringFailure;
  bool _openingScoredExam = false;
  bool _openingTypedOriginal = false;
  bool _openedFromHome = false;
  _ReadyReading? _ready;
  final _bookReady = <String, _ReadyReading>{};
  final _bookChecked = <String>{};
  final _bookFailures = <String, Object>{};
  final _publicRequests = <(String, int), Future<List<ReadingCatalogPassage>>>{};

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
    _catalogScroll.dispose();
    _bookScroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (more && (_loading || !_more)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _service
          .listTests(offset: more ? _items.length : 0)
          .timeout(const Duration(seconds: 30));
      if (!mounted) return;
      final ids = rows.map((item) => item.id).toSet();
      if (ids.length != rows.length ||
          (more && _items.any((item) => ids.contains(item.id)))) {
        throw const FormatException('Reading catalogue changed during paging');
      }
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
    if (!mounted || _error != null || _selected != null) return;
    if (!more && _book == null) {
      final matches = _items.where((item) => item.id == widget.initialTestId);
      if (matches.isNotEmpty) {
        setState(() => _book = matches.first.book);
        await _open(matches.first, fromHome: true);
        return;
      }
    }
    if (_book != null) _checkBookScoring();
  }

  bool _candidate(ReadingCatalogItem item) =>
      item.questionCount == ReadingFullExam.length &&
      (item.id == 'cam-15-4' || item.id == ReadingCam15ThreePin.testId);

  Future<List<ReadingCatalogPassage>> _readPublic(ReadingCatalogItem item,
      UserLease lease) {
    final key = (item.id, lease.generation);
    final pending = _publicRequests[key];
    if (pending != null) return pending;
    final request =
        _service.loadTest(item).timeout(const Duration(seconds: 30));
    _publicRequests[key] = request;
    return request.whenComplete(() {
      if (identical(_publicRequests[key], request)) _publicRequests.remove(key);
    });
  }

  void _openBook(int book) {
    // A second catalog tile can deliver its tap before the first book view
    // paints. Keep that first selection until the learner returns to books.
    if (_loading || _book != null || _selected != null) return;
    setState(() {
      _book = book;
      _invalidateBookScoring();
      _error = null;
    });
    _checkBookScoring();
  }

  Future<void> _open(ReadingCatalogItem item, {bool fromHome = false}) async {
    if (_loading || (_selected != null && _selected != item)) return;
    FocusScope.of(context).unfocus();
    final lease = UserScope.instance.capture();
    final revision = ++_detailRevision;
    setState(() {
      _selected = item;
      _openedFromHome = fromHome;
      _invalidateScoring();
      _loading = true;
      _error = null;
      _formats.clear();
      _choices.clear();
      _previewBucket = PageStorageBucket();
    });
    try {
      final passages = await _readPublic(item, lease);
      if (mounted && revision == _detailRevision && lease.isCurrent) {
        setState(() {
          _passages = passages;
          for (final passage in passages) {
            for (var i = 0; i < passage.questions.length; i++) {
              _formats[passage.questions[i]['question_number'] as int] =
                  ReadingPreviewFormat.resolve(passage, i);
            }
          }
          _currentPart = passages.isEmpty ? null : passages.first.id;
        });
        if (fromHome) unawaited(_checkScoring(item, passages));
      }
    } catch (_) {
      if (mounted && revision == _detailRevision && lease.isCurrent) {
        setState(() => _error = 'Không thể tải đủ bài đọc và câu hỏi.');
      }
    } finally {
      if (mounted && revision == _detailRevision) {
        setState(() => _loading = false);
      }
    }
  }

  void _back() {
    setState(() {
      ++_detailRevision;
      _choices.clear();
      _formats.clear();
      _questionsTab = false;
      _reviewOpen = false;
      _currentPart = null;
      _openedFromHome = false;
      _invalidateScoring();
      _selected = null;
      _passages = null;
      _previewBucket = PageStorageBucket();
      _loading = false;
      _error = null;
    });
    if (_book != null) _checkBookScoring();
  }

  void _backToBooks() => setState(() {
        _book = null;
        _invalidateBookScoring();
        _error = null;
      });

  void _invalidateScoring() {
    ++_readinessRevision;
    _ready = null;
    _checkingScoring = false;
    _scoringFailure = null;
  }

  void _invalidateBookScoring() {
    ++_bookRevision;
    _bookReady.clear();
    _bookChecked.clear();
    _bookFailures.clear();
  }

  void _scoringOwnerChanged() {
    if (!mounted) return;
    final wasLoadingDetail = _selected != null && _loading;
    if (wasLoadingDetail) {
      _back();
    }
    setState(() {
      _invalidateScoring();
      _invalidateBookScoring();
      _choices.clear();
      _reviewOpen = false;
      _previewBucket = PageStorageBucket();
    });
    final item = _selected;
    final passages = _passages;
    if (!_loading && _openedFromHome && item != null && passages != null) {
      unawaited(_checkScoring(item, passages));
    } else if (_book != null && _selected == null) {
      _checkBookScoring();
    }
  }

  Future<_ReadyReading> _resolveScoring(ReadingCatalogItem item,
      List<ReadingCatalogPassage> passages, UserLease lease) async {
    lease.validate(writing: true);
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
    lease.validate(writing: true);
    final exam = ReadingFullExam.parse(item, passages, payload);
    return (exam: exam, service: service,
        cam15ThreeService: cam15ThreeService, lease: lease);
  }

  void _checkBookScoring() {
    final book = _book;
    final lease = UserScope.instance.capture();
    if (book == null || lease.owner == null || _selected != null) return;
    final revision = _bookRevision;
    for (final item in _items.where((i) => i.book == book && _candidate(i))) {
      if (!_bookChecked.add(item.id)) continue;
      unawaited(() async {
        try {
          final passages = await _readPublic(item, lease);
          if (!mounted || revision != _bookRevision || !lease.isCurrent) return;
          final ready = await _resolveScoring(item, passages, lease);
          if (mounted && revision == _bookRevision && lease.isCurrent) {
            setState(() => _bookReady[item.id] = ready);
          }
        } catch (_) {
          // Missing content or authorization never turns into a scored entry.
          // Allow an explicit recheck; transient transport failures must not
          // strand the learner on a blank slot until changing screens.
          if (mounted && revision == _bookRevision && lease.isCurrent) {
            setState(() => _bookFailures[item.id] = Object());
          }
        }
      }());
    }
  }

  void _retryBookScoring(ReadingCatalogItem item, Object failure) {
    if (!mounted || _book != item.book || _selected != null ||
        !identical(_bookFailures[item.id], failure)) {
      return;
    }
    // Consume this failure before starting another request. Old callbacks,
    // including double taps or callbacks from a previous book, are inert.
    setState(() {
      _bookFailures.remove(item.id);
      _bookChecked.remove(item.id);
    });
    _checkBookScoring();
  }

  Future<void> _checkScoring(
      ReadingCatalogItem item, List<ReadingCatalogPassage> passages) async {
    final lease = UserScope.instance.capture();
    if (!_candidate(item) || lease.owner == null) return;
    final revision = ++_readinessRevision;
    setState(() {
      _checkingScoring = true;
      _scoringFailure = null;
    });
    try {
      final ready = await _resolveScoring(item, passages, lease);
      if (mounted && revision == _readinessRevision && lease.isCurrent) {
        setState(() => _ready = ready);
      }
    } catch (_) {
      // Content, key eligibility and authorization each fail closed to preview.
      if (mounted && revision == _readinessRevision && lease.isCurrent) {
        setState(() => _scoringFailure = Object());
      }
    } finally {
      if (mounted && revision == _readinessRevision) {
        setState(() => _checkingScoring = false);
      }
    }
  }

  void _retryDetailScoring(Object failure) {
    final item = _selected;
    final passages = _passages;
    if (!mounted || !_openedFromHome || _checkingScoring ||
        !identical(_scoringFailure, failure) ||
        item == null || passages == null) {
      return;
    }
    unawaited(_checkScoring(item, passages));
  }

  Future<void> _openScoredExam({_ReadyReading? candidate,
      ReadingCatalogItem? item}) async {
    final ready = candidate ?? _ready;
    if (_openingScoredExam || ready == null || !ready.lease.isCurrent ||
        (candidate != null &&
            (item == null || _book != item.book || _selected != null ||
                _bookReady[item.id] != candidate)) ||
        (candidate == null && (!_openedFromHome || _selected == null))) {
      return;
    }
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

  String _plain(Object? raw) => ReadingPreviewFormat.plain(raw);

  Iterable<int> get _interactive => _formats.entries
      .where((entry) => entry.value.interactive)
      .map((entry) => entry.key);

  void _returnToQuestions() => setState(() {
        _reviewOpen = false;
        _questionsTab = true;
      });

  void _backFromDetail() => _reviewOpen ? _returnToQuestions() : _back();

  void _selectPart(ReadingCatalogPassage passage) {
    if (_currentPart == passage.id) return;
    FocusScope.of(context).unfocus();
    setState(() => _currentPart = passage.id);
  }

  void _tab(bool questions) {
    if (_questionsTab == questions) return;
    FocusScope.of(context).unfocus();
    setState(() => _questionsTab = questions);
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
    final selectable = _interactive.toList()..sort();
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
          subtitle: Text(_choices[number] ?? 'Chưa trả lời'),
        ),
        const Divider(height: 1),
      ],
    ]);
  }

  Widget _exercise() {
    final colors = AppColors.of(context);
    final scoringFailure = _scoringFailure;
    final section = _sections.isEmpty
        ? null
        : _sections.firstWhere((p) => p.id == _currentPart,
            orElse: () => _sections.first);
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_openedFromHome && _checkingScoring
                  ? 'Đang xác minh khả năng chấm đề.'
                  : _openedFromHome && _ready == null
                      ? scoringFailure != null
                          ? 'Đề chỉ xem · Chưa xác minh được chấm điểm.'
                          : 'Đề chỉ xem · Không chấm điểm hoặc lưu tiến độ.'
                      : 'Xem trước · Không chấm điểm',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall),
          if (_openedFromHome && scoringFailure != null &&
              !_checkingScoring) ...[
            const SizedBox(height: 6),
            SecondaryButton(
                label: 'Kiểm tra lại chấm điểm',
                onPressed: () => _retryDetailScoring(scoringFailure)),
          ],
          if (_openedFromHome && _ready != null)
            const Text('Lựa chọn xem trước không chuyển sang lượt thi.',
                textAlign: TextAlign.center),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Bài đọc')),
              ButtonSegment(value: true, label: Text('Câu hỏi')),
            ],
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected) ? LearnHub.mint : null),
              foregroundColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected)
                      ? LearnHub.ink
                      : colors.onSurface),
              shape: WidgetStatePropertyAll(RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.input),
              )),
            ),
            selected: {_questionsTab},
            onSelectionChanged: (selected) => _tab(selected.single),
          ),
          if (section != null) ...[
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 5,
              runSpacing: 4,
              children: [
                for (final passage in _sections)
                  ChoiceChip(
                    label: Text('Part ${passage.part}'),
                    showCheckmark: false,
                    selectedColor: LearnHub.sky,
                    labelStyle: TextStyle(color: section.id == passage.id
                        ? LearnHub.ink : colors.onSurface),
                    selected: section.id == passage.id,
                    onSelected: (_) => _selectPart(passage),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
    return LayoutBuilder(builder: (context, bounds) {
      return Column(children: [
        // Keep selectors accessible above the keyboard/short viewport.
        // Normally all controls are visible and this never scrolls.
        ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: math.max(0.0, bounds.maxHeight * .48)),
          child: SingleChildScrollView(primary: false, child: header),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
            child: DecoratedBox(
              decoration: LearnHub.surface(context, depth: 0),
              child: section == null
                  ? const Center(child: Text('Đề này chưa có bài đọc.'))
                  : PageStorage(
                      bucket: _previewBucket,
                      child: IndexedStack(
                        index: _questionsTab ? 1 : 0,
                        children: [
                          SingleChildScrollView(
                            key: PageStorageKey('reading-body-${section.id}'),
                            primary: false,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text('Passage ${section.part}: ${section.title}',
                                    style: Theme.of(context).textTheme.titleLarge),
                                const SizedBox(height: 12),
                                SelectableText(_plain(section.html)),
                              ],
                            ),
                          ),
                          ListView(
                            key: PageStorageKey('reading-questions-${section.id}'),
                            primary: false,
                            padding: const EdgeInsets.all(14),
                            children: [
                              if (section.questions.isEmpty)
                                const Text('Đề này chưa có câu hỏi.'),
                              ..._questionBlocks(section),
                            ],
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ]);
    });
  }

  Iterable<Widget> _questionBlocks(ReadingCatalogPassage section) sync* {
    final questions = section.questions;
    var i = 0;
    while (i < questions.length) {
      final row = questions[i];
      final groupId = row['group_id'];
      final html = row['group_html'];
      // Preserve an exact simple table only for the explicitly numbered rows
      // in the same source group. Anything ambiguous remains plain text.
      if (groupId is String && groupId.isNotEmpty && html is String &&
          html.toLowerCase().contains('<table')) {
        var end = i + 1;
        while (end < questions.length &&
            questions[end]['group_id'] == groupId &&
            (_plain(questions[end]['group_html']).isEmpty ||
                questions[end]['group_html'] == html)) {
          end++;
        }
        final group = questions.sublist(i, end);
        final table = ReadingPreviewTable.tryParse(html, group);
        if (table != null &&
            table.rows.every((row) => _formats[row.number]?.acceptsText == true)) {
          yield _table(table);
          i = end;
          continue;
        }
      }
      final showGroup = i == 0 ||
          row['group_id'] != questions[i - 1]['group_id'] ||
          row['group_html'] != questions[i - 1]['group_html'];
      yield _question(row, showGroup,
          _formats[row['question_number']] ?? const ReadingPreviewFormat());
      i++;
    }
  }

  void _setAnswer(int number, String value) {
    setState(() {
      if (value.trim().isEmpty) {
        _choices.remove(number);
      } else {
        _choices[number] = value;
      }
    });
  }

  Widget _answerField(int number) => TextFormField(
        key: ValueKey('preview-answer-$number-${UserScope.instance.generation}'),
        initialValue: _choices[number],
        decoration: const InputDecoration(
          hintText: 'Nhập từ',
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        ),
        textInputAction: TextInputAction.done,
        onChanged: (value) => _setAnswer(number, value),
      );

  Widget _table(ReadingPreviewTable table) {
    final colors = AppColors.of(context);
    Widget cell(Widget child, {bool heading = false}) => TableCell(
          verticalAlignment: TableCellVerticalAlignment.middle,
          child: Container(
            color: heading ? LearnHub.mint : null,
            padding: const EdgeInsets.all(8),
            child: child,
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (table.instructions.isNotEmpty) ...[
            SelectableText(table.instructions),
            const SizedBox(height: 10),
          ],
          Table(
            columnWidths: const {
              0: FlexColumnWidth(1),
              1: FlexColumnWidth(1.5),
            },
            border: TableBorder.all(color: colors.outline, width: 1),
            children: [
              if (table.header case final header?)
                TableRow(children: [
                  cell(Text(header.$1, style: const TextStyle(color: LearnHub.ink)),
                      heading: true),
                  cell(Text(header.$2, style: const TextStyle(color: LearnHub.ink)),
                      heading: true),
                ]),
              for (final row in table.rows)
                TableRow(children: [
                  cell(SelectableText(row.label)),
                  cell(Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Câu ${row.number}'),
                      _answerField(row.number),
                    ],
                  )),
                ]),
            ],
          ),
        ],
      ),
    );
  }

  Widget _question(Map<String, dynamic> q, bool showGroup,
      ReadingPreviewFormat format) {
    final number = q['question_number'] as int;
    final prompt = _plain(q['question_text']);
    final more = _plain(q['question_html']);
    final blank = format.inlineBlank;
    final colors = AppColors.of(context);
    Widget option(ReadingPreviewOption choice, {bool compact = false}) =>
        ChoiceChip(
          label: Text(compact ? choice.label : '${choice.value}. ${choice.label}'),
          showCheckmark: false,
          selected: _choices[number] == choice.value,
          selectedColor: LearnHub.sky,
          labelStyle: TextStyle(color: _choices[number] == choice.value
              ? LearnHub.ink : colors.onSurface),
          onSelected: (selected) => _setAnswer(number, selected ? choice.value : ''),
        );
    final compact = format.options.every((choice) => choice.value == choice.label);
    return Padding(
      key: ValueKey('preview-question-$number'),
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showGroup && _plain(q['group_html']).isNotEmpty)
            SelectableText(_plain(q['group_html'])),
          const SizedBox(height: 8),
          Text('Câu $number', style: Theme.of(context).textTheme.titleSmall),
          if (blank != null)
            LayoutBuilder(builder: (context, constraints) => Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (blank.before.isNotEmpty) Text(blank.before),
                SizedBox(width: math.min(160.0, constraints.maxWidth),
                    child: _answerField(number)),
                if (blank.after.isNotEmpty) Text(blank.after),
              ],
            ))
          else if (prompt.isNotEmpty)
            SelectableText(format.promptWithoutOptions ?? prompt),
          if (prompt.isEmpty && more.isEmpty && !format.acceptsText)
            const Text('Nguồn chưa có nội dung riêng cho câu này.'),
          if (more.isNotEmpty && more != prompt &&
              more != format.optionSource &&
              !(blank != null && prompt.isEmpty))
            SelectableText(more),
          const SizedBox(height: 8),
          if (format.acceptsText && blank == null)
            _answerField(number)
          else if (!format.interactive)
            Text('Chỉ xem', style: Theme.of(context).textTheme.labelMedium)
          else if (format.options.isNotEmpty)
            if (compact)
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (final choice in format.options) option(choice, compact: true),
              ])
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final choice in format.options) option(choice),
                ],
              ),
          const Divider(height: 20),
        ],
      ),
    );
  }

  Widget _listFooter() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: LearningStatePanel(kind: LearningStateKind.loading),
      );
    }
    if (_error != null) {
      return LearningStatePanel(
        kind: LearningStateKind.error,
        message: _error,
        onRetry: () => _load(more: _items.isNotEmpty && _more),
      );
    }
    if (_more) {
      return TextButton(
        onPressed: () => _load(more: true),
        child: const Text('Tải thêm'),
      );
    }
    return const SizedBox(height: 12);
  }

  Future<void> _openTypedOriginal() async {
    if (!mounted || _openingTypedOriginal) return;
    _openingTypedOriginal = true;
    final lease = UserScope.instance.capture();
    FocusScope.of(context).unfocus();
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(
        settings: activeStudyRouteSettings,
        builder: (_) => ReadingTypedOriginalScreen(ownerLease: lease),
      ));
    } finally {
      _openingTypedOriginal = false;
    }
  }

  Widget _catalog(List<ReadingCatalogItem> visible) {
    final grouped = <int, List<ReadingCatalogItem>>{};
    for (final item in visible) {
      grouped.putIfAbsent(item.book, () => []).add(item);
    }
    return PageStorage(
      bucket: _catalogBucket,
      child: ListView(
        key: const PageStorageKey('reading-cambridge-books'),
        controller: _catalogScroll,
        padding: const EdgeInsets.fromLTRB(14, 12, 17, 16),
        children: [
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Tìm bộ đề',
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
          const SizedBox(height: 12),
          if (kDebugMode && widget.archivedFixtureSizes.contains(6)) ...[
          HubTile(
            key: const ValueKey('reading-original-entry'),
            icon: Icons.fact_check_outlined,
            title: 'Luyện đọc có chấm',
            description: 'Bài luyện StudyDeck · 6 câu',
            tint: LearnHub.mint,
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => const ReadingOriginalPracticeScreen(),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ],
          Text('Đề thi Cambridge',
              style: Theme.of(context).textTheme.headlineSmall),
          if (_items.isNotEmpty)
            Text(_more
                ? 'Reading · Đã tải ${_items.length} đề'
                : 'Reading · ${_items.length} đề'),
          const SizedBox(height: 12),
          if (!_loading && _error == null && _items.isEmpty)
            LearningStatePanel(
              kind: LearningStateKind.empty,
              title: 'Chưa có đề Reading',
              message: 'Tải lại để cập nhật danh sách đề.',
              onRetry: _load,
            )
          else if (!_loading && _error == null && visible.isEmpty)
            LearningStatePanel(
              kind: LearningStateKind.empty,
              title: 'Chưa có bài Reading phù hợp.',
              message: _more
                  ? 'Tải thêm đề hoặc thử từ khóa khác.'
                  : 'Thử từ khóa khác hoặc xóa tìm kiếm.',
            ),
          for (final entry in grouped.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: HubTile(
                key: ValueKey('reading-book-${entry.key}'),
                icon: Icons.auto_stories_rounded,
                title: entry.key > 0 ? 'Cambridge IELTS ${entry.key}' : 'Đề khác',
                description: '${entry.value.length} đề${_more || _search.text.trim().isNotEmpty ? ' đã tìm thấy' : ''}',
                tint: LearnHub.mint,
                onTap: () {
                  FocusScope.of(context).unfocus();
                  _openBook(entry.key);
                },
              ),
            ),
          _listFooter(),
          if (kDebugMode && widget.archivedFixtureSizes.contains(40) && _search.text.trim().isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: HubTile(
                key: const ValueKey('reading-original-extended-entry'),
                icon: Icons.fact_check_outlined,
                title: 'Luyện đọc 40 câu',
                description: 'Bài luyện StudyDeck · 3 bài đọc · Có chấm',
                tint: LearnHub.mint,
                onTap: () {
                  final lease = UserScope.instance.capture();
                  Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => ReadingOriginalPracticeScreen(
                        extended: true,
                        ownerLease: lease,
                      ),
                    ),
                  );
                },
              ),
            ),
          if (kDebugMode && widget.archivedFixtureSizes.contains(15) && _search.text.trim().isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: HubTile(
                key: const ValueKey('reading-original-typed-entry'),
                icon: Icons.fact_check_outlined,
                title: 'Luyện đọc 15 câu',
                description: 'StudyDeck · Ghép tiêu đề, điền từ, trắc nghiệm',
                tint: LearnHub.mint,
                onTap: _openTypedOriginal,
              ),
            ),
        ],
      ),
    );
  }

  Widget _scoreSlot(ReadingCatalogItem item) {
    final ready = _bookReady[item.id];
    final failure = _bookFailures[item.id];
    final pending = _bookChecked.contains(item.id) &&
        ready == null && failure == null;
    // Keep the same position for checking, retry and verified scoring.
    // No dormant score button or invented eligibility for a failed check.
    return LayoutBuilder(builder: (context, bounds) {
      final theme = Theme.of(context);
      const states = <WidgetState>{};
      double actionHeight(String label, ButtonStyle? style) {
        final padding = (style?.padding?.resolve(states) ??
                const EdgeInsets.symmetric(horizontal: 20, vertical: 14))
            .resolve(Directionality.of(context));
        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: style?.textStyle?.resolve(states) ?? theme.textTheme.labelLarge,
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
        )..layout(maxWidth: math.max(1.0, bounds.maxWidth - padding.horizontal));
        final height = math.max(
          math.max(48.0, style?.minimumSize?.resolve(states)?.height ?? 48.0),
          painter.height + padding.vertical,
        ).ceilToDouble();
        painter.dispose();
        return height;
      }

      final height = math.max(
        actionHeight('Làm đề 40 câu', theme.filledButtonTheme.style),
        actionHeight('Kiểm tra lại chấm điểm', theme.outlinedButtonTheme.style),
      );
      return SizedBox(
        width: double.infinity,
        height: height,
        child: ready != null && ready.lease.isCurrent
            ? PrimaryButton(
                label: 'Làm đề 40 câu',
                onPressed: _openingScoredExam
                    ? null
                    : () => _openScoredExam(candidate: ready, item: item),
              )
            : failure != null
                ? SecondaryButton(
                    label: 'Kiểm tra lại chấm điểm',
                    onPressed: () => _retryBookScoring(item, failure),
                  )
                : pending
                    ? Center(
                        child: Text('Đang kiểm tra…',
                            style: theme.textTheme.bodySmall),
                      )
                    : null,
      );
    });
  }

  Widget _testTile(ReadingCatalogItem item) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DecoratedBox(
          decoration: LearnHub.surface(context),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: LearnHub.surface(
                          context, color: LearnHub.sky, radius: 9, depth: 0),
                      child: Text('Test ${item.number}',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: LearnHub.ink)),
                    ),
                    Text('${item.questionCount} câu'),
                  ],
                ),
                if (item.title.isNotEmpty &&
                    !RegExp(r'^Cambridge(?: IELTS)? \d+[ ·-]*Test \d+$',
                            caseSensitive: false)
                        .hasMatch(item.title.trim())) ...[
                  const SizedBox(height: 6),
                  Text(item.title, style: Theme.of(context).textTheme.bodyMedium),
                ],
                const SizedBox(height: 8),
                if (_candidate(item)) ...[
                  _scoreSlot(item),
                  const SizedBox(height: 4),
                ],
                SecondaryButton(label: 'Xem đề',
                    onPressed: _loading ? null : () => _open(item)),
              ],
            ),
          ),
        ),
      );

  Widget _bookCatalog() => PageStorage(
        bucket: _bookBucket,
        child: ListView(
          key: PageStorageKey('reading-tests-$_book'),
          controller: _bookScroll,
          padding: const EdgeInsets.fromLTRB(14, 12, 17, 16),
          children: [
            for (final item in _items.where((i) => i.book == _book))
              _testTile(item),
            _listFooter(),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final visible = _items
        .where((item) =>
            '${item.title} Cambridge ${item.book} Test ${item.number} Cambridge IELTS ${item.book} Test ${item.number}'
                .toLowerCase()
                .contains(_search.text.trim().toLowerCase()))
        .toList();
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return StudyTimeRoutePhase(
      active: _selected != null && !_loading && _error == null && _sections.isNotEmpty,
      child: PopScope(
        canPop: _selected == null && _book == null,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          if (_selected != null) {
            _backFromDetail();
          } else if (_book != null) {
            _backToBooks();
          }
        },
        child: Scaffold(
          bottomNavigationBar: keyboardOpen
              ? null
              : _reviewOpen
                  ? _footer([
                      PrimaryButton(
                          label: 'Xem lại câu hỏi', onPressed: _returnToQuestions),
                      const SizedBox(height: 10),
                      SecondaryButton(label: 'Về danh sách đề', onPressed: _back),
                    ])
                  : _openedFromHome && _ready != null && _error == null
                      ? _footer([
                          PrimaryButton(
                            label: 'Làm đề 40 câu',
                            onPressed: _openingScoredExam
                                ? null : () => _openScoredExam(),
                          ),
                        ])
                      : _selected != null && !_loading && _error == null &&
                              _questionsTab && _interactive.isNotEmpty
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
                  : _selected != null
                      ? _testTitle
                      : _book != null
                          ? (_book! > 0 ? 'Cambridge IELTS $_book' : 'Đề khác')
                          : 'Reading'),
              leading: AppBackButton(
                  onPressed: _selected != null
                      ? _backFromDetail
                      : _book != null ? _backToBooks : null)),
          body: ResponsiveContent(
              reading: true,
              child: _selected == null
                  ? _book == null ? _catalog(visible) : _bookCatalog()
                  : _loading
                      ? const LearningStatePanel(kind: LearningStateKind.loading)
                      : _error != null
                          ? LearningStatePanel(
                              kind: LearningStateKind.error,
                              message: _error,
                              onRetry: () => _open(_selected!, fromHome: _openedFromHome),
                            )
                          : _reviewOpen
                              ? _review()
                              : _exercise()),
        )));
  }
}
