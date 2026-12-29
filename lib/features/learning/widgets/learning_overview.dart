import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../../../shared/widgets/learning_ui.dart';

import 'learning_module_icons.dart';

typedef _LearningEntry = ({
  String title,
  String detail,
  String route,
  LearningArea area,
  IconData icon,
  String keywords,
});

/// A UI directory of existing modules, not a new content/search engine.
class LearningOverview extends StatefulWidget {
  const LearningOverview({super.key});
  @override
  State<LearningOverview> createState() => _LearningOverviewState();
}

class _LearningOverviewState extends State<LearningOverview> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  GoRouter? _searchRouter;
  String? _searchSource;
  String _query = '';
  bool _openingEntry = false;
  bool _searchSuspended = false;
  @override
  void dispose() {
    _searchRouter?.routerDelegate.removeListener(_restoreSearchFocus);
    _searchFocus.dispose();
    _search.dispose();
    super.dispose();
  }

  static const modules = [
    (
      title: 'Từ vựng',
      detail: 'Theo trình độ CEFR',
      route: '/learning/vocabulary',
      area: LearningArea.vocabulary,
      icon: cefrVocabularyIcon,
      keywords: 'vocabulary vocab srs tu vung cefr a1 a2 b1 b2 c1 c2',
    ),
    (
      title: 'Ngữ pháp',
      detail: 'Lý thuyết & bài tập',
      route: '/learning/grammar',
      area: LearningArea.grammar,
      icon: Icons.menu_book_outlined,
      keywords: 'grammar ngu phap',
    ),
    (
      title: 'Chép chính tả',
      detail: 'Nghe và chép chính tả',
      route: '/dictation',
      area: LearningArea.listening,
      icon: Icons.keyboard_outlined,
      keywords: 'dictation nghe chep chinh ta',
    ),
    (
      title: 'Phân biệt âm IPA',
      detail: 'Luyện nghe các cặp âm',
      route: '/listening/ipa',
      area: LearningArea.speaking,
      icon: Icons.record_voice_over_outlined,
      keywords: 'pronunciation ipa phat am phan biet am minimal pairs',
    ),
    (
      title: 'Listening',
      detail: 'Luyện nghe',
      route: '/listening',
      area: LearningArea.listening,
      icon: Icons.headphones_outlined,
      keywords: 'nghe',
    ),
    (
      title: 'Reading',
      detail: 'Đọc hiểu',
      route: '/reading',
      area: LearningArea.reading,
      icon: Icons.chrome_reader_mode_outlined,
      keywords: 'doc',
    ),
    (
      title: 'Writing',
      detail: 'Luyện viết',
      route: '/writing',
      area: LearningArea.writing,
      icon: Icons.edit_note_outlined,
      keywords: 'viet',
    ),
    (
      title: 'Speaking',
      detail: 'Luyện nói',
      route: '/speaking',
      area: LearningArea.speaking,
      icon: Icons.mic_none_outlined,
      keywords: 'noi',
    ),
    (
      title: 'Bộ thẻ cá nhân',
      detail: 'Flashcards bạn tạo trên thiết bị',
      route: '/personal-decks',
      area: LearningArea.vocabulary,
      icon: Icons.bookmarks_outlined,
      keywords: 'flashcards flashcard saved bookmark luu yeu thich the ca nhan',
    ),
  ];

  static const pathways = [
    (
      title: 'IELTS',
      detail: 'Từ vựng theo chủ đề',
      route: '/learning/ielts',
      area: LearningArea.ai,
      icon: Icons.school_outlined,
      keywords: 'ielts lộ trình lo trinh',
    ),
  ];

  static String _normalize(String value) {
    const accents =
        'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
    const plain =
        'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
    var result = value.toLowerCase().trim();
    for (var index = 0; index < accents.length; index++) {
      result = result.replaceAll(accents[index], plain[index]);
    }
    return result;
  }

  List<_LearningEntry> _filtered(Iterable<_LearningEntry> entries) => entries
      .where(
        (item) => _normalize('${item.title} ${item.detail} ${item.keywords}')
            .contains(_normalize(_query)),
      )
      .toList();

  @override
  Widget build(BuildContext context) {
    final paths = _filtered(pathways);
    final foundations = _filtered(
      modules.where(
        (m) => {'/learning/vocabulary', '/learning/grammar'}.contains(m.route),
      ),
    );
    final skills = _filtered(
      modules.where(
        (m) => {
          '/listening',
          '/reading',
          '/writing',
          '/speaking',
        }.contains(m.route),
      ),
    );
    final tools = _filtered(
      modules.where(
        (m) => {
          '/dictation',
          '/listening/ipa',
          '/personal-decks',
        }.contains(m.route),
      ),
    );
    final empty =
        paths.isEmpty && foundations.isEmpty && skills.isEmpty && tools.isEmpty;
    return LearningPage(
      title: 'Học tập',
      showAppBar: false,
      children: [
        const LearningPageHeader(title: 'Học tập'),
        const SizedBox(height: AppSpace.s16),
        TextField(
          controller: _search,
          focusNode: _searchFocus,
          canRequestFocus: !_searchSuspended,
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
          decoration: InputDecoration(
            labelText: 'Tìm kỹ năng, công cụ',
            hintText: 'Ví dụ: Reading, Ngữ pháp…',
            contentPadding: const EdgeInsets.all(AppSpace.s12),
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xóa tìm kiếm',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                  ),
          ),
        ),
        if (empty) ...[
          const SizedBox(height: AppSpace.s20),
          LearningStatePanel(
            kind: LearningStateKind.empty,
            title: 'Không tìm thấy kỹ năng phù hợp',
            message: 'Thử tên kỹ năng hoặc công cụ.',
            onRetry: () {
              _search.clear();
              setState(() => _query = '');
            },
          ),
        ],
        if (foundations.isNotEmpty || paths.isNotEmpty) ...[
          _heading('Kiến thức nền tảng'),
          ..._tiles([...paths, ...foundations]),
        ],
        if (skills.isNotEmpty) ...[
          _heading('Luyện 4 kỹ năng'),
          ..._skillRows(skills),
        ],
        if (tools.isNotEmpty) ...[
          _heading('Công cụ học tập'),
          ..._tiles(tools),
        ],
      ],
    );
  }

  Widget _heading(String title) => LearningSection(title);

  List<Widget> _tiles(List<_LearningEntry> items) => [
        for (final item in items) ...[
          if (item != items.first) const SizedBox(height: 12),
          _tile(item),
        ],
      ];

  List<Widget> _skillRows(List<_LearningEntry> items) => [
        for (var i = 0; i < items.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          // Full skill grid remains two columns. A filtered final skill has
          // no sibling, so use the whole row rather than an empty half card.
          if (i + 1 == items.length)
            _tile(items[i])
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _tile(items[i], stacked: true)),
                  const SizedBox(width: 12),
                  Expanded(child: _tile(items[i + 1], stacked: true)),
                ],
              ),
            ),
        ],
      ];

  void _restoreSearchFocus() {
    final router = _searchRouter;
    if (!mounted || !_searchSuspended || router == null ||
        router.routerDelegate.currentConfiguration.last.matchedLocation !=
            _searchSource) {
      return;
    }
    // A router go() can replace a pushed child without completing its
    // Future. Restore the ability to focus only when the directory returns,
    // not the keyboard itself, and preserve the existing text filter.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_searchSuspended || _searchRouter != router ||
          router.routerDelegate.currentConfiguration.last.matchedLocation !=
              _searchSource) {
        return;
      }
      _searchFocus.unfocus(disposition: UnfocusDisposition.scope);
      setState(() => _searchSuspended = false);
      _searchFocus.canRequestFocus = true;
    });
  }

  void _openEntry(_LearningEntry item) {
    if (_openingEntry || !mounted) return;
    final router = GoRouter.of(context);
    final source = GoRouterState.of(context).matchedLocation;
    // The Learning tab is retained underneath its child routes. A tap from
    // that old frame must not open a second route (even a different tile).
    if (router.routerDelegate.currentConfiguration.last.matchedLocation !=
        source) {
      return;
    }
    _openingEntry = true;
    if (_searchRouter != router) {
      _searchRouter?.routerDelegate.removeListener(_restoreSearchFocus);
      _searchRouter = router;
      router.routerDelegate.addListener(_restoreSearchFocus);
    }
    _searchSource = source;
    setState(() => _searchSuspended = true);
    _searchFocus.unfocus(disposition: UnfocusDisposition.scope);
    _searchFocus.canRequestFocus = false;
    FocusScope.of(context).unfocus();
    try {
      if (pathways.contains(item)) {
        router.go(item.route);
      } else {
        router.push<void>(item.route);
      }
    } finally {
      // Cover the frame before the router publishes its destination. Do not
      // retain a pending push Future as a lock: a tab reset or browser go()
      // can replace the stack without popping that Future.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openingEntry = false;
      });
    }
  }

  Widget _tile(_LearningEntry item, {bool stacked = false}) => HubTile(
        stacked: stacked,
        title: item.title,
        description: item.detail,
        icon: item.icon,
        tint: switch (item.area) {
          LearningArea.ai || LearningArea.speaking => LearnHub.peach,
          LearningArea.grammar || LearningArea.writing => LearnHub.gold,
          LearningArea.vocabulary || LearningArea.reading => LearnHub.mint,
          LearningArea.listening => LearnHub.sky,
        },
        onTap: () => _openEntry(item),
      );
}
