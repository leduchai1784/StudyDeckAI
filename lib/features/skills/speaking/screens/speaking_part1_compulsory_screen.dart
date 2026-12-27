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

class SpeakingPart1CompulsoryScreen extends StatefulWidget {
  const SpeakingPart1CompulsoryScreen({super.key});

  @override
  State<SpeakingPart1CompulsoryScreen> createState() =>
      _SpeakingPart1CompulsoryScreenState();
}

class _SpeakingPart1CompulsoryScreenState
    extends State<SpeakingPart1CompulsoryScreen> {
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
          .where((t) => t.isCompulsory && t.partNumber == 1)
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
    return Scaffold(
      backgroundColor: AppColors.of(context).surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        toolbarHeight: 16 + MediaQuery.textScalerOf(context).scale(44),
        title: Text(
          'Part 1 · Chủ đề cơ bản',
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
                          horizontal: 14, vertical: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_topics.length} chủ đề · ${_topics.fold<int>(0, (sum, t) => sum + t.questions.length)} câu hỏi',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(color: AppColors.of(context).onSurfaceVariant),
                          ),
                          const SizedBox(height: AppSpace.s12),
                          if (_topics.isEmpty)
                            const Text('Chưa có chủ đề để luyện tập.'),
                          if (_progress.state == SpeakingTopicProgressState.error)
                            TextButton.icon(
                              onPressed: _progress.refresh,
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Thử lại tiến độ'),
                            ),
                          // Danh sách chủ đề cơ bản
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _topics.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 14),
                            itemBuilder: (context, index) {
                              final topic = _topics[index];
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
