import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/widgets/custom_loading.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../app/theme.dart';
import '../models/speaking_model.dart';
import '../data/speaking_forecast_repository.dart';
import 'speaking_practice_screen.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';

class SpeakingForecastScreen extends StatefulWidget {
  const SpeakingForecastScreen({super.key});

  @override
  State<SpeakingForecastScreen> createState() => _SpeakingForecastScreenState();
}

class _SpeakingForecastScreenState extends State<SpeakingForecastScreen> {
  final String _selectedQuarter = 'Q3-2026';

  // Part filter: 'compulsory' (2), 'part1_topic' (44), 'part2_3' (66)
  String _selectedPartFilter = 'compulsory';

  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  List<SpeakingTopic> _topics = [];
  bool _isLoading = true;
  bool _loadFailed = false;
  bool _openingMixed = false;
  bool _openingPractice = false;

  // Set lưu trữ các topic ID đang mở rộng (Accordion)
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
      _topics = [];
      _expandedTopicIds.clear();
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
      final loaded = SpeakingForecastRepository.getAllTopics();
      setState(() {
        _topics = loaded;
        _isLoading = false;
        // Không tự động mở bất kỳ thẻ nào khi vào màn hình
      });
    }
  }

  /// Lọc danh sách theo Quý và Part Filter
  List<SpeakingTopic> _getQuarterAndPartTopics(List<SpeakingTopic> allTopics) {
    // 1. Quý
    var list = allTopics.where((t) => t.quarter == _selectedQuarter).toList();

    // 2. Part
    switch (_selectedPartFilter) {
      case 'compulsory':
        return list.where((t) => t.isCompulsory && t.partNumber == 1).toList();
      case 'part1_topic':
        return list
            .where((t) => t.partNumber == 1 && !t.isCompulsory)
            .toList();
      case 'part2_3':
        return list.where((t) => t.partNumber == 2).toList();
      case 'all':
      default:
        return list;
    }
  }

  Future<void> _copyTopicQuestions(SpeakingTopic topic) async {
    final buffer = StringBuffer();
    buffer.writeln('${topic.title} (${topic.titleVi})');
    buffer.writeln('---------------------------');
    for (int i = 0; i < topic.questions.length; i++) {
      final q = topic.questions[i];
      if (q.cueCardPrompts != null && q.cueCardPrompts!.isNotEmpty) {
        buffer.writeln('Part 2 Cue Card: ${q.questionText}');
        buffer.writeln('You should say:');
        for (final p in q.cueCardPrompts!) {
          buffer.writeln('  • $p');
        }
      } else {
        buffer.writeln('Q${i + 1}. ${q.questionText}');
      }
    }

    try {
      await Clipboard.setData(ClipboardData(text: buffer.toString()));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã sao chép chủ đề "${topic.title}"')),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chưa sao chép được. Hãy thử lại.')),
        );
      }
    }
  }

  List<SpeakingTopic> _mixedPool(List<SpeakingTopic> topics, int group) =>
      topics.where((topic) {
        if (topic.quarter != _selectedQuarter) return false;
        if (group < 2) {
          return topic.partNumber == 1 &&
              topic.isCompulsory == (group == 0) &&
              topic.questions.any((q) => q.part == SpeakingPart.part1);
        }
        return topic.partNumber == 2 &&
            topic.questions.any((q) => q.part == SpeakingPart.part2) &&
            topic.questions.any((q) => q.part == SpeakingPart.part3);
      }).toList();

  bool _canBuildMixed(List<SpeakingTopic> topics) =>
      !_isLoading && !_loadFailed &&
      [0, 1, 2].every((group) => _mixedPool(topics, group).isNotEmpty);

  Future<void> _openPractice(SpeakingTopic topic, int index,
      {UserLease? launchLease}) async {
    final lease = launchLease ?? UserScope.instance.capture();
    if (!mounted || !lease.isCurrent || _openingPractice ||
        index < 0 || index >= topic.questions.length ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _openingPractice = true;
    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          settings: activeStudyRouteSettings,
          builder: (_) => SpeakingPracticeScreen(
              topic: topic, initialQuestionIndex: index, launchLease: lease),
        ),
      );
    } finally {
      _openingPractice = false;
    }
  }

  Future<void> _startMockExam() async {
    if (!_canBuildMixed(_topics) || _openingMixed || _openingPractice) return;
    final launchLease = UserScope.instance.capture();
    _openingMixed = true;
    final random = Random();
    SpeakingTopic draw(int group) {
      final pool = _mixedPool(_topics, group);
      return pool[random.nextInt(pool.length)];
    }

    final basic = draw(0);
    final topic = draw(1);
    final discussion = draw(2);
    final basicQuestions = basic.questions
        .where((q) => q.part == SpeakingPart.part1).take(3).toList();
    final topicQuestions = topic.questions
        .where((q) => q.part == SpeakingPart.part1).take(3).toList();
    final cue = discussion.questions.firstWhere((q) => q.part == SpeakingPart.part2);
    final followUp = discussion.questions
        .where((q) => q.part == SpeakingPart.part3).take(3).toList();
    final questions = [...basicQuestions, ...topicQuestions, cue, ...followUp];
    final mixed = SpeakingTopic(
      id: 'mixed_speaking_${DateTime.now().millisecondsSinceEpoch}',
      quarter: _selectedQuarter,
      title: 'Phiên luyện tổng hợp',
      titleVi: 'Part 1–3',
      categoryTag: 'daily_life',
      bandTarget: 'Tham khảo',
      tagLabel: 'LUYỆN TẬP',
      partNumber: 2,
      questions: questions,
    );

    try {
      final approved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) {
          final type = Theme.of(ctx).textTheme;
          return FractionallySizedBox(
            heightFactor: 0.72,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(child: Text('Luyện tổng hợp Part 1–3',
                          style: type.titleLarge)),
                      IconButton(
                        tooltip: 'Đóng',
                        onPressed: () => Navigator.pop(ctx, false),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('${questions.length} câu lấy từ kho chủ đề đã tải.',
                                style: type.bodyMedium),
                            const SizedBox(height: 8),
                            const Text('Luyện theo mẫu, không có giám khảo AI '
                                'hoặc điểm IELTS.'),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: LearnHub.surface(ctx, depth: 0),
                              child: Column(
                                children: [
                                  _buildMockItemRow(
                                    icon: '1',
                                    part: 'Part 1 · Cơ bản',
                                    topicName: basic.title,
                                    count: '${basicQuestions.length} câu',
                                  ),
                                  const Divider(),
                                  _buildMockItemRow(
                                    icon: '1',
                                    part: 'Part 1 · Chủ đề',
                                    topicName: topic.title,
                                    count: '${topicQuestions.length} câu',
                                  ),
                                  const Divider(),
                                  _buildMockItemRow(
                                    icon: '2–3',
                                    part: 'Part 2 và Part 3',
                                    topicName: discussion.title,
                                    count: '1 Cue Card + ${followUp.length} câu',
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: FilledButton.styleFrom(
                        backgroundColor: LearnHub.green,
                        foregroundColor: LearnHub.ink,
                        minimumSize: const Size(0, 48),
                      ),
                      child: const Text('Bắt đầu phiên luyện'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
      if (mounted && approved == true && launchLease.isCurrent) {
        await _openPractice(mixed, 0, launchLease: launchLease);
      }
    } finally {
      _openingMixed = false;
    }
  }

  Widget _buildMockItemRow({
    required String icon,
    required String part,
    required String topicName,
    required String count,
  }) {
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              color: LearnHub.sky, borderRadius: BorderRadius.circular(6)),
          child: Text(icon, style: const TextStyle(color: LearnHub.ink)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(part, style: type.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant)),
              Text(topicName, style: type.titleSmall),
              const SizedBox(height: 4),
              Text(count, style: type.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final allTopics = _topics;

    // 1. Quý topics
    final quarterAllTopics =
        allTopics.where((t) => t.quarter == _selectedQuarter).toList();

    // 2. Part topics
    final baseTopics = _getQuarterAndPartTopics(allTopics);

    // 3. Search Filter
    var displayed = baseTopics;
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      displayed = displayed.where((t) {
        return t.title.toLowerCase().contains(q) ||
            t.titleVi.toLowerCase().contains(q) ||
            t.questions
                .any((item) => item.questionText.toLowerCase().contains(q));
      }).toList();
    }

    // Đếm số lượng topic theo từng Part trong Quý
    final countCompulsory = quarterAllTopics
        .where((t) => t.isCompulsory && t.partNumber == 1)
        .length;
    final countPart1 = quarterAllTopics
        .where((t) => t.partNumber == 1 && !t.isCompulsory)
        .length;
    final countPart23 = quarterAllTopics.where((t) => t.partNumber == 2).length;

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
              'Kho chủ đề Speaking',
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
            ),
            Text(
              'Luyện theo Part · Quý 3/2026',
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
                          // 2. Part Filter Bar (Phong cách theieltsdictionary.com/practice/speaking/forecast)
                          Wrap(
                              spacing: AppSpace.s8,
                              runSpacing: AppSpace.s8,
                              children: [
                                // PART 1 BẮT BUỘC (2)
                                _buildPartFilterButton(
                                  key: 'compulsory',
                                  label: 'PART 1 CƠ BẢN ($countCompulsory)',
                                  activeBgColor: AppColors.of(context).primary,
                                  activeTextColor: AppColors.of(context).onPrimary,
                                  activeBorderColor:
                                      AppColors.of(context).primary,
                                ),

                                // PART 1 CHỦ ĐỀ (44)
                                _buildPartFilterButton(
                                  key: 'part1_topic',
                                  label: 'PART 1 CHỦ ĐỀ ($countPart1)',
                                  activeBgColor: AppColors.of(context).primary,
                                  activeTextColor: AppColors.of(context).onPrimary,
                                  activeBorderColor:
                                      AppColors.of(context).primary,
                                ),

                                // PART 2 + 3 (66)
                                _buildPartFilterButton(
                                  key: 'part2_3',
                                  label: 'PART 2 + 3 ($countPart23)',
                                  activeBgColor: AppColors.of(context).primary,
                                  activeTextColor: AppColors.of(context).onPrimary,
                                  activeBorderColor:
                                      AppColors.of(context).primary,
                                ),

                              ],
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _canBuildMixed(allTopics)
                                  ? _startMockExam : null,
                              icon: const Icon(Icons.casino_rounded),
                              label: const Text('Luyện tổng hợp Part 1–3'),
                            ),
                          ),
                          if (!_canBuildMixed(allTopics))
                            const Text('Chưa đủ chủ đề để luyện tổng hợp.'),

                          const SizedBox(height: AppSpace.s12),

                          // 3. Search Bar
                          TextField(
                            controller: _searchController,
                            onChanged: (val) =>
                                setState(() => _searchQuery = val.trim()),
                            decoration: InputDecoration(
                              hintText:
                                  'Tìm chủ đề hoặc câu hỏi (Where you live, Routine, Music...)...',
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

                          // 5. Header Kết Quả
                          Wrap(
                            runSpacing: AppSpace.s8,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Text(
                                'Danh sách chủ đề (${displayed.length})',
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
                                    'Đặt lại bộ lọc',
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

                          // 6. Danh Sách Topic Cards
                          if (displayed.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(36),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AppColors.of(context).surface,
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
                                    _searchQuery.isNotEmpty
                                        ? 'Không tìm thấy chủ đề nào cho "$_searchQuery"'
                                        : 'Chưa có chủ đề nào trong bộ lọc này',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium!
                                        .copyWith(
                                            color: AppColors.of(context)
                                                .onSurfaceVariant),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: AppSpace.s12),
                                  TextButton.icon(
                                    onPressed: () {
                                      setState(() {
                                        _searchQuery = '';
                                        _searchController.clear();
                                      });
                                    },
                                    icon: const Icon(Icons.refresh_rounded,
                                        size: AppDimensions.iconExtraSmall),
                                    label: const Text('Xóa từ khóa tìm kiếm'),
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
                                  const SizedBox(height: AppSpace.s12),
                              itemBuilder: (context, index) {
                                final topic = displayed[index];
                                final isExpanded =
                                    _expandedTopicIds.contains(topic.id);
                                return _buildTopicCard(
                                    topic, index, isExpanded);
                              },
                            ),
                          const SizedBox(height: AppSpace.s40),
                        ],
                      ),
                    )),
    );
  }

  Widget _buildPartFilterButton({
    required String key,
    required String label,
    required Color activeBgColor,
    required Color activeTextColor,
    required Color activeBorderColor,
  }) {
    final isSelected = _selectedPartFilter == key;

    return InkWell(
      onTap: () {
        setState(() {
          _selectedPartFilter = key;
        });
      },
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? activeBgColor : AppColors.of(context).surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? activeBorderColor
                : AppColors.of(context).outlineVariant,
            width: isSelected ? 1.5 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: activeBgColor.withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? activeTextColor
                    : AppColors.of(context).onSurface,
                letterSpacing: 0.2,
              ),
        ),
      ),
    );
  }

  /// Card Chủ Đề theo thiết kế The IELTS Dictionary (Header gọn gàng + Accordion xem câu hỏi)
  Widget _buildTopicCard(SpeakingTopic topic, int index, bool isExpanded) {
    final category = topic.category;
    final isCompulsory = topic.isCompulsory && topic.partNumber == 1;
    final isPart23 = topic.partNumber == 2;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.of(context).outlineVariant,
          width: 1.0,
        ),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header Card (Chứa Tiêu đề + Nút Luyện Tập + Nút Copy + Chevron toggle)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Hàng Badges trên cùng
                Wrap(
                  runSpacing: AppSpace.s8,
                  children: [
                    // Badge Part
                    if (isCompulsory) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.of(context).primaryContainer,
                          borderRadius: BorderRadius.circular(4),
                          border:
                              Border.all(color: AppColors.of(context).outline),
                        ),
                        child: Text(
                          'PART 1 CƠ BẢN',
                          style:
                              Theme.of(context).textTheme.labelMedium!.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.of(context).primary,
                                  ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ] else if (isPart23) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.of(context).primaryContainer,
                          borderRadius: BorderRadius.circular(6),
                          border:
                              Border.all(color: AppColors.of(context).outline),
                        ),
                        child: Text(
                          '🎯 PART 2 & 3',
                          style:
                              Theme.of(context).textTheme.labelMedium!.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.of(context).primary,
                                  ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.of(context).surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'PART 1 CHỦ ĐỀ',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium!
                              .copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.of(context).onSurfaceVariant,
                              ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],

                    // Badge Nhóm Ngữ Nghĩa
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: category.badgeBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Wrap(
                        runSpacing: AppSpace.s8,
                        children: [
                          Text(category.icon,
                              style: Theme.of(context).textTheme.bodySmall!),
                          const SizedBox(width: 3.5),
                          Text(
                            category.shortLabel,
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: LearnHub.ink,
                                ),
                          ),
                        ],
                      ),
                    ),

                    // Số lượng câu
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).surfaceContainerLow,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                            color: AppColors.of(context).outline, width: 1.5),
                      ),
                      child: Text(
                        isPart23
                            ? '${topic.questions.where((q) => q.part == SpeakingPart.part2).length} Cue Card + ${topic.questions.where((q) => q.part == SpeakingPart.part3).length} câu'
                            : '${topic.questions.length} câu',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.of(context).onSurfaceVariant,
                                ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Tiêu đề & Nút thao tác
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Tiêu đề tiếng Anh & tiếng Việt
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          topic.title,
                          style:
                              Theme.of(context).textTheme.titleMedium!.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.of(context).onSurface,
                                    height: 1.3,
                                  ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          topic.titleVi,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall!
                              .copyWith(
                                fontWeight: FontWeight.w500,
                                color: AppColors.of(context).onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),

                    const SizedBox(height: AppSpace.s8),

                    // Cụm nút thao tác (Luyện tập, Copy, Expand)
                    Wrap(
                      runSpacing: AppSpace.s8,
                      children: [
                        // Nút ▶ Luyện tập (Phong cách vàng như theieltsdictionary)
                        ElevatedButton.icon(
                          onPressed: topic.questions.isEmpty
                              ? null : () => _openPractice(topic, 0),
                          icon: Icon(Icons.play_arrow_rounded,
                              size: AppDimensions.iconExtraSmall,
                              color: AppColors.of(context).onPrimary),
                          label: Text(
                            'Luyện tập',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onPrimary,
                                ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.of(context).primary,
                            foregroundColor: AppColors.of(context).onPrimary,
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
                        const SizedBox(width: 6),

                        // Nút Copy
                        IconButton(
                          icon: Icon(Icons.copy_rounded,
                              size: AppDimensions.iconExtraSmall,
                              color: AppColors.of(context).onSurfaceVariant),
                          tooltip: 'Sao chép câu hỏi',
                          constraints: const BoxConstraints(),
                          padding: const EdgeInsets.all(6),
                          onPressed: () => _copyTopicQuestions(topic),
                        ),

                        // Nút Toggle Accordion
                        IconButton(
                          icon: Icon(
                            isExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: AppDimensions.iconSmall,
                            color: AppColors.of(context).onSurfaceVariant,
                          ),
                          tooltip: isExpanded ? 'Thu gọn' : 'Xem câu hỏi',
                          constraints: const BoxConstraints(),
                          padding: const EdgeInsets.all(6),
                          onPressed: () {
                            setState(() {
                              if (isExpanded) {
                                _expandedTopicIds.remove(topic.id);
                              } else {
                                _expandedTopicIds.add(topic.id);
                              }
                            });
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 2. Nội dung mở rộng Accordion (Danh sách câu hỏi với chữ Q. màu cam)
          if (isExpanded) ...[
            Divider(
                height: 1, color: AppColors.of(context).surfaceContainerHigh),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              color: AppColors.of(context).surfaceContainerLow,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // NẾU LÀ PART 2 & 3: Hiển thị hộp vàng Cue Card "You should say:"
                  if (isPart23) ...[
                    _buildCueCardBox(topic),
                    const SizedBox(height: AppSpace.s12),
                    // Tiêu đề câu hỏi Part 3
                    Wrap(
                      runSpacing: AppSpace.s8,
                      children: [
                        Icon(Icons.forum_outlined,
                            size: AppDimensions.iconExtraSmall,
                            color: AppColors.of(context).primary),
                        const SizedBox(width: 5),
                        Text(
                          'Part 3 · ${topic.questions.where((q) => q.part == SpeakingPart.part3).length} câu:',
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
                  ],

                  // Danh sách câu hỏi (Part 1 hoặc Part 3 questions)
                  ..._buildQuestionItems(topic, isPart23),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Khung hiển thị Part 2 Cue Card (Phong cách The IELTS Dictionary)
  Widget _buildCueCardBox(SpeakingTopic topic) {
    final cues = topic.questions.where((q) => q.part == SpeakingPart.part2);
    if (cues.isEmpty) return const Text('Chưa có Cue Card.');
    final cueQ = cues.first;
    final prompts = cueQ.cueCardPrompts ?? [];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB), // Vàng kem nhạt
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
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFB45309),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'CUE CARD',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ),
              Text(
                'Chuẩn bị: 1 phút • Trình bày: 2 phút',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: const Color(0xFF78350F),
                    fontWeight: FontWeight.w500),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          Text(
            cueQ.questionText,
            style: Theme.of(context).textTheme.titleSmall!.copyWith(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF78350F),
                ),
          ),
          if (prompts.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            Text(
              'You should say:',
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  fontWeight: FontWeight.bold, color: const Color(0xFF92400E)),
            ),
            const SizedBox(height: AppSpace.s4),
            ...prompts.map(
              (p) => Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('• ',
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            color: const Color(0xFFB45309),
                            fontWeight: FontWeight.bold)),
                    Expanded(
                      child: Text(
                        p,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            color: const Color(0xFF78350F), height: 1.3),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _openPractice(topic, topic.questions.indexOf(cueQ)),
              icon: const Icon(Icons.mic_rounded,
                  size: AppDimensions.iconExtraSmall, color: Color(0xFFB45309)),
              label: Text(
                'Luyện bài nói Cue Card này',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFFB45309)),
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(
                    AppDimensions.touchTarget, AppDimensions.buttonMinHeight),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Danh sách các câu hỏi hiển thị dạng: Q. [Nội dung câu hỏi] với tiền tố Q. màu cam
  List<Widget> _buildQuestionItems(SpeakingTopic topic, bool isPart23) {
    // Nếu là Part 2 & 3, chỉ lấy các câu Part 3
    final questionsToShow = isPart23
        ? topic.questions.where((q) => q.part == SpeakingPart.part3).toList()
        : topic.questions;

    return questionsToShow.map((q) {
      final originalIndex = topic.questions.indexOf(q);

      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: InkWell(
          onTap: originalIndex < 0 ? null : () => _openPractice(topic, originalIndex),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.of(context).surface,
              borderRadius: BorderRadius.circular(8),
              border:
                  Border.all(color: AppColors.of(context).outline, width: 1.5),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Q. ',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
                ),
                Expanded(
                  child: Text(
                    q.questionText,
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                          fontWeight: FontWeight.w500,
                          color: AppColors.of(context).onSurface,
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
    }).toList();
  }
}
