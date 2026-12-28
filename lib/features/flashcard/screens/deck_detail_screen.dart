import '../../../core/widgets/custom_loading.dart';
import '../../../core/storage/user_scope.dart';
import '../../../services/catalog_study_resume.dart';
import '../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../models/edu_word.dart';
import '../../../models/user_deck_progress.dart';
import '../../../services/eduwords_service.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../deck_words.dart';
import '../../learning/widgets/vocabulary_progress_indicator.dart';

class DeckDetailScreen extends StatefulWidget {
  final String deckId;
  final String deckTitle;
  final UserLease? sourceLease;

  const DeckDetailScreen({
    super.key,
    required this.deckId,
    required this.deckTitle,
    this.sourceLease,
  });

  @override
  State<DeckDetailScreen> createState() => _DeckDetailScreenState();
}

class _DeckDetailScreenState extends State<DeckDetailScreen> {
  final EduwordsService _eduwordsService = EduwordsService();
  final FlashcardProgressService _progressService = FlashcardProgressService();
  late final _lease = widget.sourceLease ?? UserScope.instance.capture();
  bool get _current => mounted && _lease.isCurrent;

  bool _isLoading = true;
  bool _loadError = false;
  List<EduWord> _allWords = [];
  UserDeckProgress? _progress;
  List<QuizSession> _quizSessions = [];
  ({int reviewed, int total})? _wordCounts;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _loadDeckData();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  void _scopeChanged() {
    if (mounted && !_lease.isCurrent) {
      setState(() {
        _allWords = [];
        _progress = null;
        _quizSessions = [];
        _wordCounts = null;
      });
    }
  }

  Future<void> _loadDeckData() async {
    if (!_current) return;
    setState(() {
      _isLoading = true;
      _loadError = false;
      _wordCounts = null;
    });
    try {
      final upperKey = widget.deckId.toUpperCase();
      final words = CloudLearningCatalog.enabled
          ? await resolveCatalogStudyDeck(upperKey, _progressService, _lease)
              .timeout(const Duration(seconds: 20))
          : wordsForDeck(
              await _eduwordsService.fetchWordsByLevel()
                  .timeout(const Duration(seconds: 20)),
              upperKey);
      if (!_current) return;
      final progress = await _progressService.getDeckProgress(upperKey);
      final quizSessions = await _progressService.getQuizSessions(upperKey);
      ({int reviewed, int total})? wordCounts;
      final ids = words.map((word) => word.id).toSet();
      if (ids.isNotEmpty) {
        try {
          final stats = await _progressService.getCardStats(upperKey, strict: true);
          // Legacy completion alone has no exact current card identities.
          // Missing review stats in that case are unavailable rather than 0%.
          final legacyOnly = stats.isEmpty &&
              (progress?.isCompleted == true || (progress?.completedCards ?? 0) > 0);
          if (!legacyOnly) {
            wordCounts = (
              reviewed: ids.where((id) => stats[id]?.lastReviewedAt != null).length,
              total: ids.length,
            );
          }
        } catch (_) {
          // The lesson remains available even if saved progress cannot be read.
          // Do not report a fabricated zero or historical 100%.
        }
      }

      if (_current) {
        setState(() {
          _allWords = words;
          _progress = progress;
          _quizSessions = quizSessions;
          _wordCounts = wordCounts;
        });
      }
    } catch (_) {
      if (_current) setState(() => _loadError = true);
    } finally {
      if (_current) setState(() => _isLoading = false);
    }
  }

  void _startReviewAll() {
    if (!_current || _allWords.isEmpty) return;
    final upperKey = widget.deckId.toUpperCase();
    context.push(
      '/flashcard-review',
      extra: {
        'level': upperKey,
        'levelTitle': '${widget.deckTitle} (Ôn lại toàn bộ)',
        'mode': 'review_all',
        'sourceLease': _lease,
        if (!CloudLearningCatalog.enabled) 'customWords': _allWords,
      },
    ).then((_) => _loadDeckData());
  }

  void _startQuiz() {
    if (!_current || _allWords.isEmpty) return;
    final upperKey = widget.deckId.toUpperCase();
    context.push(
      '/deck-quiz',
      extra: {
        'deckId': upperKey,
        'deckTitle': widget.deckTitle,
        'sourceLease': _lease,
      },
    ).then((_) => _loadDeckData());
  }

  @override
  Widget build(BuildContext context) {
    if (!_lease.isCurrent) {
      return const LearningPage(
        title: 'Bộ thẻ học tập',
        showBackButton: true,
        children: [
          LearningStatePanel(
            kind: LearningStateKind.error,
            title: 'Tài khoản đã thay đổi',
            message: 'Hãy quay lại và mở bộ thẻ lần nữa.',
          ),
        ],
      );
    }
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0,
        leading: const AppBackButton(),
        title: Text(
          widget.deckTitle,
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                color: AppColors.of(context).onSurface,
                fontWeight: FontWeight.bold,
              ),
        ),
        centerTitle: false,
        actions: [
          IconButton(
            icon: Icon(Icons.refresh,
                color: AppColors.of(context).onSurfaceVariant),
            onPressed: _loadDeckData,
          ),
        ],
      ),
      body: ResponsiveContent(
          child: _isLoading
              ? const Center(child: CustomLoading())
              : _loadError
                  ? LearningStatePanel(
                      kind: LearningStateKind.error,
                      onRetry: () {
                        CloudLearningCatalog.instance.clearCache();
                        _loadDeckData();
                      })
                  : _allWords.isEmpty
                      ? const LearningStatePanel(kind: LearningStateKind.empty)
                      : SafeArea(
                          child: SingleChildScrollView(
                            padding: EdgeInsets.all(AppSpace.pagePadding(
                                MediaQuery.sizeOf(context).width)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // 1. Quick Stats Grid
                                _buildStatsRow(),
                                const SizedBox(height: 22),

                                // 3. Title Section
                                Text(
                                  'LỰA CHỌN ÔN TẬP & LUYỆN TẬP',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium!
                                      .copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.of(context)
                                            .onSurfaceVariant,
                                        letterSpacing: 0.8,
                                      ),
                                ),
                                const SizedBox(height: AppSpace.s12),

                                // Thẻ 1: Ôn lại toàn bộ
                                _buildActionCard(
                                  icon: Icons.sync_rounded,
                                  iconColor: AppColors.of(context).primary,
                                  badgeTag: 'Tất cả thẻ',
                                  badgeColor:
                                      AppColors.of(context).primaryContainer,
                                  badgeTextColor: AppColors.of(context).primary,
                                  title: 'Ôn lại toàn bộ',
                                  subtitle:
                                      'Ôn lại tất cả ${_allWords.length} thẻ từ đầu, không đặt lại lịch sử đã học.',
                                  extraInfo:
                                      '${_allWords.length} thẻ flashcard',
                                  onTap: _startReviewAll,
                                ),
                                const SizedBox(height: AppSpace.s12),

                                // Thẻ 2: Làm bài kiểm tra
                                _buildActionCard(
                                  icon: Icons.quiz_outlined,
                                  iconColor: const Color(0xFF0D9488),
                                  badgeTag: 'Trắc nghiệm',
                                  badgeColor: const Color(0xFFCCFBF1),
                                  badgeTextColor: const Color(0xFF0F766E),
                                  title: 'Làm bài kiểm tra',
                                  subtitle:
                                      'Thử thách trí nhớ với 10-20 câu hỏi trắc nghiệm nhanh, chấm điểm và đánh giá mức độ ghi nhớ.',
                                  extraInfo: _quizSessions.isNotEmpty
                                      ? 'Điểm cao nhất: ${_quizSessions.map((e) => e.score).reduce((a, b) => a > b ? a : b).toInt()}/100'
                                      : 'Chưa có bài kiểm tra nào',
                                  onTap: _startQuiz,
                                ),
                                const SizedBox(height: AppSpace.s16),
                              ],
                            ),
                          ),
                        )),
    );
  }

  // Quick stats row
  Widget _buildStatsRow() {
    final totalCards = _allWords.length;
    final reviewCount = _progress?.reviewCount ?? 0;
    final lastScore = _quizSessions.isNotEmpty
        ? '${_quizSessions.first.score.toInt()}%'
        : '--';

    final counts = _wordCounts;
    // Never round an unfinished deck up to 100%.
    final percent = counts == null
        ? '—'
        : '${100 * counts.reviewed ~/ counts.total}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LearningGrid(
          compact: true,
          children: [
            _buildMiniStat(
              title: 'Tổng số thẻ',
              value: '$totalCards',
              icon: Icons.layers_outlined,
              iconColor: AppColors.of(context).primary,
            ),
            _buildMiniStat(
              title: 'Tiến độ',
              value: percent,
              icon: Icons.verified_outlined,
              iconColor: LearningArea.vocabulary.foregroundFor(context),
            ),
            _buildMiniStat(
              title: 'Lần ôn tập',
              value: '$reviewCount lần',
              icon: Icons.repeat_rounded,
              iconColor: LearningArea.listening.foregroundFor(context),
            ),
            _buildMiniStat(
              title: 'Điểm test',
              value: lastScore,
              icon: Icons.analytics_outlined,
              iconColor: LearningArea.grammar.foregroundFor(context),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s12),
        if (counts == null)
          const Text('Chưa xác định tiến độ')
        else ...[
          Text('${counts.reviewed}/${counts.total} từ đã học'),
          const SizedBox(height: AppSpace.s4),
          VocabularyProgressIndicator(
            reviewed: counts.reviewed,
            total: counts.total,
            label: widget.deckTitle,
          ),
        ],
      ],
    );
  }

  Widget _buildMiniStat({
    required String title,
    required String value,
    required IconData icon,
    required Color iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
      ),
      child: Column(
        children: [
          Icon(icon, size: AppDimensions.iconSmall, color: iconColor),
          const SizedBox(height: 6),
          Text(
            value,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
                  color: AppColors.of(context).onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }

  // 3. Action Card Builder (Direct Click)
  Widget _buildActionCard({
    required IconData icon,
    required Color iconColor,
    required String badgeTag,
    required Color badgeColor,
    required Color badgeTextColor,
    required String title,
    required String subtitle,
    required String extraInfo,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.of(context).surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
              color: AppColors.of(context).outlineVariant,
              width: 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Icon in box
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
                child: Icon(icon,
                    color: iconColor, size: AppDimensions.iconMedium),
              ),
              const SizedBox(width: 14),

              // Content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Allow the badge to wrap below the title when narrow.
                    Wrap(
                      spacing: AppSpace.s8,
                      runSpacing: AppSpace.s4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium!
                              .copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.of(context).onSurface,
                              ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: badgeColor,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            badgeTag,
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: badgeTextColor,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                            color: AppColors.of(context).onSurfaceVariant,
                            height: 1.35,
                          ),
                    ),
                    const SizedBox(height: AppSpace.s8),
                    Wrap(
                      runSpacing: AppSpace.s8,
                      children: [
                        Icon(Icons.info_outline,
                            size: AppDimensions.iconExtraSmall,
                            color: AppColors.of(context).onSurfaceVariant),
                        const SizedBox(width: AppSpace.s4),
                        Text(
                          extraInfo,
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium!
                              .copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.of(context).onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s12),

              // Forward Arrow Button
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.backgroundOf(context),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  border: Border.all(
                      color: AppColors.of(context).outline, width: 1.5),
                ),
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: AppDimensions.iconExtraSmall,
                  color: AppColors.of(context).onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
