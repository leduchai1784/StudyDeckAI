import '../../../shared/responsive/responsive_builder.dart';
import '../widgets/learning_overview.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../models/edu_word.dart';
import '../../../models/user_deck_progress.dart';
import '../../../services/eduwords_service.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/flashcard_progress_service.dart';
import 'course_list_screen.dart';

class LearningRoadmapScreen extends StatefulWidget {
  const LearningRoadmapScreen(
      {super.key, this.initialTab, this.showOverview = false});

  final String? initialTab;
  final bool showOverview;

  @override
  State<LearningRoadmapScreen> createState() => _LearningRoadmapScreenState();
}

class _LearningRoadmapScreenState extends State<LearningRoadmapScreen> {
  late int _selectedTab;
  late bool _grammarVisited;
  Future<Map<String, List<EduWord>>>? _wordsByLevel;
  Future<List<dynamic>>? _ieltsTopics;
  bool _openingLevel = false;

  int _tabIndex(String? tab) => switch (tab) {
        'cefr' => 1,
        'grammar' => 2,
        _ => 0,
      };

  @override
  void initState() {
    super.initState();
    _selectedTab = _tabIndex(widget.initialTab);
    _grammarVisited = _selectedTab == 2;
    if (!widget.showOverview) _loadCatalog();
  }

  void _loadCatalog() {
    _wordsByLevel ??= EduwordsService().fetchWordsByLevel();
    _ieltsTopics ??= CloudLearningCatalog.enabled
        ? CloudLearningCatalog.instance.ieltsTopics()
        : rootBundle
            .loadString('assets/data/ielts_open_topics.json')
            .then((data) => jsonDecode(data) as List<dynamic>);
  }

  @override
  void didUpdateWidget(covariant LearningRoadmapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.showOverview) _loadCatalog();
    if (oldWidget.initialTab != widget.initialTab) {
      _selectedTab = _tabIndex(widget.initialTab);
      if (_selectedTab == 2) _grammarVisited = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.showOverview) return const LearningOverview();
    return Scaffold(
      backgroundColor: AppTheme.brandBackground,
      appBar: AppBar(title: const Text('Lộ trình của bạn')),
      body: ResponsiveContent(
          child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('IELTS')),
                    ButtonSegment(value: 1, label: Text('CEFR')),
                    ButtonSegment(
                        value: 2,
                        label: Text(
                          'Ngữ pháp',
                        )),
                  ],
                  selected: {_selectedTab},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) {
                    final index = selection.first;
                    setState(() {
                      _selectedTab = index;
                      if (index == 2) _grammarVisited = true;
                    });
                    final tab = ['ielts', 'cefr', 'grammar'][index];
                    context.go('/learning?tab=$tab');
                  },
                  style: SegmentedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    selectedBackgroundColor: AppTheme.chipIndigoBg,
                    selectedForegroundColor: AppTheme.brandPrimary,
                    foregroundColor: AppTheme.brandTextSecondary,
                    side: const BorderSide(color: AppTheme.brandBorder),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.small)),
                  ),
                ),
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _selectedTab,
                children: [
                  TickerMode(enabled: _selectedTab == 0, child: _buildIelts()),
                  TickerMode(enabled: _selectedTab == 1, child: _buildCefr()),
                  if (_grammarVisited)
                    TickerMode(
                      enabled: _selectedTab == 2,
                      child: CourseListScreen(
                          showAppBar: false, active: _selectedTab == 2),
                    )
                  else
                    const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
      )),
    );
  }

  Widget _buildIelts() {
    return FutureBuilder<List<dynamic>>(
      future: _ieltsTopics,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return _catalogError('Không thể tải các chủ đề IELTS.');
        }
        final topics = snapshot.data!;
        return ListView(
          padding: EdgeInsets.all(
              AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
          children: [
            _buildIntro('Từ vựng IELTS', '${topics.length} chủ đề',
                Icons.school_outlined, AppTheme.tintIndigoBg),
            if (CloudLearningCatalog.enabled)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                    'Kho demo do chủ dự án cung cấp. Word Atlas: đã chọn nghĩa/ví dụ và thêm bản dịch AI; bản dịch đang chờ rà soát.\nWord Atlas contributors — CC BY 4.0\nhttps://github.com/designfuchen/word-atlas\nhttps://creativecommons.org/licenses/by/4.0/'),
              ),
            const SizedBox(height: AppSpace.s16),
            for (final raw in topics) ...[
              Builder(builder: (context) {
                final topic = raw as Map<String, dynamic>;
                final words = topic['words'] as List<dynamic>;
                return _buildItem(
                  title: topic['title'] as String,
                  subtitle: '${topic['subtitle']} · ${words.length} từ',
                  icon: Icons.menu_book_outlined,
                  color: AppTheme.tintIndigoBg,
                  iconColor: AppTheme.tintIndigoText,
                  onTap: () => context.push('/ielts-topic', extra: topic),
                );
              }),
              const SizedBox(height: AppSpace.s8),
            ],
          ],
        );
      },
    );
  }

  Widget _buildCefr() {
    const levels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
    return FutureBuilder<Map<String, List<EduWord>>>(
      future: _wordsByLevel,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return _catalogError('Không thể tải bộ từ vựng.');
        }
        final groups = snapshot.data!;
        return ListView(
          padding: EdgeInsets.all(
              AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
          children: [
            _buildIntro('CEFR', 'Từ vựng theo trình độ A1–C2',
                Icons.auto_stories_outlined, AppTheme.tintPurpleBg),
            const SizedBox(height: AppSpace.s16),
            for (final level in levels) ...[
              _buildItem(
                title: 'Từ vựng $level',
                subtitle: '${groups[level]?.length ?? 0} từ',
                icon: Icons.style_outlined,
                color: AppTheme.tintPurpleBg,
                iconColor: AppTheme.tintPurpleText,
                onTap: () => _openLevel(level),
              ),
              const SizedBox(height: AppSpace.s8),
            ],
          ],
        );
      },
    );
  }

  Future<void> _openLevel(String level) async {
    if (_openingLevel) return;
    _openingLevel = true;
    try {
      final progress = await FlashcardProgressService().getDeckProgress(level);
      if (!mounted) return;
      if (progress?.isCompleted == true) {
        await context.push('/deck-detail', extra: {
          'deckId': level,
          'deckTitle': 'Từ vựng $level',
        });
      } else {
        await context.push('/flashcard-review', extra: {
          'level': level,
          'levelTitle': 'Từ vựng $level',
          'mode': 'study',
          'startIndex': progress?.status == DeckStatus.inProgress
              ? progress!.lastStudiedIndex
              : 0,
        });
      }
    } finally {
      _openingLevel = false;
    }
  }

  Widget _catalogError(String message) => Center(
          child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message),
          const SizedBox(height: 12),
          TextButton(
              onPressed: () {
                CloudLearningCatalog.instance.clearCache();
                setState(() {
                  _wordsByLevel = null;
                  _ieltsTopics = null;
                  _loadCatalog();
                });
              },
              child: const Text('Thử lại'))
        ],
      ));

  Widget _buildIntro(
      String title, String subtitle, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: color, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: Theme.of(context).textTheme.titleLarge!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.brandTextPrimary)),
                const SizedBox(height: AppSpace.s4),
                Text(subtitle,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium!
                        .copyWith(color: AppTheme.brandTextSecondary)),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Icon(icon, size: 40, color: AppTheme.brandPrimary),
        ],
      ),
    );
  }

  Widget _buildItem(
      {required String title,
      required String subtitle,
      required IconData icon,
      required Color color,
      required Color iconColor,
      required VoidCallback onTap}) {
    return Material(
      color: AppTheme.brandSurface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: const BorderSide(color: AppTheme.brandBorder)),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(AppRadius.small)),
                child: Icon(icon, color: iconColor),
              ),
              const SizedBox(width: AppSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.brandTextPrimary)),
                    const SizedBox(height: AppSpace.s4),
                    Text(subtitle,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall!
                            .copyWith(color: AppTheme.brandTextSecondary)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppTheme.brandTextMuted),
            ],
          ),
        ),
      ),
    );
  }
}
