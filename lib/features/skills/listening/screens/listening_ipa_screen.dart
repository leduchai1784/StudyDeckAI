import '../../../../shared/widgets/learning_ui.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../app/theme.dart';
import '../../../../services/listening_service.dart';
import '../models/dictation_model.dart';
import '../../../../shared/widgets/app_back_button.dart';

class ListeningIpaScreen extends StatefulWidget {
  final String? initialSoundPairId;

  const ListeningIpaScreen({
    super.key,
    this.initialSoundPairId,
  });

  @override
  State<ListeningIpaScreen> createState() => _ListeningIpaScreenState();
}

class _ListeningIpaScreenState extends State<ListeningIpaScreen> {
  final FlutterTts _flutterTts = FlutterTts();

  // Accent: UK ('en-GB') or US ('en-US')
  String _selectedAccent = 'en-GB'; // 'en-GB' or 'en-US'

  // Categories list
  List<IpaMinimalPairCategory> _allCategories = const [];
  bool _isLoading = true;
  String? _loadError;
  int _categoryFilterIndex = 0; // 0: Tất cả, 1: Nguyên âm, 2: Phụ âm

  // Active Practice State
  IpaMinimalPairCategory? _activePair;
  int _currentQuestionIndex = 0;
  String? _selectedWord;
  bool _isPlayingAudio = false;
  int _correctCount = 0;
  bool _isResultScreen = false;

  // Track missed questions for review: List of Map {question, userSelectedWord}
  final List<Map<String, dynamic>> _missedQuestions = [];

  @override
  void initState() {
    super.initState();
    _initTts();
    _loadCategories();
  }

  Future<void> _loadCategories({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final cats = await ListeningService.effective
          .fetchIpaCategories(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _allCategories = cats;
        _isLoading = false;
      });
      if (widget.initialSoundPairId != null && cats.isNotEmpty) {
        final found = cats.firstWhere(
          (c) => c.id == widget.initialSoundPairId,
          orElse: () => cats.first,
        );
        _startPractice(found);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Không thể tải danh sách cặp âm IPA từ máy chủ.';
        _isLoading = false;
      });
    }
  }

  Future<void> _initTts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('studydeck_listening_accent');
      if (saved != null && (saved == 'en-GB' || saved == 'en-US')) {
        if (mounted) setState(() => _selectedAccent = saved);
      }
    } catch (_) {}

    await _flutterTts.setLanguage(_selectedAccent);
    await _flutterTts.setPitch(1.0);
    await _flutterTts.setSpeechRate(0.42);

    _flutterTts.setCompletionHandler(() {
      if (mounted) setState(() => _isPlayingAudio = false);
    });
  }

  @override
  void dispose() {
    _flutterTts.stop();
    super.dispose();
  }

  void _startPractice(IpaMinimalPairCategory pair) {
    setState(() {
      _activePair = pair;
      _currentQuestionIndex = 0;
      _selectedWord = null;
      _correctCount = 0;
      _isResultScreen = false;
      _missedQuestions.clear();
    });
    _playTargetAudio();
  }

  void _backToOverview() {
    _flutterTts.stop();
    setState(() {
      _activePair = null;
      _isResultScreen = false;
      _selectedWord = null;
      _missedQuestions.clear();
    });
  }

  IpaQuestion? get _currentQuestion {
    if (_activePair == null) return null;
    if (_currentQuestionIndex >= _activePair!.questions.length) return null;
    return _activePair!.questions[_currentQuestionIndex];
  }

  void _playTargetAudio() async {
    final q = _currentQuestion;
    if (q == null) return;
    await _flutterTts.stop();
    setState(() => _isPlayingAudio = true);
    await _flutterTts.speak(q.targetWord);
  }

  void _speakWord(String word) async {
    await _flutterTts.stop();
    await _flutterTts.speak(word);
  }

  void _onSelectOption(String word) {
    if (_selectedWord != null) return; // already answered

    final q = _currentQuestion!;
    final isCorrect = word == q.targetWord;

    setState(() {
      _selectedWord = word;
      if (isCorrect) {
        _correctCount++;
      } else {
        _missedQuestions.add({
          'question': q,
          'userChoice': word,
        });
      }
    });
  }

  void _onNextQuestion() {
    final total = _activePair!.questions.length;
    if (_currentQuestionIndex < total - 1) {
      setState(() {
        _currentQuestionIndex++;
        _selectedWord = null;
      });
      _playTargetAudio();
    } else {
      setState(() => _isResultScreen = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_activePair != null) {
      return _isResultScreen ? _buildResultScreen() : _buildPracticeRoom();
    }
    return _buildOverviewHub();
  }

  // ==========================================
  // 1. OVERVIEW / HUB SCREEN
  // ==========================================
  Widget _buildOverviewHub() {
    List<IpaMinimalPairCategory> filteredList = _allCategories;
    if (_categoryFilterIndex == 1) {
      filteredList = _allCategories
          .where((c) => c.soundType == IpaSoundType.vowel)
          .toList();
    } else if (_categoryFilterIndex == 2) {
      filteredList = _allCategories
          .where((c) => c.soundType == IpaSoundType.consonant)
          .toList();
    }

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: const AppBackButton(),
        title: Text(
          'Luyện Tai Phân Biệt Âm',
          style: Theme.of(context).textTheme.titleMedium!.copyWith(
              fontWeight: FontWeight.bold, color: const Color(0xFF1E293B)),
        ),
      ),
      body: ResponsiveContent(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_loadError!),
                        const SizedBox(height: AppSpace.s8),
                        TextButton(
                          onPressed: () => _loadCategories(forceRefresh: true),
                          child: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Category Filter Tabs
                        _buildCategoryFilterTabs(),
                        const SizedBox(height: AppSpace.s16),

                        // Pairs Count Label
                        Text(
                          '${filteredList.length} cặp âm phân biệt',
                          style:
                              Theme.of(context).textTheme.titleSmall!.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF64748B),
                                    letterSpacing: 0.3,
                                  ),
                        ),
                        const SizedBox(height: 10),

                        // 2-Column Responsive Grid of Minimal Pair Cards
                        LearningGrid(compact: true, children: [
                          for (final pair in filteredList) _buildPairCard(pair),
                        ]),
                        const SizedBox(height: AppSpace.s24),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _buildCategoryFilterTabs() {
    final vowelCount =
        _allCategories.where((c) => c.soundType == IpaSoundType.vowel).length;
    final consonantCount = _allCategories
        .where((c) => c.soundType == IpaSoundType.consonant)
        .length;
    final tabs = [
      'Tất cả',
      'Nguyên âm ($vowelCount cặp)',
      'Phụ âm ($consonantCount cặp)',
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Wrap(
        runSpacing: AppSpace.s8,
        children: tabs.asMap().entries.map((entry) {
          final idx = entry.key;
          final label = entry.value;
          final isSelected = _categoryFilterIndex == idx;

          return GestureDetector(
            onTap: () => setState(() => _categoryFilterIndex = idx),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color:
                    isSelected ? AppColors.of(context).primary : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: isSelected
                        ? AppColors.of(context).primary
                        : const Color(0xFFE2E8F0)),
              ),
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color:
                          isSelected ? Colors.white : const Color(0xFF475569),
                    ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildPairCard(IpaMinimalPairCategory pair) {
    return GestureDetector(
      onTap: () => _startPractice(pair),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Top Amber Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF08A), // amber-200
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFFEAB308)),
              ),
              child: Text(
                pair.soundPairTitle,
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF713F12),
                    ),
              ),
            ),

            // Word pair title (e.g. bad / bed)
            Text(
              pair.wordPairLabel,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
            ),

            // Footer
            Wrap(
              runSpacing: AppSpace.s8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  '${pair.questions.length} CÂU →',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF64748B)),
                ),
                Icon(
                  pair.soundType == IpaSoundType.vowel
                      ? Icons.music_note_rounded
                      : Icons.record_voice_over_outlined,
                  size: AppDimensions.iconExtraSmall,
                  color: const Color(0xFF94A3B8),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 2. PRACTICE ROOM (10 QUESTIONS)
  // ==========================================
  Widget _buildPracticeRoom() {
    final q = _currentQuestion!;
    final totalQ = _activePair!.questions.length;
    final isAnswered = _selectedWord != null;
    final isCorrect = isAnswered && _selectedWord == q.targetWord;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: AppBackButton(onPressed: _backToOverview),
        title: Text(
          _activePair!.soundPairTitle,
          style: Theme.of(context).textTheme.titleMedium!.copyWith(
              fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
        ),
        centerTitle: true,
      ),
      body: ResponsiveContent(
          child: Column(
        children: [
          // Progress Header
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              children: [
                Wrap(
                  runSpacing: AppSpace.s8,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text(
                      'CÂU ${_currentQuestionIndex + 1} / $totalQ',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF475569),
                            letterSpacing: 0.5,
                          ),
                    ),
                    Text(
                      'Đúng: $_correctCount',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF16A34A),
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (_currentQuestionIndex + 1) / totalQ,
                    minHeight: 5,
                    backgroundColor: const Color(0xFFE2E8F0),
                    valueColor: const AlwaysStoppedAnimation(Color(0xFF0F172A)),
                  ),
                ),
              ],
            ),
          ),

          // Main Practice Area
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
              child: Column(
                children: [
                  const SizedBox(height: 10),

                  // Speaker Box
                  _buildSpeakerAudioCard(),
                  const SizedBox(height: AppSpace.s24),

                  // 2 Large Options (Word + IPA)
                  Row(
                    children: [
                      Expanded(
                        child: _buildChoiceCard(
                          word: q.wordA,
                          ipa: q.ipaA,
                          meaning: q.meaningA,
                          targetWord: q.targetWord,
                        ),
                      ),
                      const SizedBox(width: AppSpace.s12),
                      Expanded(
                        child: _buildChoiceCard(
                          word: q.wordB,
                          ipa: q.ipaB,
                          meaning: q.meaningB,
                          targetWord: q.targetWord,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s24),

                  // Example Sentence Reference
                  if (isAnswered && q.exampleSentence.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.format_quote_rounded,
                              size: AppDimensions.iconSmall,
                              color: Color(0xFF64748B)),
                          const SizedBox(width: AppSpace.s8),
                          Expanded(
                            child: Text(
                              q.exampleSentence,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium!
                                  .copyWith(
                                    fontStyle: FontStyle.italic,
                                    color: const Color(0xFF334155),
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Bottom Action Feedback Bar
          if (isAnswered) _buildBottomFeedbackBar(isCorrect, totalQ),
        ],
      )),
    );
  }

  Widget _buildSpeakerAudioCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0xFFE2E8F0),
            offset: Offset(2, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        children: [
          GestureDetector(
            onTap: _playTargetAudio,
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(38),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(
                _isPlayingAudio
                    ? Icons.graphic_eq_rounded
                    : Icons.volume_up_rounded,
                color: Colors.white,
                size: 38,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'BẤM ĐỂ NGHE · RỒI CHỌN TỪ BẠN NGHE ĐƯỢC',
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF475569),
                  letterSpacing: 0.5,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildChoiceCard({
    required String word,
    required String ipa,
    required String meaning,
    required String targetWord,
  }) {
    final isAnswered = _selectedWord != null;
    final isSelected = _selectedWord == word;
    final isTarget = word == targetWord;

    Color bgColor = Colors.white;
    Color borderColor = const Color(0xFFE2E8F0);
    Color textColor = AppTheme.brandTextPrimary;

    if (isAnswered) {
      if (isTarget) {
        bgColor = const Color(0xFFDCFCE7); // green-100
        borderColor = const Color(0xFF16A34A); // green-600
        textColor = const Color(0xFF166534);
      } else if (isSelected) {
        bgColor = const Color(0xFFFEE2E2); // red-100
        borderColor = const Color(0xFFDC2626); // red-600
        textColor = const Color(0xFF991B1B);
      } else {
        bgColor = const Color(0xFFF8FAFC);
        borderColor = const Color(0xFFCBD5E1);
      }
    }

    return Column(
      children: [
        GestureDetector(
          onTap: () => _onSelectOption(word),
          child: Container(
            height: 140,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: borderColor,
                  width: isAnswered && (isTarget || isSelected) ? 2.0 : 1.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  word,
                  style: Theme.of(context).textTheme.headlineSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  ipa,
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isAnswered && isTarget
                            ? const Color(0xFF15803D)
                            : const Color(0xFF4F46E5),
                      ),
                ),
                if (meaning.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    meaning,
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall!
                        .copyWith(color: const Color(0xFF64748B)),
                  ),
                ],
              ],
            ),
          ),
        ),

        // Side-by-side Audio Comparison Button (Appears only after answering)
        if (isAnswered) ...[
          const SizedBox(height: AppSpace.s8),
          ConstrainedBox(
            constraints: const BoxConstraints(
                minHeight: AppDimensions.buttonMinHeight,
                minWidth: double.infinity),
            child: OutlinedButton.icon(
              onPressed: () => _speakWord(word),
              icon: const Icon(Icons.volume_up_rounded,
                  size: AppDimensions.iconExtraSmall, color: Color(0xFF0F172A)),
              label: Text(
                'Nghe từ này',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A)),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                padding: EdgeInsets.zero,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBottomFeedbackBar(bool isCorrect, int totalQ) {
    final q = _currentQuestion!;
    final isLast = _currentQuestionIndex == totalQ - 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: Color(0xFFE2E8F0))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            // Status Indicator & Explanation
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      Icon(
                        isCorrect
                            ? Icons.check_circle_rounded
                            : Icons.cancel_rounded,
                        size: AppDimensions.iconSmall,
                        color: isCorrect
                            ? const Color(0xFF16A34A)
                            : const Color(0xFFDC2626),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isCorrect ? 'CHÍNH XÁC!' : 'CHƯA ĐÚNG!',
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              fontWeight: FontWeight.bold,
                              color: isCorrect
                                  ? const Color(0xFF166534)
                                  : const Color(0xFF991B1B),
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Từ vừa đọc là "${q.targetWord}". Nghe lại cả hai để so sánh.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall!
                        .copyWith(color: const Color(0xFF475569)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.s12),

            // Next Question / View Results Button
            ElevatedButton(
              onPressed: _onNextQuestion,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              ),
              child: Text(
                isLast ? 'XEM KẾT QUẢ' : 'CÂU TIẾP →',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 3. COMPLETION / RESULTS SCREEN
  // ==========================================
  Widget _buildResultScreen() {
    final totalQ = _activePair!.questions.length;
    final percentage = (totalQ > 0) ? (_correctCount / totalQ) : 0.0;

    String feedbackText = 'Tuyệt vời! Tai bạn phân biệt âm này rất chuẩn xác.';
    if (percentage < 0.6) {
      feedbackText =
          'Cặp âm này khá thử thách. Hãy bấm nghe lại các câu còn nhầm bên dưới để luyện tai nhé!';
    } else if (percentage < 0.9) {
      feedbackText =
          'Đã nghe ra phần lớn. Làm lại một lượt nữa để âm ngấm chắc hơn nhé.';
    }

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: AppBackButton(onPressed: _backToOverview),
        title: Text(
          'KẾT QUẢ · ${_activePair!.soundPairTitle.toUpperCase()}',
          style: Theme.of(context).textTheme.titleMedium!.copyWith(
              fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
        ),
      ),
      body: ResponsiveContent(
          child: SingleChildScrollView(
        padding: EdgeInsets.all(
            AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Score Banner Box
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Text(
                    '$_correctCount / $totalQ',
                    style: Theme.of(context).textTheme.displayLarge!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                  ),
                  const SizedBox(height: AppSpace.s8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: percentage,
                      minHeight: 8,
                      backgroundColor: const Color(0xFFE2E8F0),
                      valueColor: AlwaysStoppedAnimation(
                        percentage >= 0.8
                            ? const Color(0xFF16A34A)
                            : const Color(0xFF4F46E5),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.s12),
                  Text(
                    feedbackText,
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium!
                        .copyWith(color: const Color(0xFF475569), height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.s20),

            // Missed Questions Breakdown (CÂU CÒN NHẦM)
            if (_missedQuestions.isNotEmpty) ...[
              Text(
                'CÂU CÒN NHẦM',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0F172A),
                      letterSpacing: 0.5,
                    ),
              ),
              const SizedBox(height: AppSpace.s8),
              ..._missedQuestions.map((item) {
                final q = item['question'] as IpaQuestion;
                final userChoice = item['userChoice'] as String;
                final isA = q.isTargetWordA();
                final correctIpa = isA ? q.ipaA : q.ipaB;

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: Row(
                    children: [
                      // Audio replay
                      IconButton(
                        icon: const Icon(Icons.volume_up_rounded,
                            size: AppDimensions.iconSmall,
                            color: Color(0xFF4F46E5)),
                        onPressed: () => _speakWord(q.targetWord),
                      ),
                      const SizedBox(width: AppSpace.s8),

                      // Correct Word & IPA
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${q.targetWord}  $correctIpa',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF0F172A),
                                  ),
                            ),
                            Text(
                              'BẠN CHỌN: ${userChoice.toUpperCase()}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFFDC2626),
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: AppSpace.s16),
            ],

            // Action Buttons
            ElevatedButton.icon(
              onPressed: () => _startPractice(_activePair!),
              icon: const Icon(Icons.replay_rounded,
                  size: AppDimensions.iconSmall),
              label: Text('LÀM LẠI CẶP NÀY',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                      )),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                elevation: 0,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _backToOverview,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
              ),
              child: Text(
                'CHỌN CẶP ÂM KHÁC',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF334155)),
              ),
            ),
            const SizedBox(height: AppSpace.s20),
          ],
        ),
      )),
    );
  }
}
