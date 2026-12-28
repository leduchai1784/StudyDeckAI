import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/custom_loading.dart';
import '../../../core/storage/user_scope.dart';
import '../services/tutor_local_lookup.dart';

/// Separate deterministic lookup, never a Tutor conversation or RAG grant.
Future<void> showTutorLocalLookup(BuildContext context,
        {Future<TutorLocalLookup> Function()? loadLookup}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .9,
        child: TutorLocalLookupSheet(loadLookup: loadLookup),
      ),
    );

class TutorLocalLookupSheet extends StatefulWidget {
  const TutorLocalLookupSheet({super.key, this.loadLookup});

  @visibleForTesting
  final Future<TutorLocalLookup> Function()? loadLookup;

  @override
  State<TutorLocalLookupSheet> createState() => _TutorLocalLookupSheetState();
}

class _TutorLocalLookupSheetState extends State<TutorLocalLookupSheet> {
  final _query = TextEditingController();
  final _sourceAnchor = GlobalKey();
  final _matchesAnchor = GlobalKey();
  int _resultGeneration = 0;
  TutorLocalLookup? _lookup;
  TutorLocalSource? _source;
  List<TutorLocalSource> _matches = const [];
  bool _loading = true, _error = false, _searched = false, _related = false;
  late int _scopeGeneration;

  @override
  void initState() {
    super.initState();
    _scopeGeneration = UserScope.instance.generation;
    UserScope.instance.addListener(_clearOnScopeChange);
    _load();
  }

  Future<void> _load() async {
    try {
      final lookup =
          await (widget.loadLookup ?? TutorLocalLookup.load)();
      if (!mounted) return;
      setState(() {
        _lookup = lookup;
        _loading = false;
        _error = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _resultGeneration++;
        _lookup = null;
        _source = null;
        _matches = const [];
        _related = false;
        _loading = false;
        _error = true;
      });
    }
  }

  void _clearOnScopeChange() {
    if (!mounted || _scopeGeneration == UserScope.instance.generation) return;
    _scopeGeneration = UserScope.instance.generation;
    // Public sources are safe for guests, but a typed question must not be
    // visible after sign-out or an account change on the same device.
    _query.clear();
    setState(() {
      _resultGeneration++;
      _source = null;
      _matches = const [];
      _related = false;
      _searched = false;
    });
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_clearOnScopeChange);
    _query.dispose();
    super.dispose();
  }

  void _search() {
    final lookup = _lookup;
    if (lookup == null || _query.text.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _resultGeneration++;
      _searched = true;
      _matches = lookup.candidates(_query.text);
      _related = false;
      if (_matches.isEmpty) {
        _matches = lookup.relatedCandidates(_query.text);
        _related = _matches.isNotEmpty;
      }
      // Related suggestions always require the learner to select a note.
      _source = !_related && _matches.length == 1 ? _matches.single : null;
    });
  }

  bool _currentScope(int scope) =>
      mounted && UserScope.instance.generation == scope;

  void _scrollToResult(GlobalKey anchor) {
    final scope = _scopeGeneration;
    final generation = _resultGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_currentScope(scope) || generation != _resultGeneration) return;
      final target = anchor.currentContext;
      if (target != null) Scrollable.ensureVisible(target);
    });
  }

  void _chooseCatalog(TutorLocalSource source, int scope) {
    if (!_currentScope(scope) || !(_lookup?.sources.contains(source) ?? false)) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _resultGeneration++;
      _query.text = source.title;
      // A selected catalog item is its own verified, original note.
      _source = source;
      _matches = const [];
      _related = false;
      _searched = true;
    });
    _scrollToResult(_sourceAnchor);
  }

  void _chooseMatch(TutorLocalSource source, int scope, int generation) {
    if (!_currentScope(scope) ||
        generation != _resultGeneration ||
        !_searched ||
        _source != null ||
        !_matches.contains(source)) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _resultGeneration++;
      // Keep the original question and exact candidates for comparison.
      _source = source;
    });
    _scrollToResult(_sourceAnchor);
  }

  void _returnToMatches(int scope, int generation) {
    if (!_currentScope(scope) ||
        generation != _resultGeneration ||
        _matches.length < 2 ||
        _source == null) {
      return;
    }
    setState(() {
      _resultGeneration++;
      _source = null;
    });
    _scrollToResult(_matchesAnchor);
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final scopeGeneration = _scopeGeneration;
    final resultGeneration = _resultGeneration;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.s16, AppSpace.s8, AppSpace.s8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Tra cứu học liệu', style: type.titleMedium),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CustomLoading())
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpace.s16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Không gọi AI · Chỉ học liệu StudyDeck có sẵn.',
                              style: type.bodySmall),
                          const SizedBox(height: AppSpace.s12),
                          if (_error) ...[
                            Semantics(
                              liveRegion: true,
                              child: const Text(
                                  'Không thể xác minh học liệu trên thiết bị.'),
                            ),
                            const SizedBox(height: AppSpace.s8),
                            OutlinedButton(
                              onPressed: () {
                                setState(() {
                                  _loading = true;
                                  _error = false;
                                });
                                _load();
                              },
                              child: const Text('Thử lại'),
                            ),
                          ] else ...[
                            TextField(
                              key: const ValueKey('tutor-local-query'),
                              controller: _query,
                              textInputAction: TextInputAction.search,
                              minLines: 1,
                              maxLines: 2,
                              maxLength: 2000,
                              onSubmitted: (_) => _search(),
                              onChanged: (_) {
                                if (!_searched) return;
                                setState(() {
                                  _resultGeneration++;
                                  _searched = false;
                                  _source = null;
                                  _matches = const [];
                                  _related = false;
                                });
                              },
                              decoration: const InputDecoration(
                                hintText: 'Nhập từ khóa hoặc câu hỏi',
                                prefixIcon: Icon(Icons.search_rounded),
                              ),
                            ),
                            const SizedBox(height: AppSpace.s8),
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _query,
                              builder: (context, value, _) => FilledButton(
                                key: const ValueKey('tutor-local-search'),
                                onPressed: value.text.trim().isEmpty
                                    ? null
                                    : _search,
                                child: const Text('Tra cứu'),
                              ),
                            ),
                            if (_searched) ...[
                              const SizedBox(height: AppSpace.s16),
                              Semantics(
                                key: _matchesAnchor,
                                liveRegion: true,
                                child: Text(
                                  _source == null
                                      ? (_related
                                          ? 'Gợi ý chủ đề theo cụm từ.'
                                          : (_matches.length > 1
                                              ? 'Có nhiều học liệu liên quan.'
                                              : 'Chưa có học liệu phù hợp.'))
                                      : 'Tìm thấy học liệu liên quan.',
                                  style: type.titleSmall,
                                ),
                              ),
                              if (_source == null &&
                                  (_matches.length > 1 || _related)) ...[
                                const SizedBox(height: AppSpace.s4),
                                Text(
                                    _related
                                        ? 'Chọn một chủ đề để đọc nguồn liên quan. Đây chưa phải câu trả lời.'
                                        : 'Chọn một chủ đề để xem nguồn. Không xếp hạng hoặc kết luận câu hỏi.',
                                    style: type.bodySmall),
                                const SizedBox(height: AppSpace.s8),
                                for (final source in _matches)
                                  OutlinedButton(
                                    key: ValueKey('local-match-${source.id}'),
                                    onPressed: () => _chooseMatch(
                                        source, scopeGeneration, resultGeneration),
                                    child: Text(source.title,
                                        textAlign: TextAlign.center),
                                  ),
                              ],
                              if (_source != null) ...[
                                const SizedBox(height: AppSpace.s4),
                                Text('Không xác nhận toàn bộ câu hỏi.',
                                    style: type.bodySmall),
                                const SizedBox(height: AppSpace.s8),
                                Card(
                                  key: _sourceAnchor,
                                  margin: EdgeInsets.zero,
                                  child: ExpansionTile(
                                    key: ValueKey('local-source-${_source!.id}'),
                                    leading: const Icon(
                                        Icons.library_books_outlined),
                                    title: Text(_source!.title),
                                    subtitle: Text(
                                        'Học liệu StudyDeck · Bản ${_source!.revision}'),
                                    childrenPadding:
                                        const EdgeInsets.all(AppSpace.s12),
                                    children: [
                                      for (final section in _source!.sections)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                              bottom: AppSpace.s8),
                                          child: SelectableText(section),
                                        ),
                                    ],
                                  ),
                                ),
                                if (_matches.length > 1) ...[
                                  const SizedBox(height: AppSpace.s8),
                                  OutlinedButton(
                                    key: const ValueKey('local-other-matches'),
                                    onPressed: () => _returnToMatches(
                                        scopeGeneration, resultGeneration),
                                    child: const Text(
                                        'Xem chủ đề liên quan khác',
                                        textAlign: TextAlign.center),
                                  ),
                                ],
                              ],
                            ],
                            const SizedBox(height: AppSpace.s16),
                            Text('${_lookup!.sources.length} chủ đề có sẵn', style: type.titleSmall),
                            const SizedBox(height: AppSpace.s8),
                            for (final source in _lookup!.sources)
                              OutlinedButton(
                                key: ValueKey('local-topic-${source.id}'),
                                onPressed: () => _chooseCatalog(source, scopeGeneration),
                                child:
                                    Text(source.title, textAlign: TextAlign.center),
                              ),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
