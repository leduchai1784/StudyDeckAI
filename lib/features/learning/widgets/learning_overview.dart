import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../pilot/pilot_view.dart';
import '../../../shared/widgets/learning_ui.dart';

typedef _LearningEntry = ({
  String title,
  String detail,
  String route,
  LearningArea area,
  IconData icon,
  String keywords
});

/// A UI directory of existing modules, not a new content/search engine.
class LearningOverview extends StatefulWidget {
  const LearningOverview({super.key, this.offlinePreview = false});
  final bool offlinePreview;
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
      title: 'Từ vựng',
      detail: 'Flashcards',
      route: '/flashcards',
      area: LearningArea.vocabulary,
      icon: Icons.style_outlined,
      keywords: 'vocabulary vocab srs tu vung'
    ),
    (
      title: 'Ngữ pháp',
      detail: 'Lý thuyết & bài tập',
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
      detail: 'Luyện nghe',
      route: '/listening',
      area: LearningArea.listening,
      icon: Icons.headphones_outlined,
      keywords: 'nghe'
    ),
    (
      title: 'Reading',
      detail: 'Đọc hiểu',
      route: '/reading',
      area: LearningArea.reading,
      icon: Icons.chrome_reader_mode_outlined,
      keywords: 'doc'
    ),
    (
      title: 'Writing',
      detail: 'Luyện viết',
      route: '/writing',
      area: LearningArea.writing,
      icon: Icons.edit_note_outlined,
      keywords: 'viet'
    ),
    (
      title: 'Speaking',
      detail: 'Luyện nói',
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

  static const pathways = [
    (
      title: 'IELTS',
      detail: 'Luyện thi IELTS',
      route: '/learning?tab=ielts',
      area: LearningArea.ai,
      icon: Icons.school_outlined,
      keywords: 'ielts lộ trình lo trinh'
    ),
    (
      title: 'CEFR',
      detail: 'Trình độ A1 – C2',
      route: '/learning?tab=cefr',
      area: LearningArea.vocabulary,
      icon: Icons.school_outlined,
      keywords: 'cefr a1 a2 b1 b2 c1 c2 lộ trình lo trinh'
    ),
  ];

  List<_LearningEntry> _filtered(Iterable<_LearningEntry> entries) => entries
      .where((item) => '${item.title} ${item.detail} ${item.keywords}'
          .toLowerCase()
          .contains(_query))
      .toList();

  @override
  Widget build(BuildContext context) {
    if (pilotEnabled && widget.offlinePreview) {
      return const LearningPage(title: 'Học tập', children: [PilotEntry()]);
    }
    final paths = _filtered(pathways);
    final foundations = _filtered(
        modules.where((m) => {'/flashcards', '/grammar'}.contains(m.route)));
    final skills = _filtered(modules.where((m) =>
        {'/listening', '/reading', '/writing', '/speaking'}.contains(m.route)));
    final tools = _filtered(modules
        .where((m) => {'/dictation', '/personal-decks'}.contains(m.route)));
    final empty =
        paths.isEmpty && foundations.isEmpty && skills.isEmpty && tools.isEmpty;
    return LearningPage(title: 'Học tập', showAppBar: false, children: [
      Semantics(
        header: true,
        child:
            Text('Học tập', style: Theme.of(context).textTheme.headlineMedium),
      ),
      const SizedBox(height: AppSpace.s4),
      if (pilotEnabled) const PilotEntry(),
      const Text('Khám phá học liệu theo mục tiêu của bạn.'),
      const SizedBox(height: AppSpace.s12),
      TextField(
          controller: _search,
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
          decoration: InputDecoration(
              hintText: 'Tìm kiếm học liệu',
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
                      }))),
      if (empty) ...[
        const SizedBox(height: AppSpace.s20),
        LearningStatePanel(
            kind: LearningStateKind.empty,
            title: 'Không tìm thấy kỹ năng phù hợp',
            message: 'Thử tên kỹ năng hoặc xóa tìm kiếm.',
            onRetry: () {
              _search.clear();
              setState(() => _query = '');
            }),
      ],
      if (paths.isNotEmpty) ...[
        _heading('Lộ trình học'),
        LearningGrid(
            compact: true,
            children: [for (final item in paths) _tile(item, pathway: true)]),
      ],
      if (foundations.isNotEmpty) ...[
        _heading('Kiến thức nền tảng'),
        LearningGrid(compact: true, children: [
          for (final item in foundations) _tile(item, stacked: true)
        ]),
      ],
      if (skills.isNotEmpty) ...[
        _heading('Luyện 4 kỹ năng'),
        LearningGrid(
            compact: true, children: [for (final item in skills) _tile(item)]),
      ],
      if (tools.isNotEmpty) ...[
        _heading('Công cụ học tập'),
        for (var index = 0; index < tools.length; index++) ...[
          if (index > 0) const SizedBox(height: AppSpace.s8),
          _tile(tools[index], tool: true),
        ],
      ],
      if (_query.isEmpty) ...[
        _heading('Bài luyện & đề thi'),
        Text('Có trong Reading và Listening.',
            style: Theme.of(context).textTheme.bodyMedium),
      ],
    ]);
  }

  Widget _heading(String title) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.s20, bottom: AppSpace.s8),
        child: Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
      );

  Widget _tile(_LearningEntry item,
      {bool pathway = false, bool stacked = false, bool tool = false}) {
    final type = Theme.of(context).textTheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
      side: pathway
          ? BorderSide.none
          : const BorderSide(color: AppTheme.brandBorder),
    );
    final icon = Container(
      width: AppDimensions.iconContainerSmall,
      height: AppDimensions.iconContainerSmall,
      decoration: BoxDecoration(
          color: item.area.background,
          borderRadius: BorderRadius.circular(AppRadius.small)),
      child: Icon(item.icon,
          size: AppDimensions.iconSmall, color: item.area.foreground),
    );
    final label = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.title, style: type.titleSmall),
          if (!tool) ...[
            const SizedBox(height: AppSpace.s4),
            Text(item.detail, style: type.bodySmall),
          ],
        ]);
    return Semantics(
        button: true,
        child: Material(
          color: pathway ? item.area.background : AppTheme.surface,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (pathway) {
                context.go(item.route);
              } else {
                context.push(item.route);
              }
            },
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(minHeight: AppDimensions.touchTarget),
              child: Padding(
                padding: EdgeInsets.all(tool ? AppSpace.s8 : AppSpace.s12),
                child: pathway
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Row(children: [
                              Expanded(
                                  child: Text(item.title,
                                      style: type.titleLarge!.copyWith(
                                          color: item.area.foreground))),
                              Icon(Icons.chevron_right_rounded,
                                  size: AppDimensions.iconSmall,
                                  color: item.area.foreground),
                            ]),
                            const SizedBox(height: AppSpace.s4),
                            Text(item.detail,
                                style: type.bodySmall!
                                    .copyWith(color: item.area.foreground)),
                          ])
                    : stacked
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                icon,
                                const SizedBox(height: AppSpace.s8),
                                label,
                              ])
                        : Row(children: [
                            icon,
                            const SizedBox(width: AppSpace.s8),
                            Expanded(child: label),
                            if (tool)
                              const Icon(Icons.chevron_right_rounded,
                                  size: AppDimensions.iconSmall,
                                  color: AppTheme.onSurfaceVariant),
                          ]),
              ),
            ),
          ),
        ));
  }
}
