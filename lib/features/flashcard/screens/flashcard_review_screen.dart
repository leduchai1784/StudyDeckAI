import '../../../app/routes/study_time_tracking.dart';
import '../../../core/widgets/custom_loading.dart';
import '../../../shared/responsive/responsive_builder.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../app/theme.dart';
import '../../../models/edu_word.dart';
import '../../../services/eduwords_service.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../services/smart_review_queue.dart';
import '../../../services/catalog_study_resume.dart';
import '../../../services/vocabulary_practice_source.dart';
import '../../learning/topic_flashcard_entry.dart';
import '../../../services/tts_service.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/foundation_buttons.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../../../shared/widgets/material_progress_widgets.dart';
import '../../../core/storage/user_scope.dart';
import '../deck_words.dart';
import 'cefr_vocabulary_practice_screen.dart';
import '../models/cefr_round_evidence.dart';
import 'ielts_vocabulary_practice_screen.dart';
import '../widgets/flashcard_study_card.dart';
import '../widgets/cefr_exercise_controls.dart';
import '../widgets/flashcard_mode_bottom_bar.dart';
import '../widgets/flashcard_study_modes_modal.dart';
import '../widgets/flashcard_typing_view.dart';
import '../widgets/flashcard_quiz_view.dart';
import '../widgets/flashcard_listening_view.dart';
import '../widgets/flashcard_cloze_view.dart';
import '../widgets/flashcard_pronunciation_view.dart';
import '../widgets/cefr_browser_recording.dart'
    if (dart.library.js_interop) '../widgets/cefr_browser_recording_web.dart';
import '../widgets/flashcard_settings_bottom_sheet.dart';
import '../widgets/vocabulary_audio_feedback.dart';
import '../widgets/personal_word_picker.dart';

/// An invalidated route only offers Back, not the old deck or a retry under a
/// different owner. No catalog/progress service is initialized on this page.
class StaleFlashcardLaunchScreen extends StatelessWidget {
  const StaleFlashcardLaunchScreen({super.key});

  @override
  Widget build(BuildContext context) => const StudyTimeRoutePhase(
        active: false,
        child: LearningPage(
          title: 'Bộ thẻ học tập',
          showBackButton: true,
          children: [
            LearningStatePanel(
              kind: LearningStateKind.error,
              title: 'Không thể tải bộ thẻ',
              message: 'Phiên học đã thay đổi. Quay lại và mở bài học mới.',
            ),
          ],
        ),
      );
}

class FlashcardReviewScreen extends StatefulWidget {
  final String level;
  final String levelTitle;
  final String? personalDeckId;
  final UserLease? sourceLease;
  final String mode; // 'study', 'review_all', 'smart_review'
  final List<EduWord>? customWords;
  final ReviewedVocabularyLaunch? reviewedVocabularyLaunch;
  final int startIndex;
  final bool cefrPractice;
  final bool ieltsPractice;
  @visibleForTesting
  final CefrBrowserRecording Function()? browserRecordingFactory;

  const FlashcardReviewScreen({
    super.key,
    this.level = 'A1',
    this.levelTitle = 'Bộ Thẻ Cấp A1',
    this.mode = 'study',
    this.customWords,
    this.reviewedVocabularyLaunch,
    this.personalDeckId,
    this.sourceLease,
    this.startIndex = 0,
    this.cefrPractice = false,
    this.ieltsPractice = false,
    this.browserRecordingFactory,
  });

  @override
  State<FlashcardReviewScreen> createState() => _FlashcardReviewScreenState();
}

class _FlashcardReviewScreenState extends State<FlashcardReviewScreen>
    with SingleTickerProviderStateMixin {
  final EduwordsService _eduwordsService = EduwordsService();
  final FlashcardProgressService _progressService = FlashcardProgressService();
  final TtsService _ttsService = TtsService();
  final _wordPlaybackOwner = Object();
  // Preserve the dispatch generation through the separate route/render
  // boundary; direct legacy routes still capture their current owner.
  late final _lease = widget.sourceLease ?? UserScope.instance.capture();
  bool _ttsStarted = false;
  final Set<int> _answeredWordIds = {};
  VocabularyPracticeSourceBinding? _practiceSourceBinding;
  // These catalog practice routes submit binary recall or an actual mode
  // answer; the presentation must not imply different scheduling outcomes.
  bool get _usesCatalogRound => widget.cefrPractice || widget.ieltsPractice;
  final _cefrRoundEvidence = CefrRoundEvidence();
  final Set<int> _webRecordedWordIds = {};
  int _webRecordingVisit = 0;
  bool _webPracticeFinished = false;
  bool get _webPronunciation => widget.cefrPractice &&
      (kIsWeb || widget.browserRecordingFactory != null);
  int get _webRecordedCount => _words
      .map((word) => word.id)
      .where(_webRecordedWordIds.contains)
      .toSet()
      .length;
  bool get _showWebPracticeFinish => _webPronunciation &&
      _webRecordedCount > 0 &&
      (_currentStudyMode == FlashcardStudyMode.pronunciation ||
          _currentStudyMode == FlashcardStudyMode.mixed);
  List<EduWord> _words = [];
  List<EduWord> _originalDeckWords = [];
  final List<EduWord> _unmasteredWords = [];
  bool _isLoading = true;
  bool _loadError = false;
  int _currentIndex = 0;
  bool _isFlipped = false;
  int _masteredCount = 0;
  int _reviewCount = 0;
  bool _savingAnswer = false;
  bool _isCompleted = false;
  final Set<int> _starredWordIds = {};
  final Set<String> _savedSourceKeys = {};
  bool _wordPickerOpen = false;

  bool _isWordSaved(EduWord word) => word.level.toUpperCase() == 'PERSONAL' ||
      _starredWordIds.contains(word.id) ||
      _savedSourceKeys.contains(FlashcardProgressService.savedSourceWordKey(word));
  FlashcardStudyMode _currentStudyMode = FlashcardStudyMode.flipCard;

  // Danh sách các chế độ bài tập tương tác dùng cho chế độ "Tổng hợp" (không gồm Lật thẻ và Tổng hợp)
  static const List<FlashcardStudyMode> _mixedEligibleModes = [
    FlashcardStudyMode.quiz,
    FlashcardStudyMode.typing,
    FlashcardStudyMode.listening,
    FlashcardStudyMode.cloze,
    FlashcardStudyMode.pronunciation,
  ];

  int _mixedModeOffset = 0;
  bool _modePickerOpen = false;

  Future<void> _changeStudyMode() async {
    if (_modePickerOpen) return;
    _modePickerOpen = true;
    try {
      final mode = await FlashcardStudyModesModal.show(
        context: context,
        currentMode: _currentStudyMode,
        cefrPractice: widget.cefrPractice,
        ieltsPractice: widget.ieltsPractice,
        onSelectMode: (_) {},
      );
      if (!mounted || !_lease.isCurrent || mode == null) return;
      if (widget.cefrPractice && mode == FlashcardStudyMode.quiz) {
        await _ttsService.stopOwned(_wordPlaybackOwner);
        if (!mounted || !_lease.isCurrent) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            // The exercise itself reports whether actual questions are ready.
            builder: (_) => CefrVocabularyPracticeScreen(
              deckTitle: widget.levelTitle,
              deckId: _practiceSourceBinding?.deckId ?? widget.level,
              words: List.unmodifiable(_originalDeckWords),
              sourceBinding: _practiceSourceBinding,
              sourceLease: _lease,
              isCurrent: () => _lease.isCurrent,
            ),
          ),
        );
        return;
      }
      if (widget.ieltsPractice && mode == FlashcardStudyMode.quiz) {
        await _ttsService.stopOwned(_wordPlaybackOwner);
        if (!mounted || !_lease.isCurrent) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => IeltsVocabularyPracticeScreen(
              deckTitle: widget.levelTitle,
              deckId: _practiceSourceBinding?.deckId ?? widget.level,
              words: List.unmodifiable(_originalDeckWords),
              sourceBinding: _practiceSourceBinding,
              sourceLease: _lease,
              isCurrent: () => _lease.isCurrent,
            ),
          ),
        );
        return;
      }
      setState(() {
        if (_currentStudyMode != mode) _webRecordingVisit++;
        _currentStudyMode = mode;
      });
    } finally {
      _modePickerOpen = false;
    }
  }

  /// Lấy chế độ học thực tế cho từng thẻ. Ở chế độ mixed, mỗi thẻ có một dạng bài tập khác nhau.
  FlashcardStudyMode _getEffectiveStudyMode(int index) {
    if (_currentStudyMode != FlashcardStudyMode.mixed) {
      return _currentStudyMode;
    }
    if (_words.isEmpty || index < 0) {
      return widget.cefrPractice
          ? FlashcardStudyMode.typing
          : FlashcardStudyMode.quiz;
    }
    final start = widget.cefrPractice ? 1 : 0;
    final count = _mixedEligibleModes.length - start;
    final modeIndex = (index + _mixedModeOffset) % count;
    return _mixedEligibleModes[start + modeIndex];
  }

  bool _isFrontVietnamese = false;
  bool _showIpa = true;
  bool _showExample = true;

  late AnimationController _flipController;
  late Animation<double> _flipAnimation;

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _flipAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _flipController, curve: Curves.easeInOut),
    );
    UserScope.instance.addListener(_accountChanged);
    if (!_lease.isCurrent) {
      _isLoading = false;
      _loadError = true;
      return;
    }
    _ttsStarted = true;
    _ttsService.init();
    _loadWords();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_accountChanged);
    if (_ttsStarted) _ttsService.stopOwned(_wordPlaybackOwner);
    _flipController.dispose();
    super.dispose();
  }

  Future<void> _loadWords() async {
    if (!mounted || !_lease.isCurrent) return;
    setState(() {
      _isLoading = true;
      _loadError = false;
      _practiceSourceBinding = null;
    });
    try {
      final levelKey = widget.level.toUpperCase();
      if (CloudLearningCatalog.enabled &&
          (levelKey == 'SAMPLE_LIBRARY' ||
              (levelKey == 'PERSONAL' &&
                  widget.personalDeckId == null && widget.customWords == null))) {
        throw const FormatException('Retired or ambiguous vocabulary deck');
      }
      final resolvesCurrentCatalog = widget.customWords == null &&
          CloudLearningCatalog.enabled &&
          !const {'SM2_REVIEW', 'PERSONAL'}.contains(levelKey);
      final List<EduWord> list;
      VocabularyPracticeSourceBinding? sourceBinding;
      if (levelKey == 'SM2_REVIEW') {
        list = await smartReviewQueue(_progressService, _lease)
            .timeout(const Duration(seconds: 20));
      } else if (CloudLearningCatalog.enabled && widget.personalDeckId != null) {
        // Reread exact owner/deck membership after the route boundary. A
        // caller-provided list or stale deck snapshot alone is not enough.
        _lease.validate(writing: true);
        final personalId = widget.personalDeckId!;
        final decks = await _progressService.getPersonalWordPickerDecks();
        _lease.validate(writing: true);
        final current = (await _progressService.getCustomWords(strict: true))
            .where((word) =>
                (word.customDeckId ?? 'default_personal') == personalId)
            .toList();
        _lease.validate(writing: true);
        final supplied = widget.customWords;
        if (!decks.any((deck) => deck.id == personalId) ||
            current.map((word) => word.id).toSet().length != current.length ||
            (supplied != null &&
                (supplied.length != current.length ||
                    supplied.asMap().entries.any((entry) =>
                        entry.value.id != current[entry.key].id)))) {
          throw const FormatException('Personal deck membership changed');
        }
        list = current;
      } else if (widget.customWords case final words?) {
        list = words;
        final reviewed = widget.reviewedVocabularyLaunch;
        if (reviewed != null) {
          if (!identical(reviewed.lease, _lease) ||
              !reviewed.lease.isCurrent ||
              reviewed.deckId.toUpperCase() != levelKey ||
              (reviewed.sourceBinding != null &&
                  !reviewed.sourceBinding!.matchesWords(words))) {
            throw const FormatException('Reviewed vocabulary launch changed');
          }
          sourceBinding = reviewed.sourceBinding;
        }
      } else if (resolvesCurrentCatalog) {
        // Home and older direct routes carry only a deck ID/checkpoint.
        // Resolve the current playable topic, never the raw bulk payload.
        final reviewed = await resolveCatalogStudyLaunch(
            levelKey, _progressService, _lease)
            .timeout(const Duration(seconds: 20));
        list = reviewed.words;
        sourceBinding = reviewed.sourceBinding;
      } else {
        list = wordsForDeck(
            await _eduwordsService
                .fetchWordsByLevel()
                .timeout(const Duration(seconds: 20)),
            levelKey);
      }
      final favIds = await _progressService.getFavoriteWordIds();
      Set<String> savedKeys = {};
      try {
        savedKeys = await _progressService.getSavedSourceWordKeys();
      } catch (_) {
        // A private inventory read failure must not prevent source practice.
      }

      final prefs = await SharedPreferences.getInstance();
      final savedFrontVi = prefs.getBool('flashcard_front_vietnamese') ?? false;
      final savedShowIpa = prefs.getBool('flashcard_show_ipa') ?? true;
      final savedShowExample = prefs.getBool('flashcard_show_example') ?? true;

      if (!mounted) return;

      final initialWords = List<EduWord>.from(list);

      final originalList = List<EduWord>.from(initialWords);

      var startIdx =
          (widget.startIndex >= 0 && widget.startIndex < initialWords.length)
              ? widget.startIndex
              : 0;
      final personalId = widget.personalDeckId;
      int? checkpointId;
      if (widget.mode == 'study') {
        if (personalId != null) {
          if (personalId.isEmpty ||
              initialWords.any((word) =>
                  (word.customDeckId ?? 'default_personal') != personalId)) {
            throw const FormatException('Invalid personal deck');
          }
          checkpointId = await _progressService.getPersonalResume(personalId);
        } else {
          checkpointId = (await _progressService.getDeckProgress(widget.level))
              ?.lastViewedWordId;
        }
      }
      if (checkpointId case final id?) {
        final found = initialWords.indexWhere((word) => word.id == id);
        // A reviewed topic can change since the original checkpoint. Do not
        // overwrite a stable saved card with position zero when it disappeared.
        // Legacy entries without a stable ID still use their supplied index.
        if (found < 0 && resolvesCurrentCatalog) {
          throw const FormatException('Saved vocabulary card unavailable');
        }
        startIdx = found < 0 ? 0 : found;
      }
      final stats = await _progressService.getCardStats(widget.level);
      if (initialWords.isNotEmpty && widget.mode == 'study') {
        await _savePosition(initialWords, startIdx);
      }
      if (!mounted || !_lease.isCurrent) return;

      setState(() {
        _originalDeckWords = originalList;
        _practiceSourceBinding = sourceBinding;
        _words = initialWords;
        _currentIndex = startIdx;
        _answeredWordIds
          ..clear()
          ..addAll(stats.values
              .where((s) => s.lastReviewedAt != null)
              .map((s) => s.wordId));
        _unmasteredWords.clear();
        _cefrRoundEvidence.clear();
        _webRecordedWordIds.clear();
        _webRecordingVisit++;
        _webPracticeFinished = false;
        _starredWordIds.clear();
        _starredWordIds.addAll(favIds);
        _savedSourceKeys
          ..clear()
          ..addAll(savedKeys);
        _isFrontVietnamese = savedFrontVi;
        _showIpa = savedShowIpa;
        _showExample = savedShowExample;
      });

      _triggerAutoPlayIfEnabled();
    } catch (_) {
      if (mounted) setState(() => _loadError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _flipCard() {
    if (_isFlipped) {
      _flipController.reverse();
    } else {
      _flipController.forward();
    }
    setState(() {
      _isFlipped = !_isFlipped;
    });
  }

  void _accountChanged() {
    if (mounted && !_lease.isCurrent) {
      _ttsService.stopOwned(_wordPlaybackOwner);
      setState(() {
        _words = [];
        _originalDeckWords = [];
        _practiceSourceBinding = null;
        _answeredWordIds.clear();
        _starredWordIds.clear();
        _savedSourceKeys.clear();
        _cefrRoundEvidence.clear();
        _webRecordedWordIds.clear();
        _webRecordingVisit++;
        _webPracticeFinished = false;
        _isLoading = false;
        _loadError = true;
      });
    }
  }

  Future<void> _savePosition(List<EduWord> words, int index) =>
      _progressService.saveDeckCheckpoint(widget.level,
          personalDeckId: widget.personalDeckId,
          wordIds: words.map((word) => word.id).toList(),
          index: index,
          title: widget.levelTitle);

  Future<bool> _checkpoint(int index) async {
    if (widget.mode != 'study') return true;
    try {
      await _savePosition(_words, index);
      return mounted && _lease.isCurrent;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Chưa lưu được vị trí. Vui lòng thử lại trước khi rời bài.')));
      }
      return false;
    }
  }

  Future<void> _saveWord(EduWord word) async {
    if (!mounted || !_lease.isCurrent || _wordPickerOpen) return;
    _wordPickerOpen = true;
    try {
      final result = await showPersonalWordPicker(
        context,
        word: word,
        lease: _lease,
        service: _progressService,
      );
      if (!mounted || !_lease.isCurrent || result == null) return;
      setState(() => _savedSourceKeys.add(
          FlashcardProgressService.savedSourceWordKey(word)));
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(result.alreadySaved
            ? 'Từ đã có trong bộ thẻ ${result.deckName}.'
            : 'Đã lưu vào bộ thẻ ${result.deckName}.'),
        behavior: SnackBarBehavior.floating,
      ));
    } finally {
      _wordPickerOpen = false;
    }
  }

  Future<String?> _playAudio(String text, {bool announce = true,
      bool announceFailure = true, double? rate}) async {
    if (!mounted || !_lease.isCurrent || _words.isEmpty ||
        _currentIndex >= _words.length || _words[_currentIndex].title != text) {
      return null;
    }
    final index = _currentIndex;
    final wordId = _words[index].id;
    bool current() => mounted && _lease.isCurrent && !_isCompleted &&
        _currentIndex == index && index < _words.length &&
        _words[index].id == wordId && _words[index].title == text;
    return playVocabularyWord(context, _ttsService, text,
        owner: _wordPlaybackOwner, isCurrent: current, announce: announce,
        announceFailure: announceFailure, speechRateOverride: rate);
  }

  void _triggerAutoPlayIfEnabled() {
    if (_ttsService.autoPlay &&
        _words.isNotEmpty &&
        _currentIndex < _words.length &&
        !_isCompleted) {
      _playAudio(_words[_currentIndex].title, announce: false, announceFailure: false);
    }
  }

  Future<void> _answerCard(bool isMastered) async {
    if (_savingAnswer ||
        _isCompleted ||
        _words.isEmpty ||
        _currentIndex >= _words.length) {
      return;
    }
    setState(() => _savingAnswer = true);
    try {
      _ttsService.stopOwned(_wordPlaybackOwner);
      if (_isFlipped) {
        _flipController.reset();
        _isFlipped = false;
      }

      final currentWord = _words[_currentIndex];
      final responseMode = _usesCatalogRound
          ? _getEffectiveStudyMode(_currentIndex)
          : null;
      await _progressService.recordStudyResponse(
        word: currentWord,
        deckId: widget.level,
        personalWordIds: widget.personalDeckId == null
            ? null
            : _originalDeckWords.map((word) => word.id).toSet(),
        totalCards: _originalDeckWords.length,
        cardIndex: _currentIndex,
        isMastered: isMastered,
        studyMode: widget.mode == 'study',
        completesSession: _currentIndex + 1 >= _words.length,
      );
      if (!mounted || !_lease.isCurrent) return;
      _answeredWordIds.add(currentWord.id);
      if (responseMode != null) {
        _cefrRoundEvidence.record(currentWord.id, responseMode, isMastered);
      }
      if (!isMastered) {
        if (!_unmasteredWords.any((word) => word.id == currentWord.id)) {
          _unmasteredWords.add(currentWord);
        }
      } else {
        _unmasteredWords.removeWhere((word) => word.id == currentWord.id);
      }
      if (!mounted) return;
      if (isMastered) {
        _masteredCount++;
      } else {
        _reviewCount++;
      }

      if (_currentIndex + 1 < _words.length) {
        if (!await _checkpoint(_currentIndex + 1)) return;
        setState(() {
          _webRecordingVisit++;
          _currentIndex++;
        });
        _triggerAutoPlayIfEnabled();
      } else {
        final remaining =
            _words.indexWhere((word) => !_answeredWordIds.contains(word.id));
        if (remaining >= 0) {
          if (!await _checkpoint(remaining)) return;
          setState(() {
            _webRecordingVisit++;
            _currentIndex = remaining;
          });
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text(
                    'Bài còn từ chưa học. Đã chuyển đến từ chưa trả lời.')));
          }
        } else {
          setState(() => _isCompleted = true);
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('Chưa lưu được tiến độ trên thiết bị. Hãy thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _savingAnswer = false);
    }
  }

  Future<void> _goToPreviousCard() async {
    if (_savingAnswer || !_lease.isCurrent) return;
    if (_currentIndex > 0) {
      final target = _currentIndex - 1;
      if (!await _checkpoint(target)) return;
      _ttsService.stopOwned(_wordPlaybackOwner);
      if (_isFlipped) {
        _flipController.reset();
        _isFlipped = false;
      }
      setState(() {
        _webRecordingVisit++;
        _currentIndex = target;
      });
      _triggerAutoPlayIfEnabled();
    }
  }

  Future<void> _goToNextCard() async {
    if (_savingAnswer || !_lease.isCurrent) return;
    if (_currentIndex + 1 < _words.length) {
      final target = _currentIndex + 1;
      if (!await _checkpoint(target)) return;
      _ttsService.stopOwned(_wordPlaybackOwner);
      if (_isFlipped) {
        _flipController.reset();
        _isFlipped = false;
      }
      setState(() {
        _webRecordingVisit++;
        _currentIndex = target;
      });
      _triggerAutoPlayIfEnabled();
    }
  }

  void _restartDeck() {
    _ttsService.stopOwned(_wordPlaybackOwner);
    setState(() {
      _words = List.from(_originalDeckWords);
      _unmasteredWords.clear();
      _cefrRoundEvidence.clear();
      _webRecordedWordIds.clear();
      _webRecordingVisit++;
      _webPracticeFinished = false;
      _currentIndex = 0;
      _mixedModeOffset = Random().nextInt(_mixedEligibleModes.length);
      _isFlipped = false;
      _masteredCount = 0;
      _reviewCount = 0;
      _isCompleted = false;
    });
    if (_flipController.isCompleted) {
      _flipController.reset();
    }
    _triggerAutoPlayIfEnabled();
  }

  Future<void> _reviewUnmasteredOnly() async {
    _ttsService.stopOwned(_wordPlaybackOwner);
    List<EduWord> toReview = List.from(_unmasteredWords);
    if (toReview.isEmpty) {
      final masteredIds =
          await _progressService.getMasteredWordIds(widget.level);
      toReview =
          _originalDeckWords.where((w) => !masteredIds.contains(w.id)).toList();
    }

    if (toReview.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🎉 Tuyệt vời! Bạn không có từ nào cần ôn lại.'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    setState(() {
      _words = toReview;
      _unmasteredWords.clear();
      _cefrRoundEvidence.clear();
      _webRecordedWordIds.clear();
      _webRecordingVisit++;
      _webPracticeFinished = false;
      _currentIndex = 0;
      _isFlipped = false;
      _masteredCount = 0;
      _reviewCount = 0;
      _isCompleted = false;
    });
    if (_flipController.isCompleted) {
      _flipController.reset();
    }
    _triggerAutoPlayIfEnabled();
  }

  Color _getLevelColor(String level) {
    switch (level.toUpperCase()) {
      case 'A1':
        return const Color(0xFF10B981);
      case 'A2':
        return const Color(0xFF0EA5E9);
      case 'B1':
        return AppColors.of(context).primary;
      case 'B2':
        return AppColors.of(context).primary;
      case 'C1':
        return const Color(0xFFF59E0B);
      case 'C2':
        return const Color(0xFFEC4899);
      default:
        return AppColors.of(context).primary;
    }
  }

  @override
  Widget build(BuildContext context) => StudyTimeRoutePhase(
        // The card and its completed result are learning material. A loading,
        // empty, failure, stale-account or save-only screen is not.
        active: _lease.isCurrent &&
            !_savingAnswer &&
            !_isLoading &&
            !_loadError &&
            _words.isNotEmpty,
        child: _buildPage(context),
      );

  Widget _buildPage(BuildContext context) {
    if (!_lease.isCurrent) return const StaleFlashcardLaunchScreen();
    if (_savingAnswer) {
      return const PopScope(
          canPop: false,
          child: Scaffold(
              body: Center(
                  child: LearningStatePanel(
                      kind: LearningStateKind.loading,
                      title: 'Đang lưu trên thiết bị'))));
    }

    if (_loadError || (!_isLoading && _words.isEmpty)) {
      // The saved SM2 schedule is not a promise that a card can be opened.
      // Keep the original error/retry state and offer a separate intentional
      // escape to the learning directory; never rewrite due stats here.
      final dueReview = widget.level.toUpperCase() == 'SM2_REVIEW' &&
          widget.mode == 'smart_review' && _lease.isCurrent;
      return LearningPage(
          title: widget.levelTitle,
          showBackButton: true,
          children: [
            LearningStatePanel(
                kind: _loadError
                    ? LearningStateKind.error
                    : LearningStateKind.empty,
                title: _loadError
                    ? 'Không thể tải bộ thẻ'
                    : 'Không có thẻ cần học hoặc ôn',
                message: dueReview
                    ? _loadError
                        ? 'Chưa mở được các thẻ đến hạn lúc này. '
                            'Lịch ôn đã lưu không bị thay đổi.'
                        : 'Bạn có thể chọn nội dung khác để tiếp tục học.'
                    : null,
                onRetry: _loadError && _lease.isCurrent
                    ? () {
                        CloudLearningCatalog.instance.clearCache();
                        _loadWords();
                      }
                    : null),
            if (dueReview) ...[
              const SizedBox(height: AppSpace.s12),
              PrimaryButton(
                label: 'Chọn bài học khác',
                onPressed: () {
                  if (mounted && _lease.isCurrent) context.go('/learning');
                },
              ),
            ],
          ]);
    }
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.backgroundOf(context),
        body: const ResponsiveContent(
            child: Center(
          child: CustomLoading(),
        )),
      );
    }

    final levelColor = _getLevelColor(widget.level);

    // Khi đã hoàn thành (Completion State): Không hiển thị thanh tiến độ ở trên cùng
    if (_isCompleted || _webPracticeFinished) {
      return Scaffold(
        backgroundColor: AppColors.of(context).surface,
        body: ResponsiveContent(
            child: SafeArea(
          child: Column(
            children: [
              // Nút đóng ở góc trên bên trái (không kèm thanh tiến độ hay số đếm)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16.0, vertical: 10.0),
                  child: IconButton(
                    icon: Icon(Icons.close,
                        color: AppColors.of(context).onSurface,
                        size: AppDimensions.iconMedium),
                    onPressed: () => context.pop(),
                  ),
                ),
              ),
              Expanded(
                child: _buildCompletionState(levelColor),
              ),
            ],
          ),
        )),
      );
    }

    final total = _words.length;
    final recordingOnly = _webPronunciation &&
        _currentStudyMode == FlashcardStudyMode.pronunciation;
    final answered = recordingOnly
        ? _webRecordedCount
        : _words.where((word) => _answeredWordIds.contains(word.id)).length;

    return Scaffold(
      backgroundColor: AppColors.of(context).surface,
      body: ResponsiveContent(
          child: SafeArea(
        child: Column(
          children: [
            LearningSessionProgressHeader(
              title: widget.levelTitle,
              done: answered,
              total: total,
              position: _currentIndex + 1,
              unit: recordingOnly ? 'từ đã thu âm' : 'từ đã học',
              onBack: () => context.pop(),
              actions: [
                IconButton(
                  icon: Icon(Icons.shuffle_rounded,
                      color: AppColors.of(context).onSurface,
                      size: AppDimensions.iconMedium),
                  tooltip: 'Trộn ngẫu nhiên thẻ',
                  onPressed: _shuffleCards,
                ),
                IconButton(
                  icon: Icon(Icons.tune_rounded,
                      color: AppColors.of(context).onSurface,
                      size: AppDimensions.iconMedium),
                  tooltip: 'Cài đặt học tập',
                  onPressed: () => _showStudySettingsBottomSheet(context),
                ),
              ],
            ),

            // 2. Main Content
            Expanded(
              child: _words.isEmpty
                  ? _buildEmptyState()
                  : _buildReviewContent(levelColor),
            ),
          ],
        ),
      )),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.style_outlined,
              size: 64, color: AppColors.of(context).outline),
          const SizedBox(height: AppSpace.s16),
          Text(
            'Chưa có từ vựng cho cấp ${widget.level}',
            style: Theme.of(context)
                .textTheme
                .titleMedium!
                .copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppSpace.s16),
          ElevatedButton(
            onPressed: () => context.pop(),
            child: const Text('Quay lại danh sách'),
          ),
        ],
      ),
    );
  }

  Widget _buildCompletionState(Color levelColor) {
    final total = _words.length;
    final percent = total > 0 ? ((_masteredCount / total) * 100).round() : 0;

    if (_usesCatalogRound) {
      final text = Theme.of(context).textTheme;
      final counts = _cefrRoundEvidence.summarize(_words.map((word) => word.id));
      final single = counts.length == 1 &&
              !_webPracticeFinished &&
              _currentStudyMode != FlashcardStudyMode.mixed
          ? counts.single
          : null;
      return Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 23, 24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 460),
            decoration: LearnHub.surface(context),
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: LearnHub.surface(context, color: LearnHub.gold),
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(
                          _webPracticeFinished ? Icons.mic_rounded :
                              Icons.emoji_events_outlined,
                          color: LearnHub.ink, size: 32),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                _webPracticeFinished
                                    ? 'Tổng kết tự luyện'
                                    : 'Hoàn thành lượt học',
                                style: text.titleLarge
                                    ?.copyWith(color: LearnHub.ink)),
                            const SizedBox(height: 4),
                            Text(widget.levelTitle,
                                style: text.bodyMedium
                                    ?.copyWith(color: LearnHub.ink)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                if (!_webPracticeFinished || counts.isNotEmpty)
                  ..._cefrRoundResults(context, counts, single, total),
                if (_webRecordedCount > 0) ...[
                  const SizedBox(height: 12),
                  Text('Đã thu âm $_webRecordedCount/$total từ',
                      style: text.titleMedium),
                  const SizedBox(height: 6),
                  Text('Không chấm điểm phát âm trên Web.',
                      style: text.bodyMedium),
                ],
                const SizedBox(height: 22),
                if (_webPracticeFinished) ...[
                  OutlinedButton(
                    onPressed: () {
                      if (!_lease.isCurrent) return;
                      setState(() => _webPracticeFinished = false);
                    },
                    style: cefrHubButtonStyle(context, tint: LearnHub.sky),
                    child: const Text('Tiếp tục tự luyện'),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: () => context.pop(),
                    style: cefrHubButtonStyle(context),
                    child: const Text('Về bộ thẻ'),
                  ),
                ] else ...[
                  if (_unmasteredWords.isNotEmpty) ...[
                    ElevatedButton.icon(
                      onPressed: _reviewUnmasteredOnly,
                      style: cefrHubButtonStyle(context),
                      icon: const Icon(Icons.replay_rounded),
                      label: Text(
                          'Ôn lại ${_unmasteredWords.length} từ ${single?.mode == FlashcardStudyMode.flipCard ? 'chưa nhớ' : 'cần ôn'}',
                          textAlign: TextAlign.center),
                    ),
                    const SizedBox(height: 8),
                  ] else ...[
                    OutlinedButton(
                      onPressed: _restartDeck,
                      style: cefrHubButtonStyle(context, tint: LearnHub.sky),
                      child: const Text('Học lại'),
                    ),
                    const SizedBox(height: 8),
                  ],
                  ElevatedButton(
                    onPressed: () => context.pop(true),
                    style: cefrHubButtonStyle(context,
                        tint: _unmasteredWords.isEmpty
                            ? LearnHub.green
                            : LearnHub.sky),
                    child: const Text('Hoàn tất'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.of(context).surfaceContainerLowest,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
                color: AppColors.of(context)
                    .outlineVariant
                    .withValues(alpha: 0.3)),
            boxShadow: const [
              AppColors.cardShadow,
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: levelColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: Icon(Icons.emoji_events, size: 56, color: levelColor),
              ),
              const SizedBox(height: AppSpace.s16),
              Text(
                'Xuất Sắc! 🎉',
                style: Theme.of(context).textTheme.headlineSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface),
              ),
              const SizedBox(height: AppSpace.s8),
              Text(
                'Bạn đã hoàn thành bộ thẻ ${widget.levelTitle}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: AppSpace.s24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildResultStat(
                      'Đã thuộc', '$_masteredCount', const Color(0xFF10B981)),
                  _buildResultStat(
                      'Cần ôn', '$_reviewCount', AppColors.of(context).error),
                  _buildResultStat('Tỷ lệ', '$percent%', levelColor),
                ],
              ),
              const SizedBox(height: AppSpace.s24),

              // Nút "Ôn lại từ chưa nhớ"
              if (_unmasteredWords.isNotEmpty)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _reviewUnmasteredOnly,
                    icon: Icon(Icons.replay_rounded,
                        color: AppColors.of(context).surface,
                        size: AppDimensions.iconSmall),
                    label: Text(
                      'Ôn lại ${_unmasteredWords.length} từ chưa nhớ',
                      style: Theme.of(context).textTheme.titleMedium!.copyWith(
                            color: AppColors.of(context).surface,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE65100),
                      foregroundColor: AppColors.of(context).surface,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.button)),
                      elevation: 1,
                    ),
                  ),
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _reviewUnmasteredOnly,
                    icon: Icon(Icons.replay_rounded,
                        color: AppColors.of(context).outline,
                        size: AppDimensions.iconSmall),
                    label: Text(
                      'Ôn lại từ chưa nhớ',
                      style: Theme.of(context).textTheme.titleMedium!.copyWith(
                            color: AppColors.of(context).outline,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(
                          color: AppColors.of(context)
                              .outlineVariant
                              .withValues(alpha: 0.5)),
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.button)),
                    ),
                  ),
                ),
              const SizedBox(height: AppSpace.s12),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _restartDeck,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                      ),
                      child: const Text('Học lại'),
                    ),
                  ),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        context.pop(true);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.of(context).primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                      ),
                      child: Text('Hoàn tất',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall!
                              .copyWith(
                                  color: AppColors.of(context).surface,
                                  fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _cefrRoundResults(
    BuildContext context,
    List<CefrRoundModeCount> counts,
    CefrRoundModeCount? single,
    int total,
  ) {
    final text = Theme.of(context).textTheme;
    final answered = counts.fold(0, (sum, count) => sum + count.answered);
    return [
      Text('$answered/$total từ đã ôn trong lượt', style: text.titleSmall),
      const SizedBox(height: 12),
      if (counts.isEmpty)
        const Text('Chưa có đáp án đã kiểm tra trong lượt này.')
      else if (single != null) ...[
        if (single.mode == FlashcardStudyMode.pronunciation)
          Text('Đã chấm ${single.answered} từ', style: text.bodyMedium),
        Row(children: [
          Expanded(
            child: _cefrResultMetric(
                switch (single.mode) {
                  FlashcardStudyMode.flipCard => 'Đã nhớ',
                  FlashcardStudyMode.pronunciation => 'Đạt',
                  _ => 'Đúng',
                },
                '${single.passed}', LearnHub.mint),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _cefrResultMetric(
                switch (single.mode) {
                  FlashcardStudyMode.flipCard => 'Cần ôn',
                  FlashcardStudyMode.pronunciation => 'Chưa đạt',
                  _ => 'Sai',
                },
                '${single.answered - single.passed}', LearnHub.peach),
          ),
        ]),
        if (single.mode != FlashcardStudyMode.pronunciation) ...[
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              Text(
                single.mode == FlashcardStudyMode.flipCard
                    ? 'Tỷ lệ đã nhớ'
                    : 'Tỷ lệ đúng',
                style: text.bodyMedium,
              ),
              Text('${(100 * single.passed / single.answered).round()}%',
                  style: text.titleSmall),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: single.passed / single.answered,
              minHeight: 8,
              color: LearnHub.green,
              backgroundColor: AppColors.of(context).outlineVariant,
              semanticsLabel: single.mode == FlashcardStudyMode.flipCard
                  ? 'Tỷ lệ đã nhớ trong lượt'
                  : 'Tỷ lệ đúng trong lượt',
            ),
          ),
        ],
      ] else ...[
        Text('Theo lần trả lời cuối của từng từ', style: text.bodySmall),
        const SizedBox(height: 8),
        for (final count in counts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: DecoratedBox(
              decoration: LearnHub.surface(context, depth: 0),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(
                    child: Text(_cefrModeName(count.mode),
                        style: text.titleSmall),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      switch (count.mode) {
                        FlashcardStudyMode.flipCard =>
                          'Đã nhớ ${count.passed}/${count.answered}',
                        FlashcardStudyMode.pronunciation =>
                          'Đạt ${count.passed}/${count.answered} đã chấm',
                        _ => 'Đúng ${count.passed}/${count.answered}',
                      },
                      style: text.bodySmall,
                      textAlign: TextAlign.end,
                    ),
                  ),
                ]),
              ),
            ),
          ),
      ],
    ];
  }

  String _cefrModeName(FlashcardStudyMode mode) => switch (mode) {
        FlashcardStudyMode.flipCard => 'Thẻ ghi nhớ',
        FlashcardStudyMode.quiz => 'Luyện từ',
        FlashcardStudyMode.typing => 'Gõ từ',
        FlashcardStudyMode.listening => 'Luyện nghe',
        FlashcardStudyMode.cloze => 'Điền từ',
        FlashcardStudyMode.pronunciation => 'Phát âm',
        FlashcardStudyMode.mixed => 'Tổng hợp',
      };

  Widget _cefrResultMetric(String label, String value, Color tint) {
    final text = Theme.of(context).textTheme;
    return Container(
      decoration: LearnHub.surface(context, color: tint, radius: 13, depth: 0),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
      child: Column(
        children: [
          Text(value, style: text.headlineSmall?.copyWith(color: LearnHub.ink)),
          Text(label,
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: LearnHub.ink)),
        ],
      ),
    );
  }

  Widget _buildResultStat(String label, String value, Color color) {
    return Column(
      children: [
        Text(value,
            style: Theme.of(context)
                .textTheme
                .headlineSmall!
                .copyWith(fontWeight: FontWeight.bold, color: color)),
        const SizedBox(height: 2),
        Text(label,
            style: Theme.of(context)
                .textTheme
                .bodySmall!
                .copyWith(color: AppColors.of(context).onSurfaceVariant)),
      ],
    );
  }

  Future<void> _savePreference(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  void _shuffleCards() {
    if (_words.length <= 1) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Bộ thẻ cần ít nhất 2 từ để xáo trộn',
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
          ),
        );
      }
      return;
    }

    setState(() {
      _webRecordingVisit++;
      _words.shuffle(Random());
      _currentIndex = 0;
      _mixedModeOffset = Random().nextInt(_mixedEligibleModes.length);
      if (_isFlipped) {
        _flipController.reset();
        _isFlipped = false;
      }
    });

    if (mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '🔀 Đã trộn ngẫu nhiên thứ tự các thẻ học',
            style: Theme.of(context).textTheme.titleSmall!.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
        ),
      );
    }
  }

  void _showStudySettingsBottomSheet(BuildContext context) {
    FlashcardSettingsBottomSheet.show(
      context,
      onShuffle: _shuffleCards,
      isFrontVietnamese: _isFrontVietnamese,
      onChangeFrontLanguage: (val) {
        setState(() {
          _isFrontVietnamese = val;
        });
        _savePreference('flashcard_front_vietnamese', val);
      },
      showIpa: _showIpa,
      onToggleShowIpa: (val) {
        setState(() {
          _showIpa = val;
        });
        _savePreference('flashcard_show_ipa', val);
      },
      showExample: _showExample,
      onToggleShowExample: (val) {
        setState(() {
          _showExample = val;
        });
        _savePreference('flashcard_show_example', val);
      },
      ttsService: _ttsService,
      onSampleSpeak: () {
        if (_words.isNotEmpty && _currentIndex < _words.length) {
          _playAudio(_words[_currentIndex].title);
        }
      },
    );
  }

  Widget _buildReviewContent(Color levelColor) {
    final currentWord = _words[_currentIndex];
    final isStarred = _isWordSaved(currentWord);
    final total = _words.length;
    final effectiveMode = _getEffectiveStudyMode(_currentIndex);
    final webVisit = _webPronunciation &&
        effectiveMode == FlashcardStudyMode.pronunciation
        ? '_$_webRecordingVisit' : '';
    final isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 50;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 10.0),
      child: Column(
        children: [
          // 1. Thẻ học động theo chế độ đang chọn (có hiệu ứng chuyển cảnh mượt)
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0.04, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: KeyedSubtree(
                key: ValueKey(
                    '${currentWord.id}_${_currentStudyMode.name}_${effectiveMode.name}$webVisit'),
                child: _buildStudyModeContent(
                    currentWord, isStarred, levelColor, effectiveMode),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 2. Thao tác điều hướng & Đánh giá (chỉ dùng cho chế độ Lật thẻ SRS)
          if (effectiveMode == FlashcardStudyMode.flipCard) ...[
            // Row 1: Mũi tên trái, "Chưa nhớ" (Hồng/Đỏ), "Đã nhớ" (Tím), Mũi tên phải
            Row(
              children: [
                // Previous Arrow Button
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.of(context)
                        .surfaceContainerHigh
                        .withValues(alpha: 0.5),
                    borderRadius:
                        BorderRadius.circular(AppTheme.radiusSm), // 8px
                  ),
                  child: IconButton(
                    icon: Icon(AppIcons.back,
                        color: AppColors.of(context).onSurface,
                        size: AppDimensions.navigationIcon),
                    onPressed: _currentIndex > 0 ? _goToPreviousCard : null,
                  ),
                ),
                const SizedBox(width: 10),

                // "Chưa nhớ" Button
                if (_usesCatalogRound)
                  _cefrRecallButton('Chưa nhớ', const Color(0xFFEAE2FF), false)
                else
                  Expanded(
                    child: InkWell(
                      onTap: () => _answerCard(false),
                      borderRadius:
                          BorderRadius.circular(AppTheme.radiusSm), // 8px
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEBEA), // Soft pinkish red
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusSm),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Chưa nhớ',
                          style:
                              Theme.of(context).textTheme.titleMedium!.copyWith(
                                    color: const Color(0xFFD32F2F),
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 10),

                // "Đã nhớ" Button
                if (_usesCatalogRound)
                  _cefrRecallButton('Đã nhớ', LearnHub.ink, true)
                else
                  Expanded(
                    child: InkWell(
                      onTap: () => _answerCard(true),
                      borderRadius:
                          BorderRadius.circular(AppTheme.radiusSm), // 8px
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        decoration: BoxDecoration(
                          color: AppColors.of(context).primary,
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusSm),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Đã nhớ',
                          style:
                              Theme.of(context).textTheme.titleMedium!.copyWith(
                                    color: AppColors.of(context).surface,
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 10),

                // Next Arrow Button
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.of(context)
                        .surfaceContainerHigh
                        .withValues(alpha: 0.5),
                    borderRadius:
                        BorderRadius.circular(AppTheme.radiusSm), // 8px
                  ),
                  child: IconButton(
                    icon: Icon(AppIcons.next,
                        color: AppColors.of(context).onSurface,
                        size: AppDimensions.navigationIcon),
                    tooltip: 'Thẻ tiếp theo',
                    onPressed: _currentIndex + 1 < total ? _goToNextCard : null,
                  ),
                ),
              ],
            ),
            // Catalog recall records a binary result, not four scheduling
            // intervals. Keep the existing legacy generic layout unchanged.
            if (!_usesCatalogRound) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  _buildSm2Box('Lặp lại', '< 1 ngày', const Color(0xFFD32F2F),
                      () => _answerCard(false)),
                  const SizedBox(width: AppSpace.s8),
                  _buildSm2Box('Khó', '3 ngày', AppColors.of(context).onSurface,
                      () => _answerCard(false)),
                  const SizedBox(width: AppSpace.s8),
                  _buildSm2Box('Tốt', '5 ngày', AppColors.of(context).primary,
                      () => _answerCard(true)),
                  const SizedBox(width: AppSpace.s8),
                  _buildSm2Box('Dễ', '8 ngày', AppColors.of(context).onSurface,
                      () => _answerCard(true)),
                ],
              ),
            ],
          ] else if (widget.cefrPractice) ...[
            _buildCefrExerciseNavigation(total),
          ] else ...[
            Wrap(
              runSpacing: AppSpace.s8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                OutlinedButton.icon(
                  onPressed: _currentIndex > 0 ? _goToPreviousCard : null,
                  icon: const Icon(AppIcons.back,
                      size: AppDimensions.navigationIcon),
                  label: const Text('Trước'),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                  ),
                ),
                Text(
                  '${_currentIndex + 1} / $total',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurfaceVariant,
                      ),
                ),
                OutlinedButton.icon(
                  onPressed: _currentIndex + 1 < total ? _goToNextCard : null,
                  icon: const Icon(AppIcons.next,
                      size: AppDimensions.navigationIcon),
                  label: const Text('Sau'),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                  ),
                ),
              ],
            ),
          ],

          // 3. Card cố định ở đáy: Chế độ luyện tập + Nút Đổi chế độ (Tự động ẩn khi mở bàn phím)
          if (!isKeyboardOpen) ...[
            const SizedBox(height: 14),
            FlashcardModeBottomBar(
              cefrLayout: widget.cefrPractice,
              currentMode: _currentStudyMode,
              currentSubMode: _currentStudyMode == FlashcardStudyMode.mixed
                  ? effectiveMode
                  : null,
              onChangeMode: _changeStudyMode,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStudyModeContent(
    EduWord currentWord,
    bool isStarred,
    Color levelColor,
    FlashcardStudyMode mode,
  ) {
    switch (mode) {
      case FlashcardStudyMode.flipCard:
        return FlashcardStudyCard(
          word: currentWord,
          isStarred: isStarred,
          useBookmarkIcon: widget.cefrPractice,
          capitalizeBackMeaning: widget.cefrPractice,
          isFlipped: _isFlipped,
          flipAnimation: _flipAnimation,
          onFlip: _flipCard,
          onSpeak: () => _playAudio(currentWord.title),
          onToggleStar: () => _saveWord(currentWord),
          levelBadgeText: widget.levelTitle,
          isFrontVietnamese: _isFrontVietnamese,
          showIpa: _showIpa,
          showExample: _showExample,
        );

      case FlashcardStudyMode.mixed:
        return _buildStudyModeContent(
          currentWord,
          isStarred,
          levelColor,
          _getEffectiveStudyMode(_currentIndex),
        );

      case FlashcardStudyMode.typing:
        return FlashcardTypingView(
          word: currentWord,
          cefrLayout: widget.cefrPractice,
          onAnswer: (correct) => _answerCard(correct),
          onSpeak: () => _playAudio(currentWord.title),
        );

      case FlashcardStudyMode.quiz:
        return FlashcardQuizView(
          currentWord: currentWord,
          allWords: _words,
          onAnswer: (correct) => _answerCard(correct),
          onSpeak: () => _playAudio(currentWord.title),
        );

      case FlashcardStudyMode.listening:
        return FlashcardListeningView(
          word: currentWord,
          cefrLayout: widget.cefrPractice,
          onAnswer: (correct) => _answerCard(correct),
          onPlayAudio: (rate) => _playAudio(currentWord.title,
              announce: false, announceFailure: false, rate: rate),
        );

      case FlashcardStudyMode.cloze:
        return FlashcardClozeView(
          word: currentWord,
          cefrLayout: widget.cefrPractice,
          onAnswer: (correct) => _answerCard(correct),
          onSpeak: () => _playAudio(currentWord.title),
        );

      case FlashcardStudyMode.pronunciation:
        final visit = _webRecordingVisit;
        return FlashcardPronunciationView(
          word: currentWord,
          cefrLayout: widget.cefrPractice,
          browserRecordingFactory: widget.browserRecordingFactory,
          onBrowserRecordingReady: _webPronunciation
              ? () => _recordWebPronunciation(currentWord.id, visit)
              : null,
          onAnswer: (correct) => _answerCard(correct),
          onSpeak: () => _playAudio(currentWord.title),
          // Automatic samples never cover controls or a recording warning with
          // a transient notification; explicit playback reports its source.
          onAutoSpeak: () => _playAudio(currentWord.title,
              announce: false, announceFailure: false),
        );
    }
  }

  void _recordWebPronunciation(int wordId, int visit) {
    if (!mounted ||
        !_lease.isCurrent ||
        !_webPronunciation ||
        _isCompleted ||
        _webPracticeFinished ||
        _webRecordingVisit != visit ||
        _words.isEmpty ||
        _currentIndex >= _words.length ||
        _words[_currentIndex].id != wordId ||
        _getEffectiveStudyMode(_currentIndex) !=
            FlashcardStudyMode.pronunciation) {
      return;
    }
    // Recording is not a graded response and never writes SRS/score data.
    if (!_webRecordedWordIds.contains(wordId)) {
      setState(() => _webRecordedWordIds.add(wordId));
    }
  }

  void _finishWebPractice() {
    if (!_lease.isCurrent || !_showWebPracticeFinish) return;
    _ttsService.stopOwned(_wordPlaybackOwner);
    setState(() {
      _webRecordingVisit++;
      _webPracticeFinished = true;
    });
  }

  Widget _buildCefrExerciseNavigation(int total) {
    Widget button(String label, IconData icon, VoidCallback? onPressed,
            {required bool next}) =>
        OutlinedButton(
          style: cefrHubButtonStyle(context, tint: LearnHub.sky),
          onPressed: onPressed,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!next) ...[Icon(icon, size: 16), const SizedBox(width: 4)],
              Flexible(child: Text(label, textAlign: TextAlign.center)),
              if (next) ...[const SizedBox(width: 4), Icon(icon, size: 16)],
            ],
          ),
        );

    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: 116,
              child: button('Trước', AppIcons.back,
                  _currentIndex > 0 ? _goToPreviousCard : null,
                  next: false),
            ),
          ),
        ),
        Expanded(
          child: _showWebPracticeFinish
              ? Tooltip(
                  message: 'Kết thúc tự luyện',
                  child: TextButton(
                    onPressed: _finishWebPractice,
                    style: cefrHubButtonStyle(context,
                        tint: LearnHub.green, compact: true),
                    child: const Text('Tổng kết', textAlign: TextAlign.center),
                  ),
                )
              : Text('${_currentIndex + 1} / $total',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurfaceVariant)),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 116,
              child: button('Sau', AppIcons.next,
                  _currentIndex + 1 < total ? _goToNextCard : null,
                  next: true),
            ),
          ),
        ),
      ],
    );
  }

  Widget _cefrRecallButton(String label, Color tint, bool mastered) {
    return Expanded(
      child: DecoratedBox(
        decoration: LearnHub.surface(context,
            color: tint, radius: AppRadius.button, depth: 2),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.button),
            onTap: _savingAnswer ? null : () => _answerCard(mastered),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: mastered ? Colors.white : LearnHub.ink,
                      fontWeight: FontWeight.bold)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSm2Box(
      String label, String time, Color timeColor, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.of(context).surfaceContainerLowest,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
                color: AppColors.of(context)
                    .outlineVariant
                    .withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: AppColors.of(context).outline,
                    fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 2),
              Text(
                time,
                style: Theme.of(context)
                    .textTheme
                    .labelMedium!
                    .copyWith(fontWeight: FontWeight.bold, color: timeColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
