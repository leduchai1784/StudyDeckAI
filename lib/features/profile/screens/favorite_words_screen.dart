import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/edu_word.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/favorite_words_resolver.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/learning_ui.dart';

/// Fresh, owner-bound favorite selected by this screen after source/star
/// revalidation. Route callers cannot construct it from arbitrary word data.
class FavoriteStudyLaunch {
  const FavoriteStudyLaunch._(this.word, this.lease);
  final EduWord word;
  final UserLease lease;
}

class FavoriteWordsScreen extends StatefulWidget {
  const FavoriteWordsScreen({super.key, this.loadCatalog, this.catalogFactory,
    this.launchLease});
  final UserLease? launchLease;
  final Future<List<Map<String, dynamic>>> Function()? loadCatalog;
  final CloudLearningCatalog Function()? catalogFactory;
  @override
  State<FavoriteWordsScreen> createState() => _FavoriteWordsScreenState();
}

class _FavoriteWordsScreenState extends State<FavoriteWordsScreen> {
  late final _lease = widget.launchLease ?? UserScope.instance.capture();
  late final _progress = FlashcardProgressService();
  final _saving = <int>{};
  List<FavoriteWordMatch> _words = const [];
  Set<int> _ids = {};
  bool _loading = true, _error = false;
  bool _fetching = false, _opening = false;
  static const _readLimit = Duration(seconds: 20);
  int _requestVersion = 0;

  FavoriteWordsResolver get _resolver => FavoriteWordsResolver(_progress, _lease,
      catalogFactory: widget.catalogFactory, loadLocalCatalog: widget.loadCatalog);
  final _search = TextEditingController();
  String get _query => _search.text.trim();
  int _limit = 40;
  bool get _authorized => _lease.owner != null && _lease.isCurrent;
  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _load();
  }

  void _scopeChanged() {
    if (mounted && !_authorized) {
      setState(() {
        ++_requestVersion;
        _words = const [];
        _ids = {};
        _search.clear();
        _limit = 40;
      });
    }
  }

  @override
  void dispose() {
    ++_requestVersion;
    UserScope.instance.removeListener(_scopeChanged);
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted || !_authorized || _fetching || _saving.isNotEmpty) {
      return;
    }
    _fetching = true;
    ++_requestVersion;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final ids = await _progress.getFavoriteWordIds();
      final matched = await _resolver.resolve(ids).timeout(_readLimit);
      if (!mounted || !_lease.isCurrent) return;
      // Catalog verification can take longer than a star update in another
      // view. Publish only matches still saved by this owner. A newly
      // saved ID is unresolved until it is verified on the next load.
      final currentIds = await _progress.getFavoriteWordIds();
      if (mounted && _lease.isCurrent) {
        setState(() {
          _ids = currentIds;
          _words = matched
              .where((match) => currentIds.contains(match.word.id))
              .toList();
          if (_ids.isEmpty) {
            _search.clear();
            _limit = 40;
          }
        });
      }
    } catch (_) {
      if (mounted && _lease.isCurrent) setState(() => _error = true);
    } finally {
      _fetching = false;
      if (mounted && _lease.isCurrent) setState(() => _loading = false);
    }
  }

  Future<void> _open(FavoriteWordMatch selected) async {
    if (!_lease.isCurrent || _opening || _fetching ||
        _saving.isNotEmpty) {
      return;
    }
    final version = _requestVersion;
    final route = ModalRoute.of(context);
    final router = GoRouter.of(context);
    final location = router.routeInformationProvider.value.uri;
    bool current() => mounted && _lease.isCurrent &&
        version == _requestVersion && route?.isCurrent == true &&
        router.routeInformationProvider.value.uri == location;
    setState(() => _opening = true);
    try {
      _lease.validate(writing: true);
      final id = selected.word.id;
      final stars = await _progress.getFavoriteWordIds();
      _lease.validate(writing: true);
      if (!current()) return;
      final fresh = stars.contains(id)
          ? (await _resolver.resolve({id}).timeout(_readLimit)).firstOrNull
          : null;
      if (!current()) return;
      if (fresh == null || !fresh.matchesSelection(selected)) {
        // A changed/revoked source must not open the old customWords route.
        // Keep saved IDs; only update the visible snapshot.
        setState(() {
          if (!stars.contains(id)) _ids.remove(id);
          _words = _words.where((match) => match.word.id != id).toList();
          if (_ids.isEmpty) {
            _search.clear();
            _limit = 40;
          }
        });
        _showUnavailable();
        return;
      }
      // Recheck the star and owner after the remote read, in case another
      // operation removed it while this request was pending.
      final currentStars = await _progress.getFavoriteWordIds();
      if (!current()) return;
      if (!currentStars.contains(id)) {
        setState(() {
          _ids.remove(id);
          _words = _words.where((match) => match.word.id != id).toList();
          if (_ids.isEmpty) {
            _search.clear();
            _limit = 40;
          }
        });
        _showUnavailable();
        return;
      }
      if (!mounted || !current()) return;
      await router.push('/flashcard-review', extra: {
        'level': 'FAVORITES',
        'levelTitle': 'Từ vựng yêu thích',
        'customWords': <EduWord>[fresh.word],
        'favoriteStudyLaunch': FavoriteStudyLaunch._(fresh.word, _lease),
        'sourceLease': _lease,
        'mode': 'study',
      });
      if (current()) await _load();
    } catch (_) {
      if (current()) {
        setState(() => _error = true);
        _showUnavailable();
      }
    } finally {
      if (mounted && _lease.isCurrent) setState(() => _opening = false);
    }
  }

  void _showUnavailable() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Chưa xác nhận được từ đã lưu. Tải lại danh sách để thử lại.'),
    ));
  }

  Future<void> _remove(EduWord word) async {
    if (!mounted ||
        !_lease.isCurrent ||
        _fetching ||
        _opening ||
        !_saving.add(word.id)) {
      return;
    }
    setState(() {});
    try {
      await _progress.removeFavoriteWordId(word.id);
      if (mounted && _lease.isCurrent) {
        setState(() {
          _ids.remove(word.id);
          _words = _words.where((match) => match.word.id != word.id).toList();
          if (_ids.isEmpty) {
            _search.clear();
            _limit = 40;
          }
        });
      }
    } catch (_) {
      if (mounted && _lease.isCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Chưa bỏ được yêu thích. Vui lòng thử lại.')));
      }
    } finally {
      _saving.remove(word.id);
      if (mounted && _lease.isCurrent) setState(() {});
    }
  }

  Widget _searchField() => TextField(
        controller: _search,
        enabled: !_loading && !_opening && !_error,
        decoration: InputDecoration(
          labelText: 'Tìm từ đã lưu',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Xóa tìm kiếm',
                  onPressed: () => setState(() {
                    _search.clear();
                    _limit = 40;
                  }),
                  icon: const Icon(Icons.close_rounded),
                ),
        ),
        onChanged: (_) => setState(() => _limit = 40),
      );

  Widget _wordCard(FavoriteWordMatch match) {
    final word = match.word;
    final busy = _opening || _saving.contains(word.id);
    final openBusy = _opening || _saving.isNotEmpty;
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final detail = [
      word.formattedTranscription,
      word.formattedPartOfSpeech,
    ].where((part) => part.isNotEmpty).join(' · ');
    return Card(
      key: ValueKey('favorite-word-${word.id}'),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.card),
              key: ValueKey('favorite-open-${word.id}'),
              onTap: openBusy ? null : () => _open(match),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(word.title, style: type.titleMedium),
                    if (detail.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.s4),
                      Text(detail,
                          style: type.bodyMedium
                              ?.copyWith(color: colors.onSurfaceVariant)),
                    ],
                    if (word.displayMeaning.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.s4),
                      Text(word.displayMeaning, style: type.bodyMedium),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.s4),
            child: IconButton(
              tooltip: 'Bỏ yêu thích ${word.title}',
              onPressed: busy ? null : () => _remove(word),
              icon: _saving.contains(word.id)
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.favorite_rounded,
                      color: busy ? colors.onSurfaceVariant : colors.primary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _unresolvedPanel(int count, {required bool all}) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (all) ...[
                Text('Chưa xác nhận được từ đã lưu',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: AppSpace.s4),
              ],
              Text(
                  '$count từ đã lưu chưa xác nhận được nguồn hoặc quyền học hiện tại.'),
              const SizedBox(height: AppSpace.s4),
              const Text('Mục yêu thích vẫn được giữ lại.'),
              TextButton(
                onPressed: _saving.isEmpty && !_opening ? _load : null,
                child: const Text('Tải lại danh sách'),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final words = _authorized
        ? _words
            .where((match) => '${match.word.title} ${match.word.displayMeaning}'
                .toLowerCase()
                .contains(_query.toLowerCase()))
            .toList()
        : <FavoriteWordMatch>[];
    final unresolved = _ids.length - _words.length;
    return LearningPage(
      title: 'Từ vựng yêu thích',
      showBackButton: true,
      onRefresh: _authorized && _saving.isEmpty && !_opening && !_loading
          ? _load
          : null,
      children: [
        if (widget.launchLease != null && !_lease.isCurrent)
          const LearningStatePanel(kind: LearningStateKind.error,
              title: 'Phiên đăng nhập đã thay đổi')
        else if (!_authorized)
          const LearningStatePanel(kind: LearningStateKind.unauthorized)
        else ...[
          if (!_loading && !_error) ...[
            Text('${_ids.length} từ đã lưu',
                style: Theme.of(context).textTheme.titleMedium),
            Text('Trên thiết bị này',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: AppSpace.s12),
          ],
          // Keep the search field in place during a refresh, but never show
          // unverified word content from the previous snapshot.
          if (_ids.isNotEmpty) ...[
            _searchField(),
            const SizedBox(height: AppSpace.s12),
          ],
          if (_loading)
            const LearningStatePanel(kind: LearningStateKind.loading)
          else if (_error)
            LearningStatePanel(
              kind: LearningStateKind.error,
              message:
                  'Chưa xác nhận được nguồn của các từ đã lưu. Yêu thích vẫn được giữ nguyên.',
              onRetry: _load,
            )
          else ...[
            if (_opening) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: AppSpace.s4),
              const Text('Đang kiểm tra nguồn học…'),
              const SizedBox(height: AppSpace.s8),
            ],
            if (_words.isNotEmpty && _query.isNotEmpty) ...[
              Text('${words.length} kết quả'),
              const SizedBox(height: AppSpace.s8),
            ],
            if (unresolved > 0) ...[
              _unresolvedPanel(unresolved, all: _words.isEmpty),
              const SizedBox(height: AppSpace.s8),
            ],
            if (_ids.isEmpty) ...[
              const LearningStatePanel(
                kind: LearningStateKind.empty,
                title: 'Chưa có từ yêu thích để hiển thị',
                message:
                    'Chạm biểu tượng trái tim trong thư viện từ vựng để lưu từ.',
              ),
              const SizedBox(height: AppSpace.s12),
              OutlinedButton(
                onPressed: () => context.go('/learning/vocabulary'),
                child: const Text('Mở thư viện từ vựng'),
              ),
            ] else if (_words.isNotEmpty && words.isEmpty)
              const LearningStatePanel(
                kind: LearningStateKind.empty,
                title: 'Không tìm thấy từ',
                message: 'Thử từ khóa khác.',
              ),
            for (final match in words.take(_limit)) ...[
              _wordCard(match),
              const SizedBox(height: AppSpace.s4),
            ],
            if (words.length > _limit)
              OutlinedButton(
                onPressed: () => setState(() => _limit += 40),
                child: const Text('Xem thêm từ'),
              ),
          ],
        ],
      ],
    );
  }
}
