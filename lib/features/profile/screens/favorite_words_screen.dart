import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/edu_word.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/learning_ui.dart';

class FavoriteWordsScreen extends StatefulWidget {
  const FavoriteWordsScreen({super.key, this.loadCatalog});
  final Future<List<Map<String, dynamic>>> Function()? loadCatalog;
  @override
  State<FavoriteWordsScreen> createState() => _FavoriteWordsScreenState();
}

class _FavoriteWordsScreenState extends State<FavoriteWordsScreen> {
  final _lease = UserScope.instance.capture();
  final _progress = FlashcardProgressService();
  final _saving = <int>{};
  List<EduWord> _words = const [];
  Set<int> _ids = {};
  bool _loading = true, _error = false;
  bool _fetching = false;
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
        _words = const [];
        _ids = {};
      });
    }
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  Future<void> _load() async {
    if (!_lease.isCurrent || _fetching) return;
    _fetching = true;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final ids = await _progress.getFavoriteWordIds();
      final words = ids.isEmpty ? <EduWord>[] : await _catalogWords();
      final matched = <int, EduWord>{
        for (final word in words)
          if (ids.contains(word.id)) word.id: word
      };
      if (mounted && _lease.isCurrent) {
        setState(() {
          _ids = ids;
          _words = matched.values.toList();
        });
      }
    } catch (_) {
      if (mounted && _lease.isCurrent) setState(() => _error = true);
    } finally {
      _fetching = false;
      if (mounted && _lease.isCurrent) setState(() => _loading = false);
    }
  }

  Future<List<EduWord>> _catalogWords() async {
    final topics = await (widget.loadCatalog?.call() ?? _rawCatalog());
    // Filter BEFORE EduWord conversion discards review metadata. IELTS Open,
    // expanded previews and sample libraries are not queried by this resolver.
    return [
      ...await _progress.getCustomWords(),
      for (final topic in topics)
        for (final raw in topic['words'] as List<dynamic>)
          if (raw is Map<String, dynamic> &&
              (raw['review_status'] == null ||
                  const {'approved', 'ready'}.contains(raw['review_status'])))
            EduWord.fromJson(raw),
    ];
  }

  Future<List<Map<String, dynamic>>> _rawCatalog() async {
    if (CloudLearningCatalog.enabled) {
      return [
        ...await CloudLearningCatalog.instance.load('cefr'),
        ...await CloudLearningCatalog.instance.load('ielts_legacy'),
      ];
    }
    final base =
        jsonDecode(await rootBundle.loadString('assets/data/eduwords.json'));
    final topics =
        jsonDecode(await rootBundle.loadString('assets/data/ielts_topics.json'))
            as List;
    return [
      {'words': base is Map ? base['data'] : base},
      ...topics.cast<Map<String, dynamic>>(),
    ];
  }

  Future<void> _remove(EduWord word) async {
    if (!_lease.isCurrent || !_saving.add(word.id)) return;
    setState(() {});
    try {
      await _progress.removeFavoriteWordId(word.id);
      if (mounted && _lease.isCurrent) {
        setState(() {
          _ids.remove(word.id);
          _words = _words.where((w) => w.id != word.id).toList();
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
            .where((w) => '${w.title} ${w.displayMeaning}'
                .toLowerCase()
                .contains(_query.toLowerCase()))
            .toList()
        : <EduWord>[];
    final unresolved = _ids.length - _words.length;
    return LearningPage(
        title: 'Từ vựng yêu thích',
        showBackButton: true,
        onRefresh: _load,
        children: [
          const LearningPageHeader(
              title: 'Những từ bạn đã lưu',
              description:
                  'Yêu thích của tài khoản này trên thiết bị. Chạm vào một từ để mở thẻ học.'),
          const SizedBox(height: AppSpace.s16),
          if (_lease.isCurrent && _loading)
            const LearningStatePanel(kind: LearningStateKind.loading)
          else if (_lease.isCurrent && _error)
            LearningStatePanel(kind: LearningStateKind.error, onRetry: _load)
          else ...[
            if (unresolved > 0)
              Text(
                  '$unresolved từ đã lưu chưa tìm thấy trong học liệu hiện có. Mục yêu thích vẫn được giữ lại.'),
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
                      ? 'Chưa có từ yêu thích để hiển thị'
                      : 'Không tìm thấy từ',
                  message: _query.isEmpty
                      ? 'Chạm biểu tượng trái tim trong thư viện từ vựng để lưu từ.'
                      : 'Thử từ khóa khác.'),
            if (words.isEmpty && _query.isEmpty && _lease.isCurrent)
              OutlinedButton(
                  onPressed: () => context.go('/learning/vocabulary'),
                  child: const Text('Mở thư viện từ vựng')),
            for (final word in words.take(_limit))
              Card(
                  child: ListTile(
                      title: Text(word.title),
                      subtitle: Text(word.displayMeaning),
                      trailing: IconButton(
                          tooltip: 'Bỏ yêu thích ${word.title}',
                          onPressed: _saving.contains(word.id)
                              ? null
                              : () => _remove(word),
                          icon: Icon(Icons.favorite_rounded,
                              color: AppColors.of(context).primary)),
                      onTap: () async {
                        await context.push('/flashcard-review', extra: {
                          'level': 'FAVORITES',
                          'levelTitle': 'Từ vựng yêu thích',
                          'customWords': <EduWord>[word],
                          'mode': 'study'
                        });
                        if (mounted && _lease.isCurrent) await _load();
                      })),
            if (words.length > _limit)
              OutlinedButton(
                  onPressed: () => setState(() => _limit += 40),
                  child: const Text('Xem thêm từ')),
          ],
        ]);
  }
}
