import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/widgets/custom_loading.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../app/theme.dart';
import '../models/speaking_model.dart';
import '../data/speaking_forecast_repository.dart';
import '../services/speaking_completion_store.dart';
import '../services/speaking_topic_progress_controller.dart';
import '../widgets/speaking_topic_progress_bars.dart';
import 'speaking_practice_screen.dart';

class SpeakingPart23Screen extends StatefulWidget {
  const SpeakingPart23Screen({super.key});

  @override
  State<SpeakingPart23Screen> createState() => _SpeakingPart23ScreenState();
}

class _SpeakingPart23ScreenState extends State<SpeakingPart23Screen> {
  final String _selectedQuarter = 'Q3-2026';
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';
  List<SpeakingTopic> _topics = [];
  bool _isLoading = true;
  bool _loadFailed = false;
  bool _opening = false;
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
    _scrollController.dispose();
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
    if (!mounted) return;
    setState(() {
      _topics = SpeakingForecastRepository.getAllTopics()
          .where((t) => t.partNumber == 2 && t.quarter == _selectedQuarter)
          .toList();
      _isLoading = false;
    });
    await _progress.refresh();
  }

  void _search(String value) {
    setState(() => _searchQuery = value.trim());
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  Future<void> _openTopic(SpeakingTopic topic, {required bool practice}) async {
    if (_opening || !mounted) return;
    final launchLease = UserScope.instance.capture();
    FocusScope.of(context).unfocus();
    _opening = true;
    try {
      if (practice) {
        final index = topic.questions
            .indexWhere((question) => question.part == SpeakingPart.part2);
        if (index < 0) return;
        await Navigator.of(context).push<void>(
            _practiceRoute(topic, index, launchLease));
      } else {
        final launch = await Navigator.of(context).push<_Part23PracticeLaunch>(
          MaterialPageRoute(
            builder: (_) => _SpeakingPart23Detail(topic: topic),
          ),
        );
        // A detail route returns a selection, not a practice completion.
        // Wait for the actual practice route before refreshing receipts.
        if (launch != null && mounted && launch.lease.isCurrent) {
          await Navigator.of(context).push<void>(
              _practiceRoute(topic, launch.index, launch.lease));
        }
      }
    } finally {
      _opening = false;
      if (mounted) await _progress.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final query = _searchQuery.toLowerCase();
    final displayed = _topics.where((topic) {
      if (query.isEmpty) return true;
      return topic.title.toLowerCase().contains(query) ||
          topic.titleVi.toLowerCase().contains(query) ||
          topic.questions.any((question) =>
              question.questionText.toLowerCase().contains(query) ||
              (question.cueCardPrompts ?? [])
                  .any((prompt) => prompt.toLowerCase().contains(query)));
    }).toList();
    final discussionCount = displayed.fold<int>(
      0,
      (count, topic) => count + _discussionQuestions(topic).length,
    );
    return Scaffold(
      backgroundColor: colors.surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: colors.surface,
        leading: const AppBackButton(),
        title: const _Part23Title(
            title: 'Part 2–3', subtitle: 'Cue Card và thảo luận'),
        toolbarHeight: 54 + MediaQuery.textScalerOf(context).scale(16),
      ),
      body: ResponsiveContent(
        child: _loadFailed
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Không thể tải chủ đề Speaking.'),
                  TextButton(onPressed: _loadTopics, child: const Text('Thử lại')),
                ]),
              )
            : _isLoading
                ? const Center(child: CustomLoading())
                : Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          key: const ValueKey('speaking-part23-search'),
                          controller: _searchController,
                          onChanged: _search,
                          decoration: InputDecoration(
                            hintText: 'Tìm chủ đề hoặc câu hỏi',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _searchQuery.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Xóa tìm kiếm',
                                    onPressed: () {
                                      _searchController.clear();
                                      _search('');
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                            hintStyle: textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(AppRadius.input),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 12),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '${displayed.length} chủ đề · $discussionCount câu Part 3',
                          style: textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant),
                        ),
                        const SizedBox(height: 10),
                        if (_progress.state == SpeakingTopicProgressState.error)
                          TextButton.icon(
                            onPressed: _progress.refresh,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Thử lại tiến độ'),
                          ),
                        Expanded(
                          child: displayed.isEmpty
                              ? ListView(
                                  controller: _scrollController,
                                  children: [
                                    Container(
                                      decoration: LearnHub.surface(context),
                                      padding: const EdgeInsets.all(24),
                                      child: Column(
                                        children: [
                                          Icon(Icons.search_off_rounded,
                                              size: 40,
                                              color: colors.onSurfaceVariant),
                                          const SizedBox(height: 10),
                                          Text(
                                            _searchQuery.isEmpty
                                                ? 'Chưa có chủ đề Part 2–3'
                                                : 'Không tìm thấy chủ đề nào cho "$_searchQuery"',
                                            textAlign: TextAlign.center,
                                            style: textTheme.bodyMedium?.copyWith(
                                                color: colors.onSurfaceVariant),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                )
                              : ListView.separated(
                                  key: const ValueKey('speaking-part23-catalog-list'),
                                  controller: _scrollController,
                                  padding: const EdgeInsets.only(
                                      right: 3, bottom: 20),
                                  itemCount: displayed.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 12),
                                  itemBuilder: (_, index) {
                                    final topic = displayed[index];
                                    return _Part23TopicCard(
                                      key: ValueKey('speaking-part23-topic-${topic.id}'),
                                      topic: topic,
                                      completion: _progress.topic(topic.id),
                                      onPractice: () => _openTopic(topic, practice: true),
                                      onView: () => _openTopic(topic, practice: false),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }
}

List<SpeakingQuestion> _discussionQuestions(SpeakingTopic topic) =>
    topic.questions.where((q) => q.part == SpeakingPart.part3).toList();

MaterialPageRoute<void> _practiceRoute(
        SpeakingTopic topic, int index, UserLease launchLease) =>
    MaterialPageRoute<void>(
      settings: activeStudyRouteSettings,
      builder: (_) => SpeakingPracticeScreen(
        topic: topic,
        initialQuestionIndex: index,
        launchLease: launchLease,
      ),
    );

class _Part23Title extends StatelessWidget {
  const _Part23Title({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: text.titleMedium?.copyWith(
            fontWeight: FontWeight.bold, color: colors.onSurface)),
        Text(subtitle, style: text.bodySmall?.copyWith(
            color: colors.onSurfaceVariant)),
      ],
    );
  }
}

class _Part23TopicCard extends StatelessWidget {
  const _Part23TopicCard({
    super.key,
    required this.topic,
    required this.onPractice,
    required this.onView,
    this.completion,
  });
  final SpeakingTopic topic;
  final SpeakingTopicCompletion? completion;
  final VoidCallback onPractice;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final cues = topic.questions
        .where((q) => q.part == SpeakingPart.part2)
        .length;
    final primaryLabelColor = colors.brightness == Brightness.dark
        ? colors.onPrimary
        : Colors.white;
    final primaryBackground = colors.brightness == Brightness.dark
        ? colors.primary
        : LearnHub.ink;
    final practice = ElevatedButton.icon(
      onPressed: cues > 0 ? onPractice : null,
      icon: const Icon(Icons.play_arrow_rounded, size: 18),
      label: Text('Luyện tập',
          style: text.labelLarge?.copyWith(
              color: cues > 0 ? primaryLabelColor : colors.onSurfaceVariant)),
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryBackground,
        foregroundColor: primaryLabelColor,
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
        minimumSize: const Size(0, AppDimensions.touchTarget),
        elevation: 0,
      ),
    );
    final preview = OutlinedButton.icon(
      onPressed: onView,
      icon: const Icon(Icons.article_outlined, size: 18),
      label: const Text('Xem đề'),
      style: OutlinedButton.styleFrom(
        backgroundColor: LearnHub.sky,
        foregroundColor: LearnHub.ink,
        side: const BorderSide(color: LearnHub.ink),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
        minimumSize: const Size(0, AppDimensions.touchTarget),
      ),
    );
    return DecoratedBox(
      decoration: LearnHub.surface(context, radius: AppRadius.card),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onView,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(topic.title,
                        style: text.titleSmall?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w700,
                          height: 1.4,
                        )),
                    const SizedBox(height: 5),
                    Text('Part 2 · $cues Cue Card  /  Part 3 · '
                        '${_discussionQuestions(topic).length} câu',
                        style: text.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SpeakingTopicProgressBars(topic: topic, completion: completion,
                  parts: const [SpeakingPart.part2, SpeakingPart.part3]),
              const SizedBox(height: 10),
              LayoutBuilder(builder: (context, constraints) {
                final largeText = MediaQuery.textScalerOf(context).scale(14) > 17;
                if (constraints.maxWidth < 250 || largeText) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [practice, const SizedBox(height: 8), preview],
                  );
                }
                return Row(children: [
                  Expanded(child: practice),
                  const SizedBox(width: 8),
                  Expanded(child: preview),
                ]);
              }),
            ],
          ),
        ),
      ),
    );
  }
}

typedef _Part23PracticeLaunch = ({int index, UserLease lease});

class _SpeakingPart23Detail extends StatefulWidget {
  const _SpeakingPart23Detail({required this.topic});
  final SpeakingTopic topic;

  @override
  State<_SpeakingPart23Detail> createState() => _SpeakingPart23DetailState();
}

class _SpeakingPart23DetailState extends State<_SpeakingPart23Detail> {
  bool _opening = false;
  final _progress = SpeakingTopicProgressController();

  void _progressChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _progress.addListener(_progressChanged);
    _progress.refresh();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _practiceAt(int index) {
    if (_opening || index < 0 || index >= widget.topic.questions.length) return;
    final launchLease = UserScope.instance.capture();
    _opening = true;
    // The retained catalog owns the next push and awaits its completion.
    // Back still returns directly to that catalog with its search/scroll.
    Navigator.of(context).pop<_Part23PracticeLaunch>(
        (index: index, lease: launchLease));
  }

  Future<void> _copyTopic() async {
    final topic = widget.topic;
    final index = topic.questions
        .indexWhere((question) => question.part == SpeakingPart.part2);
    final buffer = StringBuffer()
      ..writeln('PART 2 CUE CARD & PART 3 DISCUSSION: ${topic.title}')
      ..writeln('Dịch nghĩa: ${topic.titleVi}')
      ..writeln('---------------------------');
    if (index >= 0) {
      final cue = topic.questions[index];
      buffer.writeln(cue.questionText);
      final prompts = cue.cueCardPrompts ?? [];
      if (prompts.isNotEmpty) {
        buffer.writeln('You should say:');
        for (final prompt in prompts) {
          buffer.writeln('  • $prompt');
        }
      }
    }
    final discussion = _discussionQuestions(topic);
    if (discussion.isNotEmpty) {
      buffer.writeln('\nPART 3 DISCUSSION QUESTIONS:');
      for (var i = 0; i < discussion.length; i++) {
        buffer.writeln('Q${i + 1}. ${discussion[i].questionText}');
      }
    }
    try {
      await Clipboard.setData(ClipboardData(text: buffer.toString()));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã sao chép chủ đề Part 2–3')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể sao chép. Vui lòng thử lại.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final topic = widget.topic;
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final cueIndex = topic.questions
        .indexWhere((question) => question.part == SpeakingPart.part2);
    final cue = cueIndex < 0 ? null : topic.questions[cueIndex];
    final discussion = _discussionQuestions(topic);
    final prompts = cue?.cueCardPrompts ?? const <String>[];
    return Scaffold(
      backgroundColor: colors.surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: colors.surface,
        leading: const AppBackButton(),
        title: const _Part23Title(
            title: 'Part 2–3', subtitle: 'Xem toàn bộ câu hỏi'),
        toolbarHeight: 54 + MediaQuery.textScalerOf(context).scale(16),
      ),
      body: ResponsiveContent(
        child: SingleChildScrollView(
          key: const ValueKey('speaking-part23-detail-list'),
          padding: const EdgeInsets.fromLTRB(14, 12, 17, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            if (_progress.state == SpeakingTopicProgressState.error)
              TextButton.icon(
                onPressed: _progress.refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Thử lại tiến độ'),
              ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: LearnHub.surface(context, radius: AppRadius.card),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text('PART 2 · CUE CARD',
                          style: text.labelMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.bold)),
                    ),
                    IconButton(
                      tooltip: 'Sao chép chủ đề',
                      onPressed: _copyTopic,
                      icon: const Icon(Icons.copy_rounded),
                    ),
                  ]),
                  SpeakingTopicProgressBars(topic: topic,
                      completion: _progress.topic(topic.id),
                      parts: const [SpeakingPart.part2]),
                  const SizedBox(height: AppSpace.s8),
                  Text(cue?.questionText ?? topic.title,
                      style: text.titleMedium?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.bold, height: 1.35)),
                  if (prompts.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text('You should say:',
                        style: text.titleSmall?.copyWith(
                            color: colors.onSurface, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 5),
                    for (final prompt in prompts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('• ', style: text.bodyMedium?.copyWith(
                                color: colors.onSurface, fontWeight: FontWeight.bold)),
                            Expanded(child: Text(prompt,
                                style: text.bodyMedium?.copyWith(
                                    color: colors.onSurface, height: 1.4))),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text('PART 3 · ${discussion.length} câu thảo luận',
                style: text.titleSmall?.copyWith(
                    color: colors.onSurface, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            SpeakingTopicProgressBars(topic: topic,
                completion: _progress.topic(topic.id),
                parts: const [SpeakingPart.part3]),
            const SizedBox(height: 8),
            for (var i = 0; i < discussion.length; i++) ...[
              Material(
                color: colors.surface,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  key: ValueKey('speaking-part23-detail-question-${discussion[i].id}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _practiceAt(topic.questions.indexOf(discussion[i])),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text('${i + 1}',
                              key: ValueKey('speaking-part23-question-number-${i + 1}'),
                              style: text.labelMedium?.copyWith(
                                  color: colors.onSurface,
                                  fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(discussion[i].questionText,
                            style: text.bodyMedium?.copyWith(
                                color: colors.onSurface, height: 1.4))),
                        const SizedBox(width: 6),
                        Icon(Icons.chevron_right_rounded,
                            size: 18, color: colors.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
              if (i < discussion.length - 1) const SizedBox(height: 6),
            ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSpace.pageWidth),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: cueIndex >= 0 ? () => _practiceAt(cueIndex) : null,
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(0, AppDimensions.touchTarget),
                      backgroundColor: LearnHub.green,
                      foregroundColor: LearnHub.ink),
                  child: const Text('Luyện tập từ Part 2',
                      textAlign: TextAlign.center),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
