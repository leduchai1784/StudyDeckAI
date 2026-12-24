import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../app/theme.dart';
import '../models/speaking_model.dart';
import '../data/speaking_forecast_repository.dart';
import 'speaking_practice_screen.dart';
import '../../../../shared/widgets/app_back_button.dart';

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
            .where((t) => t.partNumber == 1 && !t.id.contains('compulsory'))
            .toList();
      case 'part2_3':
        return list.where((t) => t.partNumber == 2).toList();
      case 'all':
      default:
        return list;
    }
  }

  void _copyTopicQuestions(SpeakingTopic topic) {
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

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content:
            Text('Đã sao chép câu hỏi chủ đề "${topic.title}" vào bộ nhớ tạm'),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _startMockExam() {
    final allTopics = _topics.isNotEmpty
        ? _topics
        : SpeakingForecastRepository.getAllTopics();
    final random = Random();

    // Bốc 1 chủ đề Part 1 bắt buộc
    final compTopics =
        allTopics.where((t) => t.isCompulsory && t.partNumber == 1).toList();
    final compTopic = compTopics.isNotEmpty
        ? compTopics[random.nextInt(compTopics.length)]
        : null;

    // Bốc 1 chủ đề Part 1 ngẫu nhiên
    final p1Topics = allTopics
        .where((t) => t.partNumber == 1 && !t.id.contains('compulsory'))
        .toList();
    final p1Topic =
        p1Topics.isNotEmpty ? p1Topics[random.nextInt(p1Topics.length)] : null;

    // Bốc 1 chủ đề Part 2+3 ngẫu nhiên
    final p2Topics = allTopics.where((t) => t.partNumber == 2).toList();
    final p2Topic =
        p2Topics.isNotEmpty ? p2Topics[random.nextInt(p2Topics.length)] : null;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.of(context).outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('🔥',
                        style: Theme.of(context).textTheme.headlineSmall!),
                  ),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'THI THẬT CỰC CĂNG (Mock Exam)',
                          style:
                              Theme.of(context).textTheme.titleMedium!.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFFDC2626),
                                  ),
                        ),
                        Text(
                          'Mô phỏng 100% phòng thi IELTS thực tế với Giám khảo AI',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall!
                              .copyWith(
                                  color:
                                      AppColors.of(context).onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.of(context).surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppColors.of(context).outline, width: 1.5),
                ),
                child: Column(
                  children: [
                    _buildMockItemRow(
                      icon: '📌',
                      part: 'Part 1 Bắt buộc',
                      topicName: compTopic?.title ?? 'Where you live now',
                      count: '3 câu',
                    ),
                    Divider(
                        height: 12,
                        color: AppColors.of(context).outlineVariant),
                    _buildMockItemRow(
                      icon: '🎲',
                      part: 'Part 1 Chủ đề',
                      topicName: p1Topic?.title ?? 'Technology & Gadgets',
                      count: '3 câu',
                    ),
                    Divider(
                        height: 12,
                        color: AppColors.of(context).outlineVariant),
                    _buildMockItemRow(
                      icon: '🎯',
                      part: 'Part 2 & 3',
                      topicName: p2Topic?.title ?? 'Describe a person you met',
                      count: 'Cue Card + 3 câu thảo luận',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  // Lắp ráp bài thi Mock Exam
                  final mockQuestions = <SpeakingQuestion>[];
                  if (compTopic != null) {
                    mockQuestions.addAll(compTopic.questions.take(3));
                  }
                  if (p1Topic != null) {
                    mockQuestions.addAll(p1Topic.questions.take(3));
                  }
                  if (p2Topic != null) {
                    mockQuestions.addAll(p2Topic.questions.take(4));
                  }

                  final examTopic = SpeakingTopic(
                    id: 'ielts_mock_exam_${DateTime.now().millisecondsSinceEpoch}',
                    quarter: _selectedQuarter,
                    title:
                        'IELTS Real Mock Exam (${p2Topic?.title ?? "General"})',
                    titleVi: 'Bài thi thử mô phỏng phòng thi thật IELTS',
                    categoryTag: 'daily_life',
                    bandTarget: 'Band 0 - 9.0',
                    tagLabel: 'MOCK EXAM THI THẬT',
                    partNumber: 2,
                    isCompulsory: true,
                    questions: mockQuestions,
                  );

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      settings: activeStudyRouteSettings,
                      builder: (context) => SpeakingPracticeScreen(
                        topic: examTopic,
                        initialQuestionIndex: 0,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.record_voice_over_rounded,
                    color: Colors.white, size: AppDimensions.iconSmall),
                label: Text(
                  'BƯỚC VÀO PHÒNG THI NGAY',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall!
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button)),
                  elevation: 0,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMockItemRow({
    required String icon,
    required String part,
    required String topicName,
    required String count,
  }) {
    return Row(
      children: [
        Text(icon, style: Theme.of(context).textTheme.bodyMedium!),
        const SizedBox(width: AppSpace.s8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(part,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurfaceVariant)),
              Text(
                topicName,
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.of(context).onSurface),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.of(context).outlineVariant,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            count,
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final allTopics = _topics.isNotEmpty
        ? _topics
        : SpeakingForecastRepository.getAllTopics();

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
        .where((t) => t.partNumber == 1 && !t.id.contains('compulsory'))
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
              'Forecast Speaking 2026',
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
            ),
            Text(
              'Bộ đề dự đoán thi thật theieltsdictionary',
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
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Wrap(
                              runSpacing: AppSpace.s8,
                              children: [
                                // PART 1 BẮT BUỘC (2)
                                _buildPartFilterButton(
                                  key: 'compulsory',
                                  label: 'PART 1 BẮT BUỘC ($countCompulsory)',
                                  activeBgColor: AppColors.of(context).primary,
                                  activeTextColor: Colors.white,
                                  activeBorderColor:
                                      AppColors.of(context).primary,
                                ),
                                const SizedBox(width: AppSpace.s8),

                                // PART 1 CHỦ ĐỀ (44)
                                _buildPartFilterButton(
                                  key: 'part1_topic',
                                  label: 'PART 1 CHỦ ĐỀ ($countPart1)',
                                  activeBgColor: AppColors.of(context).primary,
                                  activeTextColor: Colors.white,
                                  activeBorderColor:
                                      AppColors.of(context).primary,
                                ),
                                const SizedBox(width: AppSpace.s8),

                                // PART 2 + 3 (66)
                                _buildPartFilterButton(
                                  key: 'part2_3',
                                  label: 'PART 2 + 3 ($countPart23)',
                                  activeBgColor: AppColors.of(context).primary,
                                  activeTextColor: Colors.white,
                                  activeBorderColor:
                                      AppColors.of(context).primary,
                                ),
                                const SizedBox(width: AppSpace.s8),

                                // Nút THI THẬT CỰC CĂNG (Đỏ cam nổi bật như ảnh)
                                InkWell(
                                  onTap: _startMockExam,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 9),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFFEF4444),
                                          Color(0xFFDC2626)
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                          color: const Color(0xFFB91C1C),
                                          width: 1.5),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFFDC2626)
                                              .withValues(alpha: 0.3),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Wrap(
                                      runSpacing: AppSpace.s8,
                                      children: [
                                        Text('🔥 ',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium!),
                                        Text(
                                          'THI THẬT CỰC CĂNG',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall!
                                              .copyWith(
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                                letterSpacing: 0.3,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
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
          color: isSelected ? activeBgColor : Colors.white,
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
                          '📌 BẮT BUỘC THI',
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
                                  color: category.primaryColor,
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
                            ? 'Cue Card + ${topic.questions.length - 1} p3'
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
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                settings: activeStudyRouteSettings,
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
                          'Part 3 Follow-up Questions (${topic.questions.length - 1}):',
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
    final cueQ = topic.questions.firstWhere(
      (q) => q.part == SpeakingPart.part2,
      orElse: () => topic.questions.first,
    );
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
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    settings: activeStudyRouteSettings,
                    builder: (context) => SpeakingPracticeScreen(
                      topic: topic,
                      initialQuestionIndex: 0,
                    ),
                  ),
                );
              },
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
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                settings: activeStudyRouteSettings,
                builder: (context) => SpeakingPracticeScreen(
                  topic: topic,
                  initialQuestionIndex: originalIndex >= 0 ? originalIndex : 0,
                ),
              ),
            );
          },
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
