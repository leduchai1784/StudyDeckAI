import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/routes/study_time_tracking.dart';
import '../../../app/theme.dart';
import '../../../services/tts_service.dart';
import '../../../shared/widgets/learn_hub.dart';

/// Original, local StudyDeck practice material, with no external source or
/// model-generated learner result. A civil-date rotation keeps it stable
/// throughout the day (including DST changes).
class HomeSituation {
  const HomeSituation({
    required this.id,
    required this.title,
    required this.phrase,
    required this.translation,
  });

  final String id;
  final String title;
  final String phrase;
  final String translation;
  static const source = 'StudyDeck AI tự biên soạn';

  static const examples = [
    HomeSituation(
      id: 'studydeck-situation-restaurant-v1',
      title: 'Gọi món',
      phrase: 'I’d like the chicken, please.',
      translation: 'Cho tôi món gà, làm ơn.',
    ),
    HomeSituation(
      id: 'studydeck-situation-directions-v1',
      title: 'Hỏi đường',
      phrase: 'Could you show me the way to the station?',
      translation: 'Bạn có thể chỉ đường đến nhà ga cho tôi được không?',
    ),
    HomeSituation(
      id: 'studydeck-situation-coffee-v1',
      title: 'Gọi đồ uống',
      phrase: 'Could I have a coffee with milk, please?',
      translation: 'Cho tôi một ly cà phê với sữa, được không?',
    ),
    HomeSituation(
      id: 'studydeck-situation-meeting-v1',
      title: 'Hẹn giờ',
      phrase: 'Does three o’clock work for you?',
      translation: 'Ba giờ có tiện cho bạn không?',
    ),
  ];

  static HomeSituation forDate(DateTime date) {
    final civilDay = DateTime.utc(date.year, date.month, date.day);
    final days = civilDay.difference(DateTime.utc(2026, 1, 1)).inDays;
    return examples[days % examples.length];
  }

  List<HomeSituation> get choices {
    final index = examples.indexOf(this);
    final distractors = [
      examples[(index + 1) % examples.length],
      examples[(index + 2) % examples.length],
    ];
    // The correct position changes with the example, without random reshuffle.
    return [...distractors]..insert(index % 3, this);
  }
}

/// The card teaches a single everyday phrase and offers a self-contained
/// recall question. Neither viewing nor answering creates a skill score,
/// completion receipt, or learner-history record.
class HomeSituationCard extends StatefulWidget {
  const HomeSituationCard({
    super.key,
    this.now,
    this.playback,
    this.onOpen,
  });

  final DateTime Function()? now;
  final Future<void> Function(String)? playback;
  final Future<void> Function(Future<void> Function())? onOpen;

  @override
  State<HomeSituationCard> createState() => _HomeSituationCardState();
}

class _HomeSituationCardState extends State<HomeSituationCard> {
  bool _playing = false;
  bool _opening = false;
  String? _errorFor;

  Future<void> _listen(HomeSituation situation) async {
    if (_playing) return;
    setState(() {
      _playing = true;
      _errorFor = null;
    });
    try {
      await (widget.playback ?? TtsService().speakAndWait)(situation.phrase);
    } catch (_) {
      if (mounted) setState(() => _errorFor = situation.id);
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  Future<void> _practice(HomeSituation situation) async {
    if (_opening) return;
    _opening = true;
    try {
      Future<void> open() async {
        if (!mounted) return;
        await showModalBottomSheet<void>(
          context: context,
          // Home is a nested shell branch; the account's study observer is
          // attached to the root Navigator, not the branch Navigator.
          useRootNavigator: true,
          routeSettings: activeStudyRouteSettings,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => _SituationPractice(situation: situation),
        );
      }

      final onOpen = widget.onOpen;
      if (onOpen == null) {
        await open();
      } else {
        await onOpen(open);
      }
    } finally {
      _opening = false;
    }
  }

  @override
  void dispose() {
    if (_playing && widget.playback == null) {
      unawaited(TtsService().stop());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final situation = HomeSituation.forDate(
      (widget.now ?? DateTime.now)(),
    );
    final type = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return DecoratedBox(
      decoration: LearnHub.surface(context),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.chat_bubble_outline),
                const SizedBox(width: AppSpace.s8),
                Expanded(
                  child: Text('Tình huống hôm nay', style: type.titleMedium),
                ),
                IconButton(
                  tooltip: _playing ? 'Đang phát câu' : 'Nghe câu tiếng Anh',
                  onPressed: _playing ? null : () => _listen(situation),
                  icon: Icon(
                    _playing ? Icons.volume_down_outlined : Icons.volume_up_outlined,
                  ),
                ),
              ],
            ),
            Text(situation.title, style: type.labelLarge),
            const SizedBox(height: AppSpace.s8),
            Text(situation.phrase, style: type.titleMedium),
            const SizedBox(height: AppSpace.s4),
            Text(
              situation.translation,
              style: type.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
            ),
            if (_errorFor == situation.id) ...[
              const SizedBox(height: AppSpace.s8),
              Semantics(
                liveRegion: true,
                child: Text(
                  'Chưa phát được âm thanh. Hãy thử lại.',
                  style: type.bodySmall?.copyWith(color: colors.error),
                ),
              ),
            ],
            const SizedBox(height: AppSpace.s12),
            HubAction(
              'Luyện tình huống',
              secondary: true,
              onPressed: () => _practice(situation),
            ),
          ],
        ),
      ),
    );
  }
}

class _SituationPractice extends StatefulWidget {
  const _SituationPractice({required this.situation});
  final HomeSituation situation;

  @override
  State<_SituationPractice> createState() => _SituationPracticeState();
}

class _SituationPracticeState extends State<_SituationPractice> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final situation = widget.situation;
    final type = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final answered = _selected != null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Luyện tình huống', style: type.titleLarge),
            const SizedBox(height: AppSpace.s8),
            Text(situation.title, style: type.labelLarge),
            const SizedBox(height: AppSpace.s12),
            Text('Chọn câu tiếng Anh phù hợp', style: type.bodyMedium),
            Text(situation.translation, style: type.titleMedium),
            const SizedBox(height: AppSpace.s16),
            for (final choice in situation.choices) ...[
              _SituationChoice(
                choice: choice,
                correct: answered && choice.id == situation.id,
                wrong: answered &&
                    choice.id == _selected &&
                    choice.id != situation.id,
                onTap: answered
                    ? null
                    : () => setState(() => _selected = choice.id),
              ),
              const SizedBox(height: AppSpace.s8),
            ],
            if (answered) ...[
              HubAction('Xong', onPressed: () => Navigator.of(context).pop()),
              TextButton(
                onPressed: () => setState(() => _selected = null),
                child: const Text('Luyện lại'),
              ),
            ],
            Text(
              '${HomeSituation.source} · Không tính điểm kỹ năng',
              style: type.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _SituationChoice extends StatelessWidget {
  const _SituationChoice({
    required this.choice,
    required this.correct,
    required this.wrong,
    required this.onTap,
  });

  final HomeSituation choice;
  final bool correct;
  final bool wrong;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final background = correct
        ? LearnHub.mint
        : wrong
            ? colors.errorContainer
            : colors.surface;
    final foreground = correct
        ? LearnHub.ink
        : wrong
            ? colors.onErrorContainer
            : colors.onSurface;
    final border = correct
        ? LearnHub.ink
        : wrong
            ? colors.error
            : colors.outline;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: correct
          ? 'Đáp án đúng'
          : wrong
              ? 'Đáp án đã chọn chưa đúng'
              : null,
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          side: BorderSide(color: border, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      choice.phrase,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: foreground,
                          ),
                    ),
                  ),
                  if (correct || wrong) ...[
                    const SizedBox(width: AppSpace.s8),
                    Icon(
                      correct ? Icons.check_circle_outline : Icons.cancel_outlined,
                      color: foreground,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
