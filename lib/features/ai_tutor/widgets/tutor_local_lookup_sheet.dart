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
  TutorLocalLookup? _lookup;
  TutorLocalSource? _source;
  List<TutorLocalSource> _matches = const [];
  bool _loading = true, _error = false, _searched = false;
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
        _lookup = null;
        _source = null;
        _matches = const [];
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
      _source = null;
      _matches = const [];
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
      _searched = true;
      _matches = lookup.candidates(_query.text);
      _source = _matches.length == 1 ? _matches.single : null;
    });
  }

  void _choose(TutorLocalSource source) {
    FocusScope.of(context).unfocus();
    setState(() {
      _query.text = source.title;
      // A selected catalog item is its own verified, original note.
      _source = source;
      _matches = const [];
      _searched = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final scopeGeneration = _scopeGeneration;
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
                                  _searched = false;
                                  _source = null;
                                  _matches = const [];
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
                                liveRegion: true,
                                child: Text(
                                  _source == null
                                      ? (_matches.length > 1
                                          ? 'Có nhiều học liệu liên quan.'
                                          : 'Chưa có học liệu phù hợp.')
                                      : 'Tìm thấy học liệu liên quan.',
                                  style: type.titleSmall,
                                ),
                              ),
                              if (_source == null && _matches.length > 1) ...[
                                const SizedBox(height: AppSpace.s4),
                                Text('Chọn một chủ đề để xem nguồn. Không xếp hạng hoặc kết luận câu hỏi.',
                                    style: type.bodySmall),
                                const SizedBox(height: AppSpace.s8),
                                for (final source in _matches)
                                  OutlinedButton(
                                    key: ValueKey('local-match-${source.id}'),
                                    onPressed: () {
                                      if (!mounted ||
                                          UserScope.instance.generation != scopeGeneration ||
                                          !_matches.contains(source)) {
                                        return;
                                      }
                                      _choose(source);
                                    },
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
                              ],
                            ],
                            const SizedBox(height: AppSpace.s16),
                            Text('${_lookup!.sources.length} chủ đề có sẵn', style: type.titleSmall),
                            const SizedBox(height: AppSpace.s8),
                            for (final source in _lookup!.sources)
                              OutlinedButton(
                                key: ValueKey('local-topic-${source.id}'),
                                onPressed: () => _choose(source),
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
