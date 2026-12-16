import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/user_deck_progress.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/learning_ui.dart';

/// A guide to existing materials; stages never imply assessed proficiency.
class MaterialRoadmapScreen extends StatefulWidget {
  const MaterialRoadmapScreen({super.key});

  @override
  State<MaterialRoadmapScreen> createState() => _MaterialRoadmapScreenState();
}

class _MaterialRoadmapScreenState extends State<MaterialRoadmapScreen> {
  final _lease = UserScope.instance.capture();
  final _progress = FlashcardProgressService();
  bool _loading = true, _error = false;
  int _favorites = 0, _personalDecks = 0, _completed = 0;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _load();
  }

  void _scopeChanged() {
    if (mounted && !_lease.isCurrent) {
      setState(() {
        ++_request;
        _favorites = _personalDecks = _completed = 0;
      });
    }
  }

  @override
  void dispose() {
    ++_request;
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  Future<void> _load() async {
    if (!_lease.isCurrent) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final favorites = await _progress.getFavoriteWordIds();
      final personal = await _progress.getCustomDecks();
      final decks = await _progress.getAllDeckProgress();
      if (!mounted || !_lease.isCurrent || request != _request) return;
      setState(() {
        _favorites = favorites.length;
        _personalDecks = personal.length;
        _completed = decks.values
            .where((deck) => deck.status == DeckStatus.completed)
            .length;
      });
    } catch (_) {
      if (mounted && _lease.isCurrent && request == _request) {
        setState(() => _error = true);
      }
    } finally {
      if (mounted && _lease.isCurrent && request == _request) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _open(String route) async {
    await context.push(route);
    if (mounted && _lease.isCurrent) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    return LearningPage(
      title: 'Lộ trình & học liệu',
      showBackButton: true,
      onRefresh: _load,
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.route_rounded, size: 36, color: colors.primary),
            const SizedBox(height: 20),
            Text('Học có hướng,\ntiến từng bước.',
                style: type.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800, color: colors.onSurface)),
            const SizedBox(height: 12),
            Text('Nắm nền tảng, đưa vào thực hành và quay lại ôn điều đã học.',
                style: type.bodyMedium?.copyWith(color: colors.onSurface)),
            const SizedBox(height: 20),
            FilledButton(
                onPressed: () => _open('/learning/vocabulary'),
                child: const Text('Khám phá từ vựng CEFR')),
          ]),
        ),
        const SizedBox(height: 28),
        const LearningSection('Chọn chặng học của bạn',
            description:
                'Bắt đầu ở nơi bạn cần. Bạn có thể học song song các chặng.'),
        const SizedBox(height: 20),
        _stage(
          number: '01',
          title: 'Xây nền tảng',
          description: 'Tích lũy từ vựng và hiểu cách dùng câu.',
          area: LearningArea.vocabulary,
          children: [
            _entry('Từ vựng CEFR', 'Chọn trình độ A1–C2', Icons.style_outlined,
                '/learning/vocabulary'),
            _entry('Ngữ pháp', 'Lý thuyết và bài tập', Icons.menu_book_outlined,
                '/learning/grammar'),
          ],
        ),
        _stage(
          number: '02',
          title: 'Đưa vào thực hành',
          description: 'Khám phá IELTS và luyện từng kỹ năng.',
          area: LearningArea.reading,
          children: [
            _entry('Từ vựng IELTS', 'Học theo chủ đề', Icons.school_outlined,
                '/learning/ielts'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final skill in const [
                ('Listening', '/listening', Icons.headphones_outlined),
                ('Reading', '/reading', Icons.chrome_reader_mode_outlined),
                ('Writing', '/writing', Icons.edit_note_outlined),
                ('Speaking', '/speaking', Icons.mic_none_outlined),
              ])
                ActionChip(
                  avatar: Icon(skill.$3, size: 18),
                  label: Text(skill.$1),
                  onPressed: () => _open(skill.$2),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
            ]),
          ],
        ),
        _stage(
          number: '03',
          title: 'Ôn và ghi nhớ',
          description: 'Gom từ cần nhớ, ôn bộ thẻ và xem lại kết quả.',
          area: LearningArea.grammar,
          last: true,
          children: [
            _entry('Bộ thẻ cá nhân', 'Ôn những từ bạn tự chọn',
                Icons.bookmarks_outlined, '/personal-decks'),
            _entry('Lịch sử Quiz', 'Xem kết quả đã lưu', Icons.history_rounded,
                '/profile/history'),
          ],
        ),
        const SizedBox(height: 28),
        const LearningSection('Học liệu của bạn',
            description: 'Dữ liệu của tài khoản này trên thiết bị.'),
        const SizedBox(height: 16),
        if (!_lease.isCurrent)
          const LearningStatePanel(kind: LearningStateKind.unauthorized)
        else if (_loading)
          const LearningStatePanel(kind: LearningStateKind.loading)
        else if (_error)
          LearningStatePanel(
              kind: LearningStateKind.error,
              message: 'Chưa đọc được học liệu đã lưu. Kéo xuống để thử lại.',
              onRetry: _load)
        else ...[
          _savedTile('Từ vựng yêu thích', '$_favorites từ đã lưu',
              Icons.favorite_border_rounded, '/profile/favorites'),
          const SizedBox(height: 10),
          _savedTile('Bộ thẻ cá nhân', '$_personalDecks bộ thẻ',
              Icons.layers_outlined, '/personal-decks'),
          const SizedBox(height: 14),
          Text(
              _completed == 0
                  ? 'Chưa có bộ thẻ hoàn tất. Chọn học liệu ở trên để bắt đầu.'
                  : '$_completed bộ thẻ đã hoàn tất trên thiết bị này.',
              style: type.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _stage({
    required String number,
    required String title,
    required String description,
    required LearningArea area,
    required List<Widget> children,
    bool last = false,
  }) {
    final type = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return Stack(children: [
      if (!last)
        Positioned(
            left: 17,
            top: 36,
            bottom: 0,
            child: Container(width: 2, color: colors.outlineVariant)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          height: 36,
          width: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: area.backgroundFor(context), shape: BoxShape.circle),
          child: FittedBox(
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Text(number,
                  style: type.labelLarge?.copyWith(
                      color: area.foregroundFor(context),
                      fontWeight: FontWeight.w800)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 24),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: type.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(description,
                        style: type.bodySmall
                            ?.copyWith(color: colors.onSurfaceVariant)),
                    const SizedBox(height: 12),
                    ...children,
                  ]),
            ),
          ),
        ),
      ]),
    ]);
  }

  Widget _entry(String title, String detail, IconData icon, String route) =>
      Material(
        color: Colors.transparent,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          minLeadingWidth: 24,
          leading: Icon(icon, color: AppColors.of(context).primary),
          title: Text(title),
          subtitle: Text(detail),
          trailing: const Icon(Icons.chevron_right_rounded, size: 20),
          onTap: () => _open(route),
        ),
      );

  Widget _savedTile(String title, String detail, IconData icon, String route) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: _entry(title, detail, icon, route)),
      );
}
