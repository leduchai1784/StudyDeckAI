import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/edu_word.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/favorite_words_resolver.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/learning_ui.dart';

class FavoriteWordsScreen extends StatefulWidget {
  const FavoriteWordsScreen({super.key, this.loadCatalog, this.catalogFactory});
  final Future<List<Map<String, dynamic>>> Function()? loadCatalog;
  final CloudLearningCatalog Function()? catalogFactory;
  @override
  State<FavoriteWordsScreen> createState() => _FavoriteWordsScreenState();
}

class _FavoriteWordsScreenState extends State<FavoriteWordsScreen> {
  final _lease = UserScope.instance.capture();
  final _progress = FlashcardProgressService();
  final _saving = <int>{};
  List<FavoriteWordMatch> _words = const [];
  Set<int> _ids = {};
  bool _loading = true, _error = false;
  bool _fetching = false, _opening = false;
  static const _readLimit = Duration(seconds: 20);
  int _requestVersion = 0;

  FavoriteWordsResolver get _resolver => FavoriteWordsResolver(_progress, _lease,
      catalogFactory: widget.catalogFactory, loadLocalCatalog: widget.loadCatalog);
  String _query = '';
  int _limit = 40;
  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _load();
  }

  void _scopeChanged() {
    if (mounted && !_lease.isCurrent) {
      setState(() {
        ++_requestVersion;
        _words = const [];
        _ids = {};
      });
    }
  }

  @override
  void dispose() {
    ++_requestVersion;
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted || !_lease.isCurrent || _fetching || _saving.isNotEmpty) {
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
          if (_words.isEmpty) _query = '';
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
        _saving.contains(selected.word.id)) {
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
        });
        _showUnavailable();
        return;
      }
      if (!mounted || !current()) return;
      await router.push('/flashcard-review', extra: {
        'level': 'FAVORITES',
        'levelTitle': 'Từ vựng yêu thích',
        'customWords': <EduWord>[fresh.word],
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
          if (_words.isEmpty) _query = '';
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

  @override
  Widget build(BuildContext context) {
    final words = _lease.isCurrent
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
        onRefresh: _lease.isCurrent && _saving.isEmpty && !_opening
            ? _load
            : null,
        children: [
          const LearningPageHeader(
              title: 'Những từ bạn đã lưu',
              description:
                  'Yêu thích của tài khoản này trên thiết bị. Chạm vào một từ để mở thẻ học.'),
          const SizedBox(height: AppSpace.s16),
          if (!_lease.isCurrent)
            const LearningStatePanel(kind: LearningStateKind.unauthorized)
          else if (_loading)
            const LearningStatePanel(kind: LearningStateKind.loading)
          else if (_error)
            LearningStatePanel(
                kind: LearningStateKind.error,
                message: 'Chưa xác nhận được nguồn của các từ đã lưu. Yêu thích vẫn được giữ nguyên.',
                onRetry: _load)
          else ...[
            if (unresolved > 0)
              Text(
                  '$unresolved từ đã lưu chưa xác nhận được nguồn hoặc quyền học hiện tại. Mục yêu thích vẫn được giữ lại.'),
            if (unresolved > 0)
              TextButton(
                  onPressed: _saving.isEmpty && !_opening ? _load : null,
                  child: const Text('Tải lại danh sách')),
            if (_opening) const Text('Đang kiểm tra nguồn học…'),
            if (_words.isNotEmpty) ...[
              TextField(
                  decoration: const InputDecoration(
                      labelText: 'Tìm từ đã lưu',
                      prefixIcon: Icon(Icons.search_rounded)),
                  onChanged: (value) => setState(() {
                        _query = value;
                        _limit = 40;
                      })),
              const SizedBox(height: AppSpace.s16),
            ],
            if (words.isEmpty)
              LearningStatePanel(
                  kind: LearningStateKind.empty,
                  title: _query.isEmpty
                      ? unresolved > 0
                          ? 'Chưa xác nhận được từ đã lưu'
                          : 'Chưa có từ yêu thích để hiển thị'
                      : 'Không tìm thấy từ',
                  message: _query.isEmpty
                      ? unresolved > 0
                          ? 'Tải lại để kiểm tra nguồn học hiện tại.'
                          : 'Chạm biểu tượng trái tim trong thư viện từ vựng để lưu từ.'
                      : 'Thử từ khóa khác.'),
            if (words.isEmpty && _query.isEmpty && _lease.isCurrent)
              OutlinedButton(
                  onPressed: () => context.go('/learning/vocabulary'),
                  child: const Text('Mở thư viện từ vựng')),
            for (final match in words.take(_limit))
              Card(
                  child: ListTile(
                      title: Text(match.word.title),
                      subtitle: Text(match.word.displayMeaning),
                      trailing: IconButton(
                          tooltip: 'Bỏ yêu thích ${match.word.title}',
                          onPressed: _saving.contains(match.word.id) || _opening
                              ? null
                              : () => _remove(match.word),
                          icon: Icon(Icons.favorite_rounded,
                              color: AppColors.of(context).primary)),
                      onTap: _opening || _saving.contains(match.word.id)
                          ? null
                          : () => _open(match))),
            if (words.length > _limit)
              OutlinedButton(
                  onPressed: () => setState(() => _limit += 40),
                  child: const Text('Xem thêm từ')),
          ],
        ]);
  }
}
