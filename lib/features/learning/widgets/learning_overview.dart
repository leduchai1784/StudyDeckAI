import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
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
      title: 'Từ vựng',
      detail: 'Theo trình độ CEFR',
      route: '/learning/vocabulary',
      area: LearningArea.vocabulary,
      icon: Icons.style_outlined,
      keywords: 'vocabulary vocab srs tu vung cefr a1 a2 b1 b2 c1 c2'
    ),
    (
      title: 'Ngữ pháp',
      detail: 'Lý thuyết & bài tập',
      route: '/learning/grammar',
      area: LearningArea.grammar,
      icon: Icons.menu_book_outlined,
      keywords: 'grammar ngu phap'
    ),
    (
      title: 'Chép chính tả',
      detail: 'Nghe và chép chính tả',
      route: '/dictation',
      area: LearningArea.listening,
      icon: Icons.keyboard_outlined,
      keywords: 'dictation nghe chep chinh ta'
    ),
    (
      title: 'Phân biệt âm IPA',
      detail: 'Luyện nghe các cặp âm',
      route: '/listening/ipa',
      area: LearningArea.speaking,
      icon: Icons.record_voice_over_outlined,
      keywords: 'pronunciation ipa phat am phan biet am minimal pairs'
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
      detail: 'Flashcards bạn tạo trên thiết bị',
      route: '/personal-decks',
      area: LearningArea.vocabulary,
      icon: Icons.bookmarks_outlined,
      keywords: 'flashcards flashcard saved bookmark luu yeu thich the ca nhan'
    ),
  ];

  static const pathways = [
    (
      title: 'IELTS',
      detail: 'Từ vựng theo chủ đề',
      route: '/learning/ielts',
      area: LearningArea.ai,
      icon: Icons.school_outlined,
      keywords: 'ielts lộ trình lo trinh'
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
      .where((item) =>
          _normalize('${item.title} ${item.detail} ${item.keywords}')
              .contains(_normalize(_query)))
      .toList();

  @override
  Widget build(BuildContext context) {
    final paths = _filtered(pathways);
    final foundations = _filtered(modules.where((m) =>
        {'/learning/vocabulary', '/learning/grammar'}.contains(m.route)));
    final skills = _filtered(modules.where((m) =>
        {'/listening', '/reading', '/writing', '/speaking'}.contains(m.route)));
    final tools = _filtered(modules.where((m) =>
        {'/dictation', '/listening/ipa', '/personal-decks'}.contains(m.route)));
    final empty =
        paths.isEmpty && foundations.isEmpty && skills.isEmpty && tools.isEmpty;
    return LearningPage(title: 'Học tập', showAppBar: false, children: [
      const LearningPageHeader(
        title: 'Học tập',
        description: 'Xây nền tảng, luyện từng kỹ năng.',
      ),
      const SizedBox(height: AppSpace.s16),
      TextField(
          controller: _search,
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
          decoration: InputDecoration(
              hintText: 'Tìm từ vựng, kỹ năng, công cụ…',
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
      if (foundations.isNotEmpty || paths.isNotEmpty) ...[
        _heading('Kiến thức nền tảng'),
        for (final item in paths) _tile(item, pathway: true),
        if (foundations.isNotEmpty && paths.isNotEmpty)
          const SizedBox(height: AppSpace.s12),
        if (foundations.isNotEmpty)
          LearningGrid(compact: true, children: [
            for (final item in foundations) _tile(item, stacked: true)
          ]),
      ],
      if (skills.isNotEmpty) ...[
        _heading('Luyện 4 kỹ năng'),
        LearningGrid(
            compact: true,
            children: [for (final item in skills) _tile(item, stacked: true)]),
      ],
      if (tools.isNotEmpty) ...[
        _heading('Công cụ học tập'),
        for (var index = 0; index < tools.length; index++) ...[
          if (index > 0) const SizedBox(height: AppSpace.s8),
          _tile(tools[index], tool: true),
        ],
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
          : BorderSide(color: AppColors.of(context).outlineVariant),
    );
    final icon = Container(
      width: AppDimensions.iconContainerMedium,
      height: AppDimensions.iconContainerMedium,
      decoration: BoxDecoration(
          color: item.area.backgroundFor(context),
          borderRadius: BorderRadius.circular(AppRadius.small)),
      child: Icon(item.icon,
          size: AppDimensions.iconMedium,
          color: item.area.foregroundFor(context)),
    );
    final label = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.title, style: type.titleSmall),
          ...[
            const SizedBox(height: AppSpace.s4),
            Text(item.detail,
                style: type.bodySmall
                    ?.copyWith(color: AppColors.of(context).onSurfaceVariant)),
          ],
        ]);
    return Semantics(
        button: true,
        child: Material(
          color: pathway
              ? item.area.backgroundFor(context)
              : AppColors.of(context).surface,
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
                padding: const EdgeInsets.all(AppSpace.s16),
                child: pathway
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Row(children: [
                              icon,
                              const SizedBox(width: AppSpace.s12),
                              Expanded(
                                  child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.title,
                                      style: type.titleLarge!.copyWith(
                                          color: item.area
                                              .foregroundFor(context))),
                                  const SizedBox(height: AppSpace.s4),
                                  Text(item.detail,
                                      style: type.bodyMedium!.copyWith(
                                          color: item.area
                                              .foregroundFor(context))),
                                ],
                              )),
                              Icon(Icons.chevron_right_rounded,
                                  size: AppDimensions.iconSmall,
                                  color: item.area.foregroundFor(context)),
                            ]),
                          ])
                    : stacked
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                Row(children: [
                                  icon,
                                  const Spacer(),
                                  Icon(Icons.arrow_outward_rounded,
                                      size: AppDimensions.iconSmall,
                                      color: AppColors.of(context)
                                          .onSurfaceVariant),
                                ]),
                                const SizedBox(height: AppSpace.s8),
                                label,
                              ])
                        : Row(children: [
                            icon,
                            const SizedBox(width: AppSpace.s12),
                            Expanded(child: label),
                            if (tool)
                              Icon(Icons.chevron_right_rounded,
                                  size: AppDimensions.iconSmall,
                                  color:
                                      AppColors.of(context).onSurfaceVariant),
                          ]),
              ),
            ),
          ),
        ));
  }
}
