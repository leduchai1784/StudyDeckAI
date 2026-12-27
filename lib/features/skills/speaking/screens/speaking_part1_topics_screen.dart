import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/widgets/custom_loading.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../models/speaking_model.dart';
import '../data/speaking_forecast_repository.dart';
import '../services/speaking_topic_progress_controller.dart';
import 'speaking_practice_screen.dart';
import 'speaking_part1_topic_card.dart';
import '../../../../shared/widgets/app_back_button.dart';

class SpeakingPart1TopicsScreen extends StatefulWidget {
  const SpeakingPart1TopicsScreen({super.key});

  @override
  State<SpeakingPart1TopicsScreen> createState() =>
      _SpeakingPart1TopicsScreenState();
}

class _SpeakingPart1TopicsScreenState extends State<SpeakingPart1TopicsScreen> {
  final String _selectedQuarter = 'Q3-2026';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  List<SpeakingTopic> _topics = [];
  bool _isLoading = true;
  bool _loadFailed = false;
  final Set<String> _expandedTopicIds = {};
  bool _openingPractice = false;
  final _progress = SpeakingTopicProgressController();

  void _progressChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _progress.addListener(_progressChanged);
    _loadTopics();
  }

  @override
  void dispose() {
    _progress.dispose();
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
          .where((t) => t.partNumber == 1 && !t.isCompulsory)
          .toList();
      setState(() {
        _topics = loaded;
        _isLoading = false;
        // Không tự động mở bất kỳ thẻ nào khi vào màn hình
      });
      await _progress.refresh();
    }
  }

  void _toggleQuestions(String topicId) {
    setState(() {
      if (!_expandedTopicIds.remove(topicId)) {
        _expandedTopicIds.add(topicId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final allP1Topics = _topics.isNotEmpty
        ? _topics
        : SpeakingForecastRepository.getAllTopics()
            .where((t) => t.partNumber == 1 && !t.isCompulsory)
            .toList();

    // 1. Quý
    var displayed =
        allP1Topics.where((t) => t.quarter == _selectedQuarter).toList();

    // 2. Search
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      displayed = displayed.where((t) {
        return t.title.toLowerCase().contains(q) ||
            t.titleVi.toLowerCase().contains(q) ||
            t.questions
                .any((item) => item.questionText.toLowerCase().contains(q));
      }).toList();
    }

    return Scaffold(
      backgroundColor: AppColors.of(context).surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        toolbarHeight: 16 + MediaQuery.textScalerOf(context).scale(44),
        title: Text(
          'Part 1 · Luyện theo chủ đề',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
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
                                  'Tìm chủ đề hoặc câu hỏi',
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
                                _searchQuery.isEmpty
                                    ? '${displayed.length} chủ đề · Quý 3/2026'
                                    : '${displayed.length}/${allP1Topics.where((t) => t.quarter == _selectedQuarter).length} chủ đề',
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

                          if (_progress.state == SpeakingTopicProgressState.error)
                            TextButton.icon(
                              onPressed: _progress.refresh,
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Thử lại tiến độ'),
                            ),
                          // 4. Danh Sách Topic Cards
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
                                  const SizedBox(height: AppSpace.s12),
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

  Future<void> _openPractice(SpeakingTopic topic, int index) async {
    if (!mounted || _openingPractice || index < 0 ||
        index >= topic.questions.length) {
      return;
    }
    final launchLease = UserScope.instance.capture();
    _openingPractice = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          settings: activeStudyRouteSettings,
          builder: (_) => SpeakingPracticeScreen(
            topic: topic,
            initialQuestionIndex: index,
            launchLease: launchLease,
          ),
        ),
      );
    } finally {
      _openingPractice = false;
      if (mounted) await _progress.refresh();
    }
  }

  Widget _buildTopicCard(SpeakingTopic topic, bool isExpanded) {
    return SpeakingPart1TopicCard(
      key: ValueKey(topic.id),
      topic: topic,
      expanded: isExpanded,
      completion: _progress.topic(topic.id),
      onToggle: () => _toggleQuestions(topic.id),
      onPractice: (questionIndex) => _openPractice(topic, questionIndex),
    );
  }
}
