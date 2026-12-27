import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../app/routes/study_time_tracking.dart';
import '../../../../app/theme.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../../../../services/tts_service.dart';
import '../data/speaking_mock_data.dart';
import '../models/speaking_model.dart';
import '../services/speaking_completion_store.dart';
import '../services/speaking_mode_progress_controller.dart';
import '../widgets/speaking_mode_progress_bar.dart';
import 'speaking_practice_screen.dart';

class SpeakingRouletteScreen extends StatefulWidget {
  const SpeakingRouletteScreen({super.key});

  @override
  State<SpeakingRouletteScreen> createState() => _SpeakingRouletteScreenState();
}

class _SpeakingRouletteScreenState extends State<SpeakingRouletteScreen> {
  static const _labels = ['Tất cả', 'Part 1', 'Part 2', 'Part 3'];
  final _random = Random();
  int _selectedPart = 0;
  SpeakingRouletteCard _card = SpeakingMockData.rouletteCards.first;
  bool _launching = false;
  int _audioToken = 0;
  bool _audioActive = false;
  final _progress = SpeakingModeProgressController<Set<String>>(
      (lease) => SpeakingCompletionStore(expectedLease: lease)
          .readVerifiedRoulettePromptIds());

  @override
  void initState() {
    super.initState();
    _progress.addListener(_progressChanged);
    unawaited(_progress.refresh());
  }

  void _progressChanged() {
    if (mounted) setState(() {});
  }

  List<SpeakingRouletteCard> get _pool => _selectedPart == 0
      ? SpeakingMockData.rouletteCards
      : SpeakingMockData.rouletteCards
          .where((card) => card.part.index == _selectedPart - 1)
          .toList();

  // Draw from the actual selected pool, never silently fall back to another Part.
  void _selectPart(int index) {
    if (index == _selectedPart || _launching) return;
    unawaited(_stopAudio());
    setState(() {
      _selectedPart = index;
      final pool = _pool;
      if (pool.isNotEmpty && !pool.any((c) => c.id == _card.id)) {
        _card = pool[_random.nextInt(pool.length)];
      }
    });
  }

  void _draw() {
    if (_launching) return;
    final alternatives = _pool.where((c) => c.id != _card.id).toList();
    if (alternatives.isEmpty) return;
    unawaited(_stopAudio());
    setState(() => _card = alternatives[_random.nextInt(alternatives.length)]);
  }

  Future<void> _stopAudio() async {
    final wasActive = _audioActive;
    _audioToken++;
    _audioActive = false;
    if (wasActive) await TtsService().stop();
  }

  Future<void> _speak(String value) async {
    final token = ++_audioToken;
    if (_audioActive) await TtsService().stop();
    if (!mounted || token != _audioToken || _launching) return;
    _audioActive = true;
    try {
      await TtsService().speakAndWait(value);
    } catch (_) {
      if (mounted && token == _audioToken) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chưa phát được âm thanh. Hãy thử lại.')),
        );
      }
    } finally {
      if (token == _audioToken) _audioActive = false;
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    unawaited(_stopAudio());
    super.dispose();
  }

  Future<void> _practice() async {
    if (_launching || _pool.isEmpty) return;
    final card = _card;
    final launchLease = UserScope.instance.capture();
    setState(() => _launching = true);
    try {
      await _stopAudio();
      if (!mounted || !launchLease.isCurrent ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final topic = SpeakingTopic(
        id: 'roulette_${card.id}',
        quarter: 'Q3-2026',
        title: card.topicName,
        titleVi: card.topicName,
        categoryTag: 'society_tech',
        bandTarget: 'Tham khảo',
        tagLabel: 'LUYỆN TẬP',
        partNumber: card.part == SpeakingPart.part1 ? 1 : 2,
        questions: [
          SpeakingQuestion(
            id: card.id,
            part: card.part,
            questionText: card.question,
            ideaHints: card.cuePoints,
            usefulVocab: card.contextualVocab,
            sampleAnswerBand8: card.sampleAnswer,
            audioDurationSeconds: switch (card.part) {
              SpeakingPart.part1 => 30,
              SpeakingPart.part2 => 120,
              SpeakingPart.part3 => 45,
            },
          ),
        ],
      );
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          settings: activeStudyRouteSettings,
          builder: (_) => SpeakingPracticeScreen(
              topic: topic, launchLease: launchLease),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _launching = false);
        await _progress.refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final pool = _pool;
    final confirmedIds = _progress.value;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Vòng quay chủ đề'),
      ),
      backgroundColor: AppColors.backgroundOf(context),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSpace.pageWidth),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  key: const ValueKey('roulette-practice'),
                  onPressed: pool.isEmpty || _launching ? null : _practice,
                  icon: const Icon(Icons.mic_none_rounded),
                  label: const Text('Luyện trả lời', textAlign: TextAlign.center),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: LearnHub.green,
                    foregroundColor: LearnHub.ink,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: ResponsiveContent(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: colors.surfaceContainerHighest,
                ),
                child: LayoutBuilder(builder: (context, constraints) {
                  final columns =
                      MediaQuery.textScalerOf(context).scale(14) > 19 ? 2 : 4;
                  final width = (constraints.maxWidth - (columns - 1) * 4) /
                      columns;
                  return Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < _labels.length; i++)
                        SizedBox(width: width, child: _tab(i)),
                    ],
                  );
                }),
              ),
              const SizedBox(height: 12),
              Text(
                pool.length == 1 && _selectedPart != 0
                    ? '1 thẻ trong ${_labels[_selectedPart]}'
                    : '${pool.length} thẻ hiện có',
                style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
              if (pool.isNotEmpty) ...[
                const SizedBox(height: 8),
                SpeakingModeProgressBar(
                  key: const ValueKey('roulette-pool-progress'),
                  label: 'Thẻ đã xác nhận',
                  completed: confirmedIds == null
                      ? null
                      : pool.where((card) => confirmedIds.contains(card.id)).length,
                  total: pool.length,
                ),
                if (_progress.error)
                  TextButton(
                    onPressed: _progress.refresh,
                    child: const Text('Thử lại tiến độ'),
                  ),
              ],
              const SizedBox(height: 12),
              if (pool.isEmpty)
                const Text('Chưa có thẻ trong bộ lọc này.')
              else
                _questionCard(),
              const SizedBox(height: 16),
              ElevatedButton(
                key: const ValueKey('roulette-draw'),
                onPressed: pool.length > 1 && !_launching ? _draw : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.surface,
                  foregroundColor: colors.onSurface,
                  disabledBackgroundColor: colors.surfaceContainerHighest,
                  disabledForegroundColor: colors.onSurfaceVariant,
                  side: BorderSide(color: colors.outline),
                  elevation: 0,
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                ),
                child: const Text('Bốc thẻ khác'),
              ),
              if (pool.length == 1)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text('Chỉ có 1 thẻ trong bộ lọc này.',
                      textAlign: TextAlign.center,
                      style: text.bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(int index) {
    final selected = _selectedPart == index;
    final colors = AppColors.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: _launching ? null : () => _selectPart(index),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? colors.surface : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(_labels[index],
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: selected ? colors.onSurface : colors.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  )),
        ),
      ),
    );
  }

  Widget _questionCard() {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final card = _card;
    final badge = switch (card.part) {
      SpeakingPart.part1 => LearnHub.sky,
      SpeakingPart.part2 => LearnHub.gold,
      SpeakingPart.part3 => LearnHub.peach,
    };
    return Container(
      decoration: LearnHub.surface(context, radius: AppRadius.card),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: badge,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text('PART ${card.part.index + 1}',
                style: text.labelMedium
                    ?.copyWith(color: LearnHub.ink, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 10),
          Text(card.topicName, style: text.bodySmall?.copyWith(
              color: colors.onSurfaceVariant)),
          const SizedBox(height: 8),
          Text(card.question, key: const ValueKey('roulette-question'),
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _speak(card.question),
              icon: const Icon(Icons.volume_up_rounded, size: 18),
              label: const Text('Nghe câu hỏi'),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (card.cuePoints.isNotEmpty)
                _chip('Gợi ý (${card.cuePoints.length})', LearnHub.gold,
                    () => _showHints(card)),
              if (card.contextualVocab.isNotEmpty)
                _chip('Từ vựng (${card.contextualVocab.length})', LearnHub.sky,
                    () => _showVocabulary(card)),
              if (card.sampleAnswer.isNotEmpty)
                _chip('Bài mẫu', LearnHub.mint, () => _showSample(card)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color background, VoidCallback onTap) {
    return ActionChip(
      label: Text(label, style: const TextStyle(color: LearnHub.ink)),
      backgroundColor: background,
      side: const BorderSide(color: LearnHub.ink),
      onPressed: onTap,
    );
  }

  Future<void> _sheet(String title, List<Widget> children,
      {String? subtitle}) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: 0.68,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(title,
                        style: Theme.of(sheetContext).textTheme.titleLarge)),
                    IconButton(
                      tooltip: 'Đóng',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(sheetContext),
                    ),
                  ],
                ),
                if (subtitle != null) Text(subtitle,
                    style: Theme.of(sheetContext).textTheme.bodySmall),
                const SizedBox(height: 10),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await _stopAudio();
  }

  void _showHints(SpeakingRouletteCard card) {
    _sheet('Gợi ý trả lời', [
      for (var i = 0; i < card.cuePoints.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                  color: LearnHub.sky, borderRadius: BorderRadius.circular(6)),
              child: Text('${i + 1}', style: const TextStyle(color: LearnHub.ink)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(card.cuePoints[i])),
          ]),
        ),
    ], subtitle: card.topicName);
  }

  void _showVocabulary(SpeakingRouletteCard card) {
    _sheet('Từ vựng ngữ cảnh', [
      for (final word in card.contextualVocab)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: HubTile(
            icon: Icons.menu_book_rounded,
            title: word.word,
            description: word.meaning,
            tint: LearnHub.sky,
            onTap: () => _showWord(word),
          ),
        ),
    ], subtitle: '${card.contextualVocab.length} từ/cụm từ trong thẻ');
  }

  void _showWord(SpeakingVocabItem word) {
    _sheet(word.word, [
      Text('${word.ipa} · ${word.type}',
          style: AppTheme.ipaStyle(context: context, fontSize: 15,
              color: AppColors.of(context).onSurfaceVariant,
              fontWeight: FontWeight.normal)),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => _speak(word.word),
        icon: const Icon(Icons.volume_up_rounded),
        label: const Text('Nghe phát âm'),
      ),
      const SizedBox(height: 14),
      Text('Nghĩa', style: Theme.of(context).textTheme.titleMedium),
      Text(word.meaning),
      const SizedBox(height: 18),
      Text('Ví dụ', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: LearnHub.surface(context, depth: 0),
        child: Text(word.example),
      ),
    ]);
  }

  void _showSample(SpeakingRouletteCard card) {
    _sheet('Câu trả lời mẫu', [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: LearnHub.surface(context, depth: 0),
        child: Text(card.sampleAnswer),
      ),
    ], subtitle: 'Tham khảo, không phải band được chấm');
  }
}
