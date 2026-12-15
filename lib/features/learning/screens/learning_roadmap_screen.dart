import '../../../shared/responsive/responsive_builder.dart';
import '../widgets/learning_overview.dart';
import '../widgets/vocabulary_catalog_browser.dart';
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
import '../widgets/content_sources_button.dart';
import '../../../shared/widgets/app_back_button.dart';

class LearningRoadmapScreen extends StatefulWidget {
  const LearningRoadmapScreen(
      {super.key, this.initialTab, this.showOverview = false});

  final String? initialTab;
  final bool showOverview;

  @override
  State<LearningRoadmapScreen> createState() => _LearningRoadmapScreenState();
}

class _LearningRoadmapScreenState extends State<LearningRoadmapScreen> {
  bool get _isCefr => widget.initialTab == 'cefr';
  Future<Map<String, List<EduWord>>>? _wordsByLevel;
  Future<List<dynamic>>? _ieltsTopics;
  Future<List<Map<String, dynamic>>>? _cefrTopics;
  bool _openingLevel = false;

  @override
  void initState() {
    super.initState();
    if (!widget.showOverview && !CloudLearningCatalog.enabled) _loadCatalog();
  }

  void _loadCatalog() {
    if (_isCefr) {
      if (CloudLearningCatalog.enabled) {
        _cefrTopics ??= CloudLearningCatalog.instance
            .expandedCefrPreview()
            .timeout(const Duration(seconds: 90));
      } else {
        _wordsByLevel ??= EduwordsService()
            .fetchWordsByLevel()
            .timeout(const Duration(seconds: 20));
      }
    } else if (widget.initialTab != 'grammar') {
      _ieltsTopics ??= CloudLearningCatalog.enabled
          ? CloudLearningCatalog.instance
              .expandedTopicPreview()
              .timeout(const Duration(seconds: 90))
          : rootBundle
              .loadString('assets/data/ielts_open_topics.json')
              .then((data) => jsonDecode(data) as List<dynamic>);
    }
  }

  @override
  void didUpdateWidget(covariant LearningRoadmapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.showOverview && !CloudLearningCatalog.enabled) _loadCatalog();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.showOverview) return const LearningOverview();
    if (widget.initialTab == 'grammar') return const CourseListScreen();
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        leading: AppBackButton(
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/learning')),
        title: Text(_isCefr ? 'Từ vựng · CEFR' : 'Từ vựng · IELTS'),
      ),
      body: ResponsiveContent(
          child: SafeArea(
        child: CloudLearningCatalog.enabled
            ? VocabularyCatalogBrowser(key: ValueKey(_isCefr), cefr: _isCefr)
            : _isCefr
                ? _buildCefr()
                : _buildIelts(),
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
            if (CloudLearningCatalog.enabled) ...[
              const Text('Chờ duyệt nội dung · Xem trước 19 chủ đề'),
              const SizedBox(height: AppSpace.s8),
            ],
            const ContentSourcesButton(),
            const SizedBox(height: AppSpace.s16),
            for (final raw in topics) ...[
              Builder(builder: (context) {
                final topic = raw as Map<String, dynamic>;
                final words = topic['words'] as List<dynamic>;
                return _buildItem(
                  title: topic['title'] as String,
                  subtitle: [
                    if (topic['subtitle'] is String &&
                        (topic['subtitle'] as String).trim().isNotEmpty)
                      topic['subtitle'] as String,
                    '${words.length} từ',
                  ].join(' · '),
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
    if (CloudLearningCatalog.enabled) return _buildExpandedCefr();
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

  Widget _buildExpandedCefr() => FutureBuilder<List<Map<String, dynamic>>>(
        future: _cefrTopics,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return _catalogError('Không thể tải bộ từ vựng CEFR.');
          }
          final topics = snapshot.data!;
          return ListView(
            padding: EdgeInsets.all(
                AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
            children: [
              _buildIntro('CEFR', 'Từ vựng theo trình độ A1–B2',
                  Icons.auto_stories_outlined, AppTheme.tintPurpleBg),
              const Text('Chờ duyệt nội dung · Xem trước bộ CEFR mới'),
              const Text('CEFR-J Wordlist v1.6 · Yukio Tono / TUFS'),
              const ContentSourcesButton(wordAtlas: false),
              const SizedBox(height: AppSpace.s16),
              for (final topic in topics) ...[
                _buildItem(
                  title: topic['title'] as String,
                  subtitle: '${(topic['words'] as List).length} từ',
                  icon: Icons.style_outlined,
                  color: AppTheme.tintPurpleBg,
                  iconColor: AppTheme.tintPurpleText,
                  onTap: () => context.push('/ielts-topic', extra: topic),
                ),
                const SizedBox(height: AppSpace.s8),
              ],
            ],
          );
        },
      );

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
                  _cefrTopics = null;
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
                        color: AppColors.of(context).onSurface)),
                const SizedBox(height: AppSpace.s4),
                Text(subtitle,
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant)),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Icon(icon, size: 40, color: AppColors.of(context).primary),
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
      color: AppColors.of(context).surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: AppColors.of(context).outlineVariant)),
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
                            color: AppColors.of(context).onSurface)),
                    const SizedBox(height: AppSpace.s4),
                    Text(subtitle,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            color: AppColors.of(context).onSurfaceVariant)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: AppColors.of(context).onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
