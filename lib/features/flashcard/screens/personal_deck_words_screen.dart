import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/edu_word.dart';
import '../../../models/user_custom_deck.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../services/tts_service.dart';
import '../../../shared/responsive/responsive_builder.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../widgets/vocabulary_audio_feedback.dart';

/// Current, owner-scoped inventory for one private deck. No catalog fallback.
class PersonalDeckWordsScreen extends StatefulWidget {
  const PersonalDeckWordsScreen({
    super.key,
    required this.deckId,
    required this.lease,
  });

  final String deckId;
  final UserLease lease;

  @override
  State<PersonalDeckWordsScreen> createState() => _PersonalDeckWordsScreenState();
}

class _PersonalDeckWordsScreenState extends State<PersonalDeckWordsScreen> {
  final _service = FlashcardProgressService();
  final _search = TextEditingController();
  final _tts = TtsService();
  final _playbackOwner = Object();
  bool _wordSheetOpen = false;
  UserCustomDeck? _deck;
  List<EduWord> _words = const [];
  int? _reviewed;
  int? _quizCount;
  bool _loading = true;
  bool _error = false;
  bool _busy = false;
  int _version = 0;

  bool get _authorized => widget.lease.owner != null && widget.lease.isCurrent;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _load();
  }

  void _scopeChanged() {
    if (!mounted || _authorized) return;
    ++_version;
    _tts.stopOwned(_playbackOwner);
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    setState(() {
      _deck = null;
      _words = const [];
      _reviewed = null;
      _quizCount = null;
      _search.clear();
    });
  }

  @override
  void dispose() {
    ++_version;
    UserScope.instance.removeListener(_scopeChanged);
    _search.dispose();
    _tts.stopOwned(_playbackOwner);
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted || !_authorized) return;
    final version = ++_version;
    bool current() => mounted && _authorized && version == _version;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final decks = await _service.getCustomDecks(strict: true);
      final deck = decks.where((item) => item.id == widget.deckId).firstOrNull;
      if (deck == null) throw StateError('Deck removed');
      final all = await _service.getCustomWords(strict: true);
      final membership = {for (final item in decks) item.id: <int>{}};
      for (final word in all) {
        membership[word.customDeckId ?? 'default_personal']?.add(word.id);
      }
      final words = all.where((word) =>
          (word.customDeckId ?? 'default_personal') == widget.deckId).toList();
      final counts = await _service.getVerifiedPersonalReviewedCounts(membership);
      int? quizCount;
      try {
        quizCount = (await _service.getPersonalQuizWords(widget.deckId)).length;
      } catch (_) {
        // An ambiguous legacy history key cannot establish a valid quiz.
      }
      if (current()) {
        setState(() {
          _deck = deck;
          _words = words;
          _reviewed = counts?[widget.deckId];
          _quizCount = quizCount;
          _loading = false;
        });
      }
    } catch (_) {
      if (current()) {
        setState(() {
          _deck = null;
          _words = const [];
          _reviewed = null;
          _quizCount = null;
          _error = true;
          _loading = false;
        });
      }
    }
  }

  Future<void> _openForm([EduWord? word]) async {
    if (!_authorized || _busy || _loading || _error) return;
    setState(() => _busy = true);
    try {
      FocusScope.of(context).unfocus();
      final saved = await context.push<bool>('/create-flashcard', extra: {
        'preselectedDeckId': widget.deckId,
        'personalLease': widget.lease,
        if (word != null) 'editWord': word,
      });
      if (!mounted || !_authorized) return;
      // A renamed or newly added word may no longer match the old query.
      if (saved == true) _search.clear();
      await _load();
    } finally {
      if (mounted && _authorized) setState(() => _busy = false);
    }
  }

  Future<void> _learn({bool quiz = false}) async {
    if (!_authorized || _busy || _loading || _error) return;
    setState(() => _busy = true);
    try {
      final decks = await _service.getCustomDecks(strict: true);
      final deck = decks.where((item) => item.id == widget.deckId).firstOrNull;
      final words = quiz
          ? await _service.getPersonalQuizWords(widget.deckId)
          : (await _service.getCustomWords(strict: true)).where((word) =>
              (word.customDeckId ?? 'default_personal') == widget.deckId).toList();
      if (!mounted || !_authorized || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (deck == null || words.length < (quiz ? 2 : 1)) {
        await _load();
        _message('Bộ thẻ đã thay đổi. Hãy kiểm tra lại.');
        return;
      }
      if (quiz) {
        await context.push('/deck-quiz', extra: {
          'deckId': deck.id,
          'deckTitle': deck.name,
          'personalLease': widget.lease,
        });
      } else {
        await context.push('/flashcard-review', extra: {
          'level': 'PERSONAL',
          'personalDeckId': deck.id,
          'personalLease': widget.lease,
          'levelTitle': deck.name,
          'mode': 'study',
          'customWords': words,
        });
      }
      if (mounted && _authorized) await _load();
    } catch (_) {
      _message('Chưa xác nhận được bộ thẻ. Vui lòng thử lại.');
    } finally {
      if (mounted && _authorized) setState(() => _busy = false);
    }
  }

  void _message(String message) {
    if (mounted && _authorized) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _remove(EduWord word) async {
    if (!_authorized || _busy || _loading) return;
    setState(() => _busy = true);
    try {
      final approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => ListenableBuilder(
          listenable: UserScope.instance,
          builder: (_, __) => !_authorized
              ? AlertDialog(
                  content: const Text('Phiên đăng nhập đã thay đổi.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Đóng')),
                  ],
                )
              : AlertDialog(
                  scrollable: true,
                  title: const Text('Bỏ từ khỏi bộ thẻ?'),
                  content: Text(
                    '"${word.title}" sẽ không còn trong bộ này. Từ đã lưu và kết quả học cũ vẫn được giữ trên thiết bị.',
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Huỷ')),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.of(ctx).error,
                        foregroundColor: AppColors.of(ctx).onError,
                      ),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Bỏ khỏi bộ thẻ'),
                    ),
                  ],
                ),
        ),
      );
      if (approved == true && mounted && _authorized) {
        await _service.removeCustomWordFromDeck(widget.deckId, word);
        if (mounted && _authorized) await _load();
      }
    } catch (_) {
      _message('Chưa bỏ được từ. Hãy tải lại danh sách và thử lại.');
    } finally {
      if (mounted && _authorized) setState(() => _busy = false);
    }
  }

  Future<void> _showWord(EduWord word) async {
    if (!_authorized || _busy || _loading) return;
    _wordSheetOpen = true;
    setState(() => _busy = true);
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) => ListenableBuilder(
          listenable: UserScope.instance,
          builder: (context, _) => SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(child: Text(
                        _authorized ? word.title : 'Phiên đăng nhập đã thay đổi.',
                        style: Theme.of(context).textTheme.titleLarge,
                      )),
                      IconButton(
                        tooltip: 'Đóng',
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ]),
                    if (_authorized)
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (word.formattedTranscription.isNotEmpty)
                                    Text(word.formattedTranscription,
                                        style: AppTheme.ipaStyle(context: context, fontSize: 16)),
                                  if (word.formattedPartOfSpeech.isNotEmpty)
                                    Text(word.formattedPartOfSpeech),
                                  IconButton(
                                    tooltip: 'Nghe phát âm',
                                    icon: const Icon(Icons.volume_up_rounded),
                                    onPressed: () {
                                      if (_authorized && _wordSheetOpen) {
                                        playVocabularyWord(context, _tts, word.title,
                                          owner: _playbackOwner,
                                          isCurrent: () => mounted && _authorized && _wordSheetOpen,
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                              for (final (label, value) in [
                                ('Nghĩa', word.displayMeaning),
                                ('Định nghĩa', word.description),
                                ('Giải thích', word.videscription),
                                ('Ví dụ', word.example),
                                ('Dịch ví dụ', word.exampleVi),
                              ])
                                if (value.isNotEmpty) ...[
                                  const SizedBox(height: AppSpace.s12),
                                  Text(label, style: Theme.of(context).textTheme.titleSmall),
                                  const SizedBox(height: AppSpace.s4),
                                  Text(value),
                                ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    } finally {
      _wordSheetOpen = false;
      _tts.stopOwned(_playbackOwner);
      if (mounted && _authorized) setState(() => _busy = false);
    }
  }

  Widget _wordCard(BuildContext context, EduWord word) {
    final detail = [word.formattedTranscription, word.formattedPartOfSpeech]
        .where((part) => part.isNotEmpty).join(' · ');
    return Card(
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              key: ValueKey('personal-word-detail-${word.id}'),
              onTap: _busy ? null : () => _showWord(word),
              borderRadius: BorderRadius.circular(AppRadius.card),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(word.title, style: Theme.of(context).textTheme.titleMedium),
                    if (detail.isNotEmpty) Text(detail,
                        style: Theme.of(context).textTheme.bodySmall),
                    if (word.displayMeaning.isNotEmpty) Text(word.displayMeaning),
                  ],
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Quản lý ${word.title}',
            enabled: !_busy,
            onSelected: (value) {
              if (value == 'edit') {
                _openForm(word);
              } else if (value == 'remove') {
                _remove(word);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Sửa từ')),
              PopupMenuItem(value: 'remove', child: Text('Bỏ khỏi bộ thẻ')),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _authorized && !_loading && !_error && _deck != null;
    final query = _search.text.trim().toLowerCase();
    final visible = _words.where((word) =>
        '${word.title} ${word.displayMeaning}'.toLowerCase().contains(query));
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Bộ thẻ'),
        actions: [
          if (ready)
            IconButton(
              tooltip: 'Thêm từ',
              onPressed: _busy ? null : () => _openForm(),
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      bottomNavigationBar: ready && _words.isNotEmpty &&
              MediaQuery.viewInsetsOf(context).bottom == 0
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s12),
                child: LayoutBuilder(builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                  final sideBySide = constraints.maxWidth >=
                      300 * scale.clamp(1, 2);
                  final width = sideBySide
                      ? (constraints.maxWidth - AppSpace.s8) / 2
                      : constraints.maxWidth;
                  // The shared grid expands vertically. The fixed bottom bar
                  // must wrap its actions instead, leaving room for the list.
                  return Wrap(
                    spacing: AppSpace.s8,
                    runSpacing: AppSpace.s8,
                    children: [
                      SizedBox(width: width, child: FilledButton(
                        onPressed: _busy ? null : () => _learn(),
                        child: const Text('Học bộ này'),
                      )),
                      SizedBox(width: width, child: OutlinedButton(
                        onPressed: _busy || (_quizCount ?? 0) < 2
                            ? null : () => _learn(quiz: true),
                        child: const Text('Kiểm tra'),
                      )),
                    ],
                  );
                }),
              ),
            )
          : null,
      body: ResponsiveContent(
        child: !_authorized
            ? const LearningStatePanel(kind: LearningStateKind.unauthorized)
            : _loading
                ? const LearningStatePanel(kind: LearningStateKind.loading)
                : _error
                    ? LearningStatePanel(
                        kind: LearningStateKind.error,
                        message: 'Bộ thẻ không còn khả dụng hoặc chưa xác nhận được dữ liệu.',
                        onRetry: _load,
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.all(AppSpace.s16),
                          children: [
                            Text(_deck!.name,
                                key: const ValueKey('personal-deck-full-name'),
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(height: AppSpace.s8),
                            Text('${_words.length} thẻ từ vựng',
                                style: Theme.of(context).textTheme.titleMedium),
                            if (_deck!.description.isNotEmpty) Text(_deck!.description),
                            if (_words.isNotEmpty) ...[
                              const SizedBox(height: AppSpace.s8),
                              Text(_reviewed == null
                                  ? 'Chưa xác nhận được tiến độ'
                                  : '$_reviewed/${_words.length} thẻ đã xác nhận'),
                              if (_reviewed != null) ...[
                                const SizedBox(height: AppSpace.s4),
                                LinearProgressIndicator(value: _reviewed! / _words.length),
                              ],
                              if ((_quizCount ?? 0) < 2) ...[
                                const SizedBox(height: AppSpace.s8),
                                Text(_quizCount == null
                                    ? 'Chưa xác nhận được bộ kiểm tra.'
                                    : 'Kiểm tra cần ít nhất hai từ có nghĩa khác nhau.'),
                              ],
                              const SizedBox(height: AppSpace.s12),
                              TextField(
                                controller: _search,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  labelText: 'Tìm từ trong bộ',
                                  prefixIcon: const Icon(Icons.search),
                                  suffixIcon: _search.text.isEmpty ? null : IconButton(
                                    tooltip: 'Xóa tìm kiếm',
                                    icon: const Icon(Icons.close),
                                    onPressed: () => setState(_search.clear),
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpace.s8),
                              if (query.isNotEmpty) Text('${visible.length} kết quả'),
                              if (visible.isEmpty)
                                const LearningStatePanel(
                                  kind: LearningStateKind.empty,
                                  title: 'Không tìm thấy từ',
                                  message: 'Thử từ khóa khác.',
                                ),
                              for (final word in visible) ...[
                                _wordCard(context, word),
                                const SizedBox(height: AppSpace.s4),
                              ],
                            ] else ...[
                              const SizedBox(height: AppSpace.s12),
                              const LearningStatePanel(
                                kind: LearningStateKind.empty,
                                title: 'Chưa có từ trong bộ thẻ',
                                message: 'Thêm từ đầu tiên để bắt đầu học.',
                              ),
                              const SizedBox(height: AppSpace.s12),
                              FilledButton.icon(
                                onPressed: _busy ? null : () => _openForm(),
                                icon: const Icon(Icons.add),
                                label: const Text('Thêm từ đầu tiên'),
                              ),
                            ],
                          ],
                        ),
                      ),
      ),
    );
  }
}
