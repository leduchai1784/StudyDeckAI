import 'dart:async';

import '../../../app/routes/study_time_tracking.dart';
import '../../../core/storage/user_scope.dart';
import '../../../core/widgets/custom_loading.dart';
import '../../../shared/responsive/responsive_builder.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../models/edu_word.dart';
import '../../../models/user_deck_progress.dart';
import '../../../services/eduwords_service.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../services/tts_service.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../deck_words.dart';

class DeckQuizScreen extends StatefulWidget {
  final String deckId;
  final String deckTitle;

  const DeckQuizScreen({
    super.key,
    required this.deckId,
    required this.deckTitle,
  });

  @override
  State<DeckQuizScreen> createState() => _DeckQuizScreenState();
}

class _QuizQuestion {
  final EduWord word;
  final List<String> options;
  final int correctIndex;

  _QuizQuestion({
    required this.word,
    required this.options,
    required this.correctIndex,
  });
}

class _DeckQuizScreenState extends State<DeckQuizScreen> {
  final EduwordsService _eduwordsService = EduwordsService();
  final FlashcardProgressService _progressService = FlashcardProgressService();
  final TtsService _ttsService = TtsService();
  final UserLease _lease = UserScope.instance.capture();
  bool get _current => mounted && _lease.isCurrent;

  bool _isLoading = true;
  bool _loadError = false;
  List<_QuizQuestion> _questions = [];

  int _currentIndex = 0;
  int? _selectedAnswerIndex;
  bool _hasAnswered = false;
  int _correctAnswers = 0;
  bool _isQuizFinished = false;
  bool _savingResult = false;
  Timer? _autoAdvance;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _ttsService.init();
    _generateQuiz();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_scopeChanged);
    _autoAdvance?.cancel();
    _ttsService.stop();
    super.dispose();
  }

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    _autoAdvance?.cancel();
    _ttsService.stop();
    setState(() {});
  }

  Future<void> _generateQuiz() async {
    if (!_current || _savingResult) return;
    _autoAdvance?.cancel();
    setState(() {
      _isLoading = true;
      _loadError = false;
    });
    try {
      final upperKey = widget.deckId.toUpperCase();
      final grouped = await _eduwordsService
          .fetchWordsByLevel()
          .timeout(const Duration(seconds: 20));
      if (!_current) return;
      final words = wordsForDeck(grouped, upperKey);

      if (words.isEmpty) {
        if (_current) {
          setState(() {
            _isLoading = false;
            _questions = [];
          });
        }
        return;
      }

      // Collect distractors pool
      final List<String> allMeanings = [];
      for (final w in words) {
        if (w.viword.isNotEmpty) {
          allMeanings.add(w.viword);
        }
      }
      // Also include other levels as distractors if deck has few words
      if (allMeanings.length < 4) {
        grouped.forEach((_, list) {
          for (final w in list) {
            if (w.viword.isNotEmpty && !allMeanings.contains(w.viword)) {
              allMeanings.add(w.viword);
            }
          }
        });
      }

      final rng = Random();
      final shuffledWords = List<EduWord>.from(words)..shuffle(rng);
      final quizCards =
          shuffledWords.take(min(15, shuffledWords.length)).toList();

      final List<_QuizQuestion> questions = [];
      for (final card in quizCards) {
        final correctAnswer = card.viword;
        final Set<String> distractorSet = {correctAnswer};

        final otherMeanings =
            allMeanings.where((m) => m != correctAnswer).toList()..shuffle(rng);
        for (final m in otherMeanings) {
          distractorSet.add(m);
          if (distractorSet.length == 4) break;
        }

        final optionsList = distractorSet.toList()..shuffle(rng);
        final correctIdx = optionsList.indexOf(correctAnswer);

        questions.add(_QuizQuestion(
          word: card,
          options: optionsList,
          correctIndex: correctIdx,
        ));
      }

      if (_current) {
        setState(() {
          _questions = questions;
          _currentIndex = 0;
          _selectedAnswerIndex = null;
          _hasAnswered = false;
          _correctAnswers = 0;
          _isQuizFinished = false;
          _isLoading = false;
        });

        _playCurrentWordAudio();
      }
    } catch (_) {
      if (_current) setState(() => _loadError = true);
    } finally {
      if (_current) setState(() => _isLoading = false);
    }
  }

  void _playCurrentWordAudio() {
    if (_current && _questions.isNotEmpty && _currentIndex < _questions.length) {
      _ttsService.speak(_questions[_currentIndex].word.title);
    }
  }

  void _selectAnswer(int displayedIndex, int optionIndex) {
    if (!_current || _currentIndex != displayedIndex ||
        _hasAnswered || _isQuizFinished || _isLoading || _loadError) {
      return;
    }

    final question = _questions[_currentIndex];
    final isCorrect = optionIndex == question.correctIndex;

    setState(() {
      _selectedAnswerIndex = optionIndex;
      _hasAnswered = true;
      if (isCorrect) {
        _correctAnswers++;
      }
    });

    // Update card learning stat
    _progressService.updateCardAnswer(
      widget.deckId,
      question.word.id,
      isCorrect,
    );

    _autoAdvance?.cancel();
    _autoAdvance = Timer(const Duration(milliseconds: 1400), () {
      if (_current) _goToNextQuestion(displayedIndex);
    });
  }

  void _goToNextQuestion(int displayedIndex) {
    if (!_current || _currentIndex != displayedIndex ||
        _isLoading || _loadError || !_hasAnswered ||
        _isQuizFinished ||
        _savingResult) {
      return;
    }
    _autoAdvance?.cancel();
    if (_currentIndex + 1 < _questions.length) {
      setState(() {
        _currentIndex++;
        _selectedAnswerIndex = null;
        _hasAnswered = false;
      });
      _playCurrentWordAudio();
    } else {
      _finishQuiz();
    }
  }

  Future<void> _finishQuiz() async {
    if (!_current || _savingResult || _isQuizFinished) return;
    setState(() => _savingResult = true);
    final total = _questions.length;
    final double score = total > 0 ? (_correctAnswers / total) * 100 : 0.0;

    final session = QuizSession(
      id: 'quiz_${DateTime.now().millisecondsSinceEpoch}',
      deckId: widget.deckId,
      totalQuestions: total,
      correctAnswers: _correctAnswers,
      score: score,
      completedAt: DateTime.now(),
    );

    try {
      await _progressService.recordQuizResult(session);
      if (_current) setState(() => _isQuizFinished = true);
    } catch (_) {
      if (mounted && _lease.isCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa lưu được kết quả. Vui lòng thử lại.'),
        ));
      }
    } finally {
      if (_current) setState(() => _savingResult = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // The route itself can contain a loader, a retry, no questions or a
    // score-only summary. None are actual quiz practice.
    return StudyTimeRoutePhase(
      active: _lease.isCurrent && !_isLoading && !_loadError &&
          !_savingResult && !_isQuizFinished && _questions.isNotEmpty,
      child: _buildQuizPage(context),
    );
  }

  Widget _buildQuizPage(BuildContext context) {
    if (!_lease.isCurrent) {
      return const LearningPage(
        title: 'Kiểm tra từ vựng',
        showBackButton: true,
        children: [
          LearningStatePanel(
            kind: LearningStateKind.error,
            title: 'Tài khoản đã thay đổi',
            message: 'Hãy quay lại và mở bài kiểm tra lần nữa.',
          ),
        ],
      );
    }
    if (_loadError) {
      return LearningPage(
          title: widget.deckTitle,
          showBackButton: true,
          children: [
            LearningStatePanel(
                kind: LearningStateKind.error,
                onRetry: () {
                  CloudLearningCatalog.instance.clearCache();
                  _generateQuiz();
                }),
          ]);
    }
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close, color: AppColors.of(context).onSurface),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Kiểm tra: ${widget.deckTitle}',
          style: Theme.of(context).textTheme.titleMedium!.copyWith(
                color: AppColors.of(context).onSurface,
                fontWeight: FontWeight.bold,
              ),
        ),
        centerTitle: false,
      ),
      body: ResponsiveContent(
          child: _isLoading
              ? const Center(child: CustomLoading())
              : _questions.isEmpty
                  ? const Center(
                      child: Text('Không đủ từ vựng để tạo bài kiểm tra.'))
                  : _isQuizFinished
                      ? _buildQuizResultView()
                      : _buildQuizActiveView()),
    );
  }

  // Active Quiz View
  Widget _buildQuizActiveView() {
    final currentQ = _questions[_currentIndex];
    final displayedIndex = _currentIndex;
    final progressVal = (displayedIndex + 1) / _questions.length;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Progress Bar
            Wrap(
              runSpacing: AppSpace.s8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  'Câu ${_currentIndex + 1} / ${_questions.length}',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
                ),
                Text(
                  'Đúng: $_correctAnswers',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: LearningArea.vocabulary.foregroundFor(context),
                      ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: progressVal,
                minHeight: 6,
                backgroundColor: AppColors.of(context).outlineVariant,
                valueColor: AlwaysStoppedAnimation<Color>(
                    AppColors.of(context).primary),
              ),
            ),
            const SizedBox(height: AppSpace.s24),

            // Question Word Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
              decoration: BoxDecoration(
                color: AppColors.of(context).surface,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(
                    color: AppColors.of(context).outline, width: 1.5),
              ),
              child: Column(
                children: [
                  Text(
                    currentQ.word.title,
                    style: Theme.of(context).textTheme.headlineLarge!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).onSurface,
                          letterSpacing: -0.5,
                        ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  if (currentQ.word.transcription.isNotEmpty)
                    Text(
                      currentQ.word.transcription,
                      style: AppTheme.ipaStyle(context: context, fontSize: 16),
                    ),
                  const SizedBox(height: AppSpace.s12),
                  InkWell(
                    onTap: () {
                      if (_current) _ttsService.speak(currentQ.word.title);
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                      ),
                      child: Wrap(
                        runSpacing: AppSpace.s8,
                        children: [
                          Icon(Icons.volume_up_rounded,
                              color: AppColors.of(context).primary,
                              size: AppDimensions.iconSmall),
                          const SizedBox(width: 6),
                          Text(
                            'Phát âm',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  color: AppColors.of(context).primary,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.s24),

            Text(
              'CHỌN NGHĨA TIẾNG VIỆT ĐÚNG',
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurfaceVariant,
                    letterSpacing: 0.6,
                  ),
            ),
            const SizedBox(height: 10),

            // Options List
            Expanded(
              child: ListView.separated(
                itemCount: currentQ.options.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final optionText = currentQ.options[index];
                  final isSelected = _selectedAnswerIndex == index;
                  final isCorrect = index == currentQ.correctIndex;

                  final scheme = AppColors.of(context);
                  Color bgColor = scheme.surface;
                  Color borderColor = scheme.outline;
                  Color textColor = scheme.onSurface;
                  Widget? trailingIcon;

                  if (_hasAnswered) {
                    if (isCorrect) {
                      bgColor = LearningArea.vocabulary.backgroundFor(context);
                      textColor = LearningArea.vocabulary.foregroundFor(context);
                      borderColor = textColor;
                      trailingIcon = Icon(Icons.check_circle,
                          color: textColor,
                          size: AppDimensions.iconSmall);
                    } else if (isSelected) {
                      bgColor = scheme.errorContainer;
                      borderColor = scheme.error;
                      textColor = scheme.onErrorContainer;
                      trailingIcon = Icon(Icons.cancel,
                          color: textColor,
                          size: AppDimensions.iconSmall);
                    }
                  } else if (isSelected) {
                    bgColor = scheme.primaryContainer;
                    borderColor = scheme.primary;
                    textColor = scheme.onPrimaryContainer;
                  }

                  return InkWell(
                    onTap: () => _selectAnswer(displayedIndex, index),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(
                          color: borderColor,
                          width: isSelected || (_hasAnswered && isCorrect)
                              ? 1.6
                              : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: isSelected && !_hasAnswered
                                  ? scheme.primary
                                  : _hasAnswered ? bgColor : scheme.surfaceContainerHighest,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.small),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              String.fromCharCode(65 + index), // A, B, C, D
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: isSelected && !_hasAnswered
                                        ? scheme.onPrimary
                                        : _hasAnswered ? textColor : scheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              optionText,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyLarge!
                                  .copyWith(
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                    color: textColor,
                                  ),
                            ),
                          ),
                          if (trailingIcon != null) trailingIcon,
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            if (_hasAnswered)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _savingResult
                      ? null
                      : () => _goToNextQuestion(displayedIndex),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.of(context).primary,
                    foregroundColor: AppColors.of(context).onPrimary,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button)),
                  ),
                  child: Text(
                    _currentIndex + 1 < _questions.length
                        ? 'Câu tiếp theo'
                        : 'Xem kết quả kiểm tra',
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: _savingResult
                              ? AppColors.of(context).onSurfaceVariant
                              : AppColors.of(context).onPrimary,
                        ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Quiz Result View
  Widget _buildQuizResultView() {
    final total = _questions.length;
    final double score = total > 0 ? (_correctAnswers / total) * 100 : 0.0;
    final isPass = score >= 70;

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(
              AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color:
                      isPass ? LearningArea.vocabulary.backgroundFor(context)
                           : LearningArea.grammar.backgroundFor(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isPass
                      ? Icons.emoji_events_rounded
                      : Icons.psychology_outlined,
                  color:
                      isPass ? LearningArea.vocabulary.foregroundFor(context)
                           : LearningArea.grammar.foregroundFor(context),
                  size: 40,
                ),
              ),
              const SizedBox(height: 18),

              Text(
                isPass ? 'Xuất sắc! 🎉' : 'Hoàn thành bài kiểm tra! 💪',
                style: Theme.of(context).textTheme.headlineSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                isPass
                    ? 'Bạn đã ghi nhớ rất tốt từ vựng của bộ thẻ này.'
                    : 'Hãy ôn tập thêm các từ chưa nhớ để củng cố trí nhớ nhé.',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant),
              ),
              const SizedBox(height: AppSpace.s24),

              // Score Card
              Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
                decoration: BoxDecoration(
                  color: AppColors.of(context).surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(
                      color: AppColors.of(context).outline, width: 1.5),
                ),
                child: Wrap(
                  runSpacing: AppSpace.s8,
                  alignment: WrapAlignment.spaceAround,
                  children: [
                    Column(
                      children: [
                        Text(
                          '${score.toInt()}',
                          style: Theme.of(context)
                              .textTheme
                              .headlineLarge!
                              .copyWith(
                                fontWeight: FontWeight.bold,
                                color: isPass
                                    ? LearningArea.vocabulary.foregroundFor(context)
                                    : LearningArea.grammar.foregroundFor(context),
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text('Điểm số / 100',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall!
                                .copyWith(
                                    color: AppColors.of(context)
                                        .onSurfaceVariant)),
                      ],
                    ),
                    Container(
                        height: 36,
                        width: 1,
                        color: AppColors.of(context).outlineVariant),
                    Column(
                      children: [
                        Text(
                          '$_correctAnswers / $total',
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium!
                              .copyWith(
                                fontWeight: FontWeight.bold,
                                color: LearningArea.vocabulary.foregroundFor(context),
                               ),
                        ),
                        const SizedBox(height: 2),
                        Text('Câu đúng',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall!
                                .copyWith(
                                    color: AppColors.of(context)
                                        .onSurfaceVariant)),
                      ],
                    ),
                    Container(
                        height: 36,
                        width: 1,
                        color: AppColors.of(context).outlineVariant),
                    Column(
                      children: [
                        Text(
                          '${total - _correctAnswers}',
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium!
                              .copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.of(context).error,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text('Câu sai',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall!
                                .copyWith(
                                    color: AppColors.of(context)
                                        .onSurfaceVariant)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),

              // 2 Action Buttons
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _generateQuiz,
                  icon: Icon(Icons.refresh_rounded,
                      size: AppDimensions.iconSmall,
                      color: AppColors.of(context).onPrimary),
                  label: Text(
                    'Làm lại bài kiểm tra',
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onPrimary),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.of(context).primary,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button)),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.s12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => context.pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side:
                        BorderSide(color: AppColors.of(context).outlineVariant),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button)),
                  ),
                  child: const Text('Quay về bộ thẻ'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
