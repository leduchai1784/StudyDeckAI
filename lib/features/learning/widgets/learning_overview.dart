import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/stitch_bento_card.dart';

/// A UI directory of existing modules, not a new content/search engine.
class LearningOverview extends StatefulWidget {
  const LearningOverview({super.key});
  @override
  State<LearningOverview> createState() => _LearningOverviewState();
}

class _LearningOverviewState extends State<LearningOverview> {
  final _search = TextEditingController();
  String _query = '';
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static const modules = [
    (
      title: 'Từ vựng & Flashcards',
      detail: 'Bộ thẻ, từ yêu thích và lịch ôn',
      route: '/flashcards',
      area: LearningArea.vocabulary,
      icon: Icons.style_outlined,
      keywords: 'vocabulary vocab srs tu vung'
    ),
    (
      title: 'Ngữ pháp',
      detail: 'Lý thuyết và bài tập theo chủ điểm',
      route: '/grammar',
      area: LearningArea.grammar,
      icon: Icons.menu_book_outlined,
      keywords: 'grammar ngu phap'
    ),
    (
      title: 'Phát âm',
      detail: 'Luyện âm và nghe chép chính tả',
      route: '/dictation',
      area: LearningArea.speaking,
      icon: Icons.record_voice_over_outlined,
      keywords: 'pronunciation ipa phat am'
    ),
    (
      title: 'Listening',
      detail: 'Bài nghe và bài luyện tập hiện có',
      route: '/listening',
      area: LearningArea.listening,
      icon: Icons.headphones_outlined,
      keywords: 'nghe'
    ),
    (
      title: 'Reading',
      detail: 'Đọc hiểu và luyện đề theo bộ',
      route: '/reading',
      area: LearningArea.reading,
      icon: Icons.chrome_reader_mode_outlined,
      keywords: 'doc'
    ),
    (
      title: 'Writing',
      detail: 'Luyện dịch câu và viết bài',
      route: '/writing',
      area: LearningArea.writing,
      icon: Icons.edit_note_outlined,
      keywords: 'viet'
    ),
    (
      title: 'Speaking',
      detail: 'Chủ đề nói và luyện ghi âm',
      route: '/speaking',
      area: LearningArea.speaking,
      icon: Icons.mic_none_outlined,
      keywords: 'noi'
    ),
    (
      title: 'Bộ thẻ cá nhân',
      detail: 'Các bộ thẻ bạn tạo trên thiết bị',
      route: '/personal-decks',
      area: LearningArea.vocabulary,
      icon: Icons.bookmarks_outlined,
      keywords: 'saved bookmark luu yeu thich'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final items = modules.where((m) =>
        '${m.title} ${m.detail} ${m.keywords}'.toLowerCase().contains(_query));
    return LearningPage(title: 'Học tập', children: [
      Text('Bạn muốn học gì hôm nay?',
          style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: AppSpace.s8),
      const Text(
          'Chọn kỹ năng hoặc tiếp tục với các bộ thẻ và bài tập hiện có.'),
      const SizedBox(height: AppSpace.s24),
      TextField(
          controller: _search,
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
          decoration: InputDecoration(
              labelText: 'Tìm kỹ năng, công cụ',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Xóa tìm kiếm',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      }))),
      const LearningSection('Khám phá theo mục tiêu'),
      Wrap(spacing: AppSpace.s12, runSpacing: AppSpace.s8, children: [
        ActionChip(
            label: const Text('IELTS'),
            onPressed: () => context.go('/learning?tab=ielts')),
        ActionChip(
            label: const Text('CEFR'),
            onPressed: () => context.go('/learning?tab=cefr')),
        ActionChip(
            label: const Text('Ngữ pháp'),
            onPressed: () => context.go('/learning?tab=grammar')),
      ]),
      const LearningSection('Kỹ năng & công cụ'),
      if (items.isEmpty)
        LearningStatePanel(
            kind: LearningStateKind.empty,
            title: 'Không tìm thấy kỹ năng phù hợp',
            message: 'Thử tên kỹ năng hoặc xóa tìm kiếm.',
            onRetry: () {
              _search.clear();
              setState(() => _query = '');
            })
      else
        LearningGrid(children: [
          for (final item in items)
            StitchBentoCard(
                icon: item.icon,
                title: item.title,
                description: item.detail,
                iconBackgroundColor: item.area.background,
                iconColor: item.area.foreground,
                showArrow: true,
                onTap: () => context.push(item.route))
        ]),
      const LearningSection('Bài luyện & đề thi'),
      const Text(
          'Các bộ đề Reading và Listening nằm trong từng kỹ năng. Chưa có bài thi thử tổng hợp hoặc kế hoạch học hằng ngày tự động.'),
    ]);
  }
}
