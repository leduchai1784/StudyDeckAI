import '../../../../app/routes/study_time_tracking.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../services/tts_service.dart';
import '../models/speaking_model.dart';
import '../data/speaking_mock_data.dart';
import 'speaking_practice_screen.dart';
import '../../../../shared/widgets/app_back_button.dart';

class SpeakingRouletteScreen extends StatefulWidget {
  const SpeakingRouletteScreen({super.key});

  @override
  State<SpeakingRouletteScreen> createState() => _SpeakingRouletteScreenState();
}

class _SpeakingRouletteScreenState extends State<SpeakingRouletteScreen> {
  int _selectedPartIndex = 0; // 0: All, 1: Part 1, 2: Part 2, 3: Part 3
  late SpeakingRouletteCard _currentCard;
  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    _currentCard = SpeakingMockData.rouletteCards.first;
  }

  void _spinTheDeck() {
    const allCards = SpeakingMockData.rouletteCards;
    List<SpeakingRouletteCard> pool = allCards;

    if (_selectedPartIndex == 1) {
      pool = allCards.where((c) => c.part == SpeakingPart.part1).toList();
    } else if (_selectedPartIndex == 2) {
      pool = allCards.where((c) => c.part == SpeakingPart.part2).toList();
    } else if (_selectedPartIndex == 3) {
      pool = allCards.where((c) => c.part == SpeakingPart.part3).toList();
    }

    if (pool.isEmpty) pool = allCards;

    // Pick random card different from current if possible
    SpeakingRouletteCard nextCard;
    if (pool.length > 1) {
      do {
        nextCard = pool[_random.nextInt(pool.length)];
      } while (nextCard.id == _currentCard.id);
    } else {
      nextCard = pool.first;
    }

    setState(() {
      _currentCard = nextCard;
    });
  }

  void _showVocabDetail(SpeakingVocabItem vocab) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.of(context).primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.menu_book_rounded,
                  color: AppColors.of(context).primary,
                  size: AppDimensions.iconSmall),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vocab.word,
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface),
                  ),
                  Text(
                    '${vocab.ipa} • ${vocab.type}',
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.volume_up_rounded,
                  color: AppColors.of(context).primary),
              onPressed: () => TtsService().speak(vocab.word),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nghĩa tiếng Việt:',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurfaceVariant)),
            const SizedBox(height: 3),
            Text(
              vocab.meaning,
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.of(context).onSurface),
            ),
            const SizedBox(height: AppSpace.s12),
            Text('Ví dụ ngữ cảnh IELTS:',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurfaceVariant)),
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.of(context).surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: AppColors.of(context).outline, width: 1.5),
              ),
              child: Text(
                vocab.example,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    fontStyle: FontStyle.italic,
                    color: AppColors.of(context).onSurface,
                    height: 1.35),
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.of(context).primary,
              foregroundColor: AppColors.of(context).onPrimary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)),
            ),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Speaking Roulette',
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
            ),
            Text(
              'Bốc thẻ ngẫu nhiên & phản xạ',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .copyWith(color: AppColors.of(context).onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.casino_rounded,
                color: AppColors.of(context).primary),
            tooltip: 'Bốc thẻ khác',
            onPressed: _spinTheDeck,
          ),
        ],
      ),
      body: ResponsiveContent(
          child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Part Selector Tabs
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.of(context).surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  _buildPartTab('Tất cả', 0),
                  _buildPartTab('Part 1', 1),
                  _buildPartTab('Part 2', 2),
                  _buildPartTab('Part 3', 3),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.s16),

            // 2. Interactive 3D Card Display
            _buildRouletteCardWidget(),
            const SizedBox(height: 18),

            // 3. Action: Spin Again Button
            ElevatedButton.icon(
              onPressed: _spinTheDeck,
              icon: const Icon(Icons.casino_rounded,
                  size: AppDimensions.iconSmall),
              label: Text(
                'Bốc Thẻ Câu Hỏi Khác 🎲',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium!
                    .copyWith(fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onPrimary),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.of(context).primary,
                foregroundColor: AppColors.of(context).onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                elevation: 1,
              ),
            ),
            const SizedBox(height: 36),
          ],
        ),
      )),
    );
  }

  Widget _buildPartTab(String label, int index) {
    final isSelected = _selectedPartIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedPartIndex = index;
          });
          _spinTheDeck();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.of(context).surface : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            boxShadow: isSelected
                ? [
                    AppColors.cardShadow,
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected
                      ? AppColors.of(context).primary
                      : AppColors.of(context).onSurfaceVariant,
                ),
          ),
        ),
      ),
    );
  }

  Widget _buildRouletteCardWidget() {
    Color badgeColor = AppColors.of(context).primaryContainer;
    Color badgeTextColor = AppColors.of(context).onPrimaryContainer;
    String partLabel = 'PART 1 INTERVIEW';

    if (_currentCard.part == SpeakingPart.part2) {
      badgeColor = const Color(0xFFFEF3C7);
      badgeTextColor = const Color(0xFF92400E);
      partLabel = 'PART 2 CUE CARD';
    } else if (_currentCard.part == SpeakingPart.part3) {
      badgeColor = const Color(0xFFFEE2E2);
      badgeTextColor = const Color(0xFFB91C1C);
      partLabel = 'PART 3 DISCUSSION';
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      transitionBuilder: (child, animation) {
        return ScaleTransition(scale: animation, child: child);
      },
      child: Container(
        key: ValueKey(_currentCard.id),
        decoration: BoxDecoration(
          color: AppColors.of(context).surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.of(context).outline, width: 1.5),
          boxShadow: const [
            AppColors.cardShadow,
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Part Badge, Topic Name, and Audio button
            Row(
              children: [
                Flexible(
                  flex: 2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: badgeColor,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      partLabel,
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: badgeTextColor,
                          ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.s8),
                Expanded(
                  flex: 2,
                  child: Text(
                    _currentCard.topicName,
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.of(context).onSurfaceVariant),
                  ),
                ),
                InkWell(
                  onTap: () => TtsService().speak(_currentCard.question),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(Icons.volume_up_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: AppColors.of(context).primary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Question (Hero Flashcard Content)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 80),
              child: Text(
                _currentCard.question,
                style: Theme.of(context).textTheme.titleLarge!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface,
                      height: 1.4,
                    ),
              ),
            ),
            const SizedBox(height: 18),

            // Quick Assistance Chips (Progressive Disclosure)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_currentCard.cuePoints.isNotEmpty)
                  ActionChip(
                    avatar: const Icon(Icons.lightbulb_outline_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: Color(0xFF92400E)),
                    label: Text('Gợi ý ý (${_currentCard.cuePoints.length})',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            color: const Color(0xFF92400E))),
                    backgroundColor: const Color(0xFFFFFBEB),
                    side: const BorderSide(color: Color(0xFFFDE68A)),
                    onPressed: _showCuePointsModal,
                  ),
                if (_currentCard.contextualVocab.isNotEmpty)
                  ActionChip(
                    avatar: Icon(Icons.menu_book_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: AppColors.of(context).primary),
                    label: Text(
                        'Từ vựng (${_currentCard.contextualVocab.length})',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: AppColors.of(context).onPrimaryContainer)),
                    backgroundColor: AppColors.of(context).primaryContainer,
                    side: BorderSide(color: AppColors.of(context).outline),
                    onPressed: _showVocabListModal,
                  ),
                if (_currentCard.sampleAnswer.isNotEmpty)
                  ActionChip(
                    avatar: const Icon(Icons.auto_awesome_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: Color(0xFF166534)),
                    label: Text('Bài mẫu Band 8.0',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            color: const Color(0xFF166534))),
                    backgroundColor: const Color(0xFFF0FDF4),
                    side: const BorderSide(color: Color(0xFFBBF7D0)),
                    onPressed: _showSampleAnswerModal,
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.s20),

            // Primary Action Button: Luyện nói ngay
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  final topic = SpeakingTopic(
                    id: 'roulette_${_currentCard.id}',
                    quarter: 'Q3-2026',
                    title: _currentCard.topicName,
                    titleVi: _currentCard.topicName,
                    categoryTag: 'society_tech',
                    bandTarget: 'Band 7.0+',
                    questions: [
                      SpeakingQuestion(
                        id: _currentCard.id,
                        part: _currentCard.part,
                        questionText: _currentCard.question,
                        ideaHints: _currentCard.cuePoints,
                        usefulVocab: _currentCard.contextualVocab,
                        sampleAnswerBand8: _currentCard.sampleAnswer,
                      ),
                    ],
                  );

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
                    size: AppDimensions.iconExtraSmall),
                label: Text('Luyện Trả Lời Với AI',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).onPrimary,
                        )),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.of(context).primary,
                  foregroundColor: AppColors.of(context).onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button)),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCuePointsModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
        decoration: BoxDecoration(
          color: AppColors.of(context).surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AppColors.of(context).outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Wrap(
              runSpacing: AppSpace.s8,
              children: [
                const Icon(Icons.lightbulb_rounded,
                    size: AppDimensions.iconSmall, color: Color(0xFFD97706)),
                const SizedBox(width: AppSpace.s8),
                Text(
                  'Gợi ý triển khai ý tưởng',
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            ..._currentCard.cuePoints.map((point) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('• ',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall!
                              .copyWith(
                                  color: AppColors.of(context).primary,
                                  fontWeight: FontWeight.bold)),
                      Expanded(
                        child: Text(point,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium!
                                .copyWith(
                                    color: AppColors.of(context).onSurface,
                                    height: 1.35)),
                      ),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }

  void _showVocabListModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
        decoration: BoxDecoration(
          color: AppColors.of(context).surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AppColors.of(context).outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Wrap(
              runSpacing: AppSpace.s8,
              children: [
                Icon(Icons.menu_book_rounded,
                    size: AppDimensions.iconSmall,
                    color: AppColors.of(context).primary),
                const SizedBox(width: AppSpace.s8),
                Text(
                  'Từ vựng ngữ cảnh (Chạm để xem chi tiết)',
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _currentCard.contextualVocab.map((vocab) {
                return ActionChip(
                  avatar: Icon(Icons.search_rounded,
                      size: AppDimensions.iconExtraSmall,
                      color: AppColors.of(context).primary),
                  label: Text('${vocab.word}: ${vocab.meaning}',
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: AppColors.of(context).onPrimaryContainer)),
                  backgroundColor: AppColors.of(context).primaryContainer,
                  side: BorderSide(color: AppColors.of(context).outline),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _showVocabDetail(vocab);
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  void _showSampleAnswerModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
        decoration: BoxDecoration(
          color: AppColors.of(context).surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AppColors.of(context).outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Wrap(
              runSpacing: AppSpace.s8,
              children: [
                const Icon(Icons.auto_awesome_rounded,
                    size: AppDimensions.iconSmall, color: Color(0xFF16A34A)),
                const SizedBox(width: AppSpace.s8),
                Text(
                  'Câu trả lời mẫu Band 8.0+',
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Text(
                _currentCard.sampleAnswer,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: const Color(0xFF166534), height: 1.45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
