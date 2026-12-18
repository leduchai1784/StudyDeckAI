import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../app/theme.dart';
import '../models/speaking_model.dart';
import '../data/speaking_forecast_repository.dart';
import 'speaking_practice_screen.dart';
import '../../../../shared/widgets/app_back_button.dart';

class SpeakingPart23Screen extends StatefulWidget {
  const SpeakingPart23Screen({super.key});

  @override
  State<SpeakingPart23Screen> createState() => _SpeakingPart23ScreenState();
}

class _SpeakingPart23ScreenState extends State<SpeakingPart23Screen> {
  final String _selectedQuarter = 'Q3-2026';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  List<SpeakingTopic> _topics = [];
  bool _isLoading = true;
  bool _loadFailed = false;
  final Set<String> _expandedTopicIds = {};

  @override
  void initState() {
    super.initState();
    _loadTopics();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTopics() async {
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });
    try {
      await SpeakingForecastRepository.ensureLoaded();
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadFailed = true;
        });
      }
      return;
    }
    if (mounted) {
      final loaded = SpeakingForecastRepository.getAllTopics()
          .where((t) => t.partNumber == 2)
          .toList();
      setState(() {
        _topics = loaded;
        _isLoading = false;
        // Không tự động mở bất kỳ thẻ nào khi vào màn hình
      });
    }
  }

  void _copyTopicData(SpeakingTopic topic) {
    final cueQ = topic.questions.firstWhere(
      (q) => q.part == SpeakingPart.part2,
      orElse: () => topic.questions.first,
    );
    final p3Questions =
        topic.questions.where((q) => q.part == SpeakingPart.part3).toList();

    final buffer = StringBuffer();
    buffer.writeln('PART 2 CUE CARD & PART 3 DISCUSSION: ${topic.title}');
    buffer.writeln('Dịch nghĩa: ${topic.titleVi}');
    buffer.writeln('---------------------------');
    buffer.writeln('You should say:');
    if (cueQ.cueCardPrompts != null) {
      for (final p in cueQ.cueCardPrompts!) {
        buffer.writeln('  • $p');
      }
    }
    if (p3Questions.isNotEmpty) {
      buffer.writeln('\nPART 3 DISCUSSION QUESTIONS:');
      for (int i = 0; i < p3Questions.length; i++) {
        buffer.writeln('Q${i + 1}. ${p3Questions[i].questionText}');
      }
    }

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content:
            Text('Đã sao chép chủ đề Part 2–3 "${topic.title}" vào bộ nhớ tạm'),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allP23Topics = _topics.isNotEmpty
        ? _topics
        : SpeakingForecastRepository.getAllTopics()
            .where((t) => t.partNumber == 2)
            .toList();

    // 1. Quý
    var displayed =
        allP23Topics.where((t) => t.quarter == _selectedQuarter).toList();

    // 2. Search
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      displayed = displayed.where((t) {
        return t.title.toLowerCase().contains(q) ||
            t.titleVi.toLowerCase().contains(q) ||
            t.questions.any((item) =>
                item.questionText.toLowerCase().contains(q) ||
                (item.cueCardPrompts ?? [])
                    .any((p) => p.toLowerCase().contains(q)));
      }).toList();
    }

    return Scaffold(
      backgroundColor: AppColors.of(context).surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Part 2–3 · Cue Card và thảo luận',
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
            ),
            Text(
              'Cue Card Part 2 và câu hỏi mở rộng Part 3',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .copyWith(color: AppColors.of(context).onSurfaceVariant),
            ),
          ],
        ),
      ),
      body: ResponsiveContent(
          child: _loadFailed
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Không thể tải chủ đề Speaking.'),
                  TextButton(
                      onPressed: _loadTopics, child: const Text('Thử lại')),
                ]))
              : _isLoading && _topics.isEmpty
                  ? const Center(child: CustomLoading())
                  : SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 2. Search Bar
                          TextField(
                            controller: _searchController,
                            onChanged: (val) =>
                                setState(() => _searchQuery = val.trim()),
                            decoration: InputDecoration(
                              hintText:
                                  'Tìm chủ đề Part 2–3 (Describe a person, gift, movie...)...',
                              hintStyle: Theme.of(context)
                                  .textTheme
                                  .bodyMedium!
                                  .copyWith(
                                      color: AppColors.of(context)
                                          .onSurfaceVariant),
                              prefixIcon: Icon(Icons.search_rounded,
                                  color: AppColors.of(context).onSurfaceVariant,
                                  size: AppDimensions.iconSmall),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: Icon(Icons.close_rounded,
                                          size: AppDimensions.iconSmall,
                                          color: AppColors.of(context)
                                              .onSurfaceVariant),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    )
                                  : null,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 11),
                              filled: true,
                              fillColor: AppColors.of(context).surface,
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.input),
                                borderSide: BorderSide(
                                    color:
                                        AppColors.of(context).outlineVariant),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.input),
                                borderSide: BorderSide(
                                    color:
                                        AppColors.of(context).outlineVariant),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.input),
                                borderSide: BorderSide(
                                    color: AppColors.of(context).primary,
                                    width: 1.5),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpace.s12),

                          // 3. Kết Quả Header
                          Wrap(
                            runSpacing: AppSpace.s8,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Text(
                                'Danh sách 66 chủ đề (${displayed.length})',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context)
                                          .onSurfaceVariant,
                                    ),
                              ),
                              if (_searchQuery.isNotEmpty)
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _searchQuery = '';
                                      _searchController.clear();
                                    });
                                  },
                                  child: Text(
                                    'Xóa tìm kiếm',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium!
                                        .copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.of(context).primary,
                                        ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // 4. Danh Sách Topic Cards
                          if (displayed.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(36),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                    color: AppColors.of(context).outline,
                                    width: 1.5),
                              ),
                              child: Column(
                                children: [
                                  Icon(Icons.search_off_rounded,
                                      size: 44,
                                      color: AppColors.of(context)
                                          .onSurfaceVariant),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Không tìm thấy chủ đề nào cho "$_searchQuery"',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium!
                                        .copyWith(
                                            color: AppColors.of(context)
                                                .onSurfaceVariant),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            )
                          else
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: displayed.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 14),
                              itemBuilder: (context, index) {
                                final topic = displayed[index];
                                final isExpanded =
                                    _expandedTopicIds.contains(topic.id);
                                return _buildTopicCard(topic, isExpanded);
                              },
                            ),
                          const SizedBox(height: AppSpace.s40),
                        ],
                      ),
                    )),
    );
  }

  Widget _buildTopicCard(SpeakingTopic topic, bool isExpanded) {
    final cueQ = topic.questions.firstWhere(
      (q) => q.part == SpeakingPart.part2,
      orElse: () => topic.questions.first,
    );
    final prompts = cueQ.cueCardPrompts ?? [];
    final p3Questions =
        topic.questions.where((q) => q.part == SpeakingPart.part3).toList();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.of(context).outline),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card with InkWell so tapping anywhere expands/collapses
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                setState(() {
                  if (isExpanded) {
                    _expandedTopicIds.remove(topic.id);
                  } else {
                    _expandedTopicIds.add(topic.id);
                  }
                });
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Tầng 1: Top Badges
                    Wrap(
                      runSpacing: AppSpace.s8,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.of(context).primaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'PART 2–3',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.of(context).primary,
                                ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: AppColors.of(context).surfaceContainerLow,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                                color: AppColors.of(context).outline,
                                width: 1.5),
                          ),
                          child: Text(
                            'Cue Card + ${p3Questions.length} câu Part 3',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.of(context).onSurfaceVariant,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Tầng 2: Title & Subtitle (Full-width, đồng đều chiều cao)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 40),
                      child: Text(
                        topic.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style:
                            Theme.of(context).textTheme.titleMedium!.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.of(context).onSurface,
                                  height: 1.3,
                                ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      topic.titleVi,
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w500,
                            color: AppColors.of(context).onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: AppSpace.s12),

                    // Tầng 3: Action Buttons Bar
                    Wrap(
                      runSpacing: AppSpace.s8,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => SpeakingPracticeScreen(
                                  topic: topic,
                                  initialQuestionIndex: 0,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.play_arrow_rounded,
                              size: AppDimensions.iconExtraSmall,
                              color: Colors.white),
                          label: Text(
                            'Luyện tập',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.of(context).primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            minimumSize: const Size(AppDimensions.touchTarget,
                                AppDimensions.buttonMinHeight),
                            tapTargetSize: MaterialTapTargetSize.padded,
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.s8),
                        OutlinedButton.icon(
                          onPressed: () => _copyTopicData(topic),
                          icon: Icon(Icons.copy_rounded,
                              size: AppDimensions.iconExtraSmall,
                              color: AppColors.of(context).onSurfaceVariant),
                          label: Text(
                            'Sao chép',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.of(context).onSurfaceVariant,
                                ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 6),
                            minimumSize: const Size(AppDimensions.touchTarget,
                                AppDimensions.buttonMinHeight),
                            tapTargetSize: MaterialTapTargetSize.padded,
                            side: BorderSide(
                                color: AppColors.of(context).outlineVariant),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button),
                            ),
                          ),
                        ),
                        Wrap(
                          runSpacing: AppSpace.s8,
                          children: [
                            Text(
                              isExpanded ? 'Thu gọn' : 'Chi tiết',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium!
                                  .copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: isExpanded
                                        ? AppColors.of(context).primary
                                        : AppColors.of(context)
                                            .onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              isExpanded
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: AppDimensions.iconSmall,
                              color: isExpanded
                                  ? AppColors.of(context).primary
                                  : AppColors.of(context).onSurfaceVariant,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Content Accordion: Cue Card Box + Part 3 Questions
          if (isExpanded) ...[
            Divider(
                height: 1, color: AppColors.of(context).surfaceContainerHigh),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              color: AppColors.of(context).surfaceContainerLow,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Hộp Cue Card You should say
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFB45309),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'CUE CARD',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white),
                              ),
                            ),
                            Text(
                              'Chuẩn bị: 1 phút • Trình bày: 2 phút',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium!
                                  .copyWith(
                                      color: const Color(0xFF78350F),
                                      fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpace.s8),
                        if (prompts.isNotEmpty) ...[
                          Text(
                            'You should say:',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF92400E)),
                          ),
                          const SizedBox(height: AppSpace.s4),
                          ...prompts.map(
                            (p) => Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('• ',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall!
                                          .copyWith(
                                              color: const Color(0xFFB45309),
                                              fontWeight: FontWeight.bold)),
                                  Expanded(
                                    child: Text(
                                      p,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall!
                                          .copyWith(
                                              color: const Color(0xFF78350F),
                                              height: 1.3),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Part 3 Questions
                  if (p3Questions.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      runSpacing: AppSpace.s8,
                      children: [
                        Icon(Icons.forum_outlined,
                            size: AppDimensions.iconExtraSmall,
                            color: AppColors.of(context).primary),
                        const SizedBox(width: 5),
                        Text(
                          'Part 3 Follow-up Questions (${p3Questions.length}):',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall!
                              .copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.of(context).onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s8),
                    ...p3Questions.map((q) {
                      final originalIndex = topic.questions.indexOf(q);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => SpeakingPracticeScreen(
                                  topic: topic,
                                  initialQuestionIndex:
                                      originalIndex >= 0 ? originalIndex : 0,
                                ),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: AppColors.of(context).outline,
                                  width: 1.5),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Q. ',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall!
                                      .copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.of(context).primary,
                                      ),
                                ),
                                Expanded(
                                  child: Text(
                                    q.questionText,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall!
                                        .copyWith(
                                          fontWeight: FontWeight.w500,
                                          color:
                                              AppColors.of(context).onSurface,
                                          height: 1.35,
                                        ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.mic_none_rounded,
                                  size: AppDimensions.iconExtraSmall,
                                  color: AppColors.of(context).onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
