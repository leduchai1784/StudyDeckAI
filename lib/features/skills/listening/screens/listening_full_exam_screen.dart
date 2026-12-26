import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../../../services/assessment_service.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/foundation_buttons.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../data/listening_full_exam_repository.dart';
import '../models/listening_full_exam.dart';

/// Narrow media boundary, defaulting to the actual audioplayers implementation.
/// Preparing a source and resuming it are separate so the screen can recheck
/// the current lease and media generation immediately before playback.
abstract interface class ListeningFullExamAudio {
  Stream<Duration> get onDurationChanged;
  Stream<Duration> get onPositionChanged;
  Stream<void> get onPlayerComplete;
  Future<void> prepare(String url);
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
  Future<void> setPlaybackRate(double rate);
}

class _PluginListeningFullExamAudio implements ListeningFullExamAudio {
  final _player = AudioPlayer();
  @override
  Stream<Duration> get onDurationChanged => _player.onDurationChanged;
  @override
  Stream<Duration> get onPositionChanged => _player.onPositionChanged;
  @override
  Stream<void> get onPlayerComplete => _player.onPlayerComplete;
  @override
  Future<void> prepare(String url) => _player.setSource(UrlSource(url));
  @override
  Future<void> resume() => _player.resume();
  @override
  Future<void> stop() => _player.stop();
  @override
  Future<void> dispose() => _player.dispose();
  @override
  Future<void> setPlaybackRate(double rate) => _player.setPlaybackRate(rate);
}

/// This screen never uses the reference catalog's answer fields or legacy
/// client-scored result screen. The server may refuse an unavailable release.
class ListeningFullExamScreen extends StatefulWidget {
  const ListeningFullExamScreen({
    super.key,
    required this.title,
    required this.repository,
    this.audioFactory,
  });
  final String title;
  final ListeningFullExamRepository repository;
  // Optional deterministic media boundary for offline widget regression tests.
  final ListeningFullExamAudio Function()? audioFactory;

  @override
  State<ListeningFullExamScreen> createState() => _ListeningFullExamScreenState();
}

class _ListeningFullExamScreenState extends State<ListeningFullExamScreen> {
  late final _submissionKey = AssessmentService.submissionKey();
  final _answers = <String, String>{};
  Map<String, String>? _frozen;
  ListeningFullExam? _exam;
  ListeningFullReview? _review;
  String? _attempt, _error, _audioError;
  int? _score;
  var _part = 0;
  var _busy = false, _reviewLoading = false;
  var _showTranscript = false, _playing = false;
  bool _audioStarting = false;
  bool _reviewOnlyWrong = false;
  int? _reviewIndex;
  double _playbackRate = 1;
  Duration _position = Duration.zero, _duration = Duration.zero;
  ListeningFullExamAudio? _audio;
  final _mediaSubscriptions = <StreamSubscription<dynamic>>[];
  int _mediaGeneration = 0;

  ListeningFullExamRepository get _repository => widget.repository;
  bool get _current => _repository.lease.isCurrent &&
      _repository.lease.owner != null;

  @override
  void initState() {
    super.initState();
    _repository.lease.scope.addListener(_ownerChanged);
    if (_current) _open();
  }

  @override
  void dispose() {
    _repository.lease.scope.removeListener(_ownerChanged);
    _mediaGeneration++;
    for (final subscription in _mediaSubscriptions) {
      unawaited(subscription.cancel());
    }
    _audio?.dispose();
    super.dispose();
  }

  void _ownerChanged() {
    if (!_current) {
      _stop();
      _answers.clear();
      _frozen = null;
      _exam = null;
      _review = null;
      _attempt = null;
      _score = null;
      _reviewIndex = null;
      _audioError = null;
    }
    if (mounted) setState(() {});
  }

  Future<void> _open() async {
    if (_busy || !_current) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final exam = await _repository.load();
      final attempt = await _repository.begin(_submissionKey);
      _repository.lease.validate(writing: true);
      if (mounted) {
        setState(() {
          _exam = exam;
          _attempt = attempt;
        });
      }
    } catch (_) {
      if (mounted && _current) {
        setState(() => _error =
            'Đề chưa mở chấm trên máy chủ hoặc kết nối chưa sẵn sàng. '
            'Bạn vẫn có thể quay lại để luyện tập tham khảo.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, String> _submitted() => {
        for (final entry in _answers.entries)
          if (entry.value.trim().isNotEmpty) entry.key: entry.value.trim(),
      };

  Future<void> _submit() async {
    final attempt = _attempt;
    if (attempt == null || _busy || !_current || _score != null) return;
    final answers = _frozen ?? Map<String, String>.unmodifiable(_submitted());
    setState(() => _busy = true);
    try {
      if (_frozen == null && answers.length < ListeningFullExam.length) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Nộp đề Listening?'),
            content: Text('Còn ${ListeningFullExam.length - answers.length} câu bỏ trống.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Làm tiếp'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Nộp đề'),
              ),
            ],
          ),
        );
        if (proceed != true) return;
      }
      if (!mounted || !_current) return;
      setState(() {
        _frozen = answers;
        _error = null;
      });
      await _stop();
      final score = await _repository.submit(attempt, answers);
      if (!mounted || !_current) return;
      setState(() {
        _score = score;
        _part = 0;
      });
      await _loadReview();
    } catch (_) {
      if (mounted && _current) {
        setState(() => _error =
            'Chưa xác nhận được điểm. Thử gửi lại cùng lựa chọn; không tạo lượt mới.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadReview() async {
    final exam = _exam;
    final attempt = _attempt;
    final answers = _frozen;
    final score = _score;
    if (!_current || _reviewLoading || exam == null || attempt == null ||
        answers == null || score == null) {
      return;
    }
    setState(() => _reviewLoading = true);
    try {
      final review = await _repository.review(exam, attempt, answers, score);
      if (mounted && _current) setState(() => _review = review);
    } catch (_) {
      // The trusted total stays visible, but no review is inferred.
    } finally {
      if (mounted) setState(() => _reviewLoading = false);
    }
  }

  // Review playback uses only the exact URL in the loaded, validated release,
  // and only after the same-owner, server-validated review has arrived.
  bool get _canPlay => _current &&
      !_busy &&
      (_score == null || (_reviewIndex != null && _review != null));

  Future<void> _stop() async {
    final generation = ++_mediaGeneration;
    final player = _audio;
    _audio = null;
    final subscriptions = List.of(_mediaSubscriptions);
    _mediaSubscriptions.clear();
    if (mounted) {
      setState(() {
        _playing = false;
        _position = Duration.zero;
        _duration = Duration.zero;
      });
    }
    // stop() sets the SDK's desiredState synchronously, before awaiting any
    // stream cancellation, so a delayed source preparation cannot resume.
    final stopping = _stopPlayer(player);
    for (final subscription in subscriptions) {
      // Cancellation must not block the player stop/dispose or a retry.
      // The invalidated generation already rejects every stale event.
      unawaited(subscription.cancel().catchError((Object _) {}));
    }
    await stopping;
    try {
      await player?.dispose().timeout(const Duration(seconds: 1));
    } catch (_) {
      // The player's generation has already been invalidated.
    }
    // Do not update a newer player's state after an asynchronous stop.
    if (mounted && generation == _mediaGeneration) {
      setState(() => _playing = false);
    }
  }

  Future<void> _stopPlayer(ListeningFullExamAudio? player) async {
    try {
      await player?.stop().timeout(const Duration(seconds: 1));
    } catch (_) {
      // Playback must not prevent navigation or submitting answers.
    }
  }

  Future<void> _play(String url) async {
    if (!_canPlay || _audioStarting) return;
    setState(() => _audioStarting = true);
    int? generation;
    ListeningFullExamAudio? player;
    try {
      final part = _part;
      final reviewIndex = _reviewIndex;
      final stopping = _stop();
      final stopGeneration = _mediaGeneration;
      await stopping;
      if (!mounted ||
          !_canPlay ||
          stopGeneration != _mediaGeneration ||
          _part != part ||
          _reviewIndex != reviewIndex ||
          _exam?.sections[_part].audioUrl != url) {
        return;
      }
      final mediaGeneration = ++_mediaGeneration;
      generation = mediaGeneration;
      final next = widget.audioFactory?.call() ?? _PluginListeningFullExamAudio();
      player = next;
      _audio = next;
      bool valid() => mounted &&
          _canPlay &&
          mediaGeneration == _mediaGeneration &&
          identical(_audio, next);
      var completed = false;
      _mediaSubscriptions.addAll([
        next.onDurationChanged.listen((value) {
          if (valid()) setState(() => _duration = value);
        }),
        next.onPositionChanged.listen((value) {
          if (valid()) setState(() => _position = value);
        }),
        next.onPlayerComplete.listen((_) {
          completed = true;
          if (valid()) setState(() => _playing = false);
        }),
      ]);
      setState(() => _audioError = null);
      await next.prepare(url).timeout(const Duration(seconds: 15));
      if (!valid()) return;
      await next.resume().timeout(const Duration(seconds: 5));
      if (!valid()) {
        // Stop the old player, never a replacement belonging to another part.
        try {
          await next.stop().timeout(const Duration(seconds: 1));
        } catch (_) {}
        return;
      }
      await next.setPlaybackRate(_playbackRate).timeout(const Duration(seconds: 2));
      if (valid()) setState(() => _playing = !completed);
    } catch (_) {
      if (mounted && _canPlay && generation == _mediaGeneration) {
        setState(() {
          _playing = false;
          _audioError = 'Không phát được âm thanh gốc. Hãy thử lại.';
        });
        await _stop();
      } else if (player != null) {
        try {
          await player.stop().timeout(const Duration(seconds: 1));
        } catch (_) {}
      }
    } finally {
      if (mounted) setState(() => _audioStarting = false);
    }
  }

  Future<void> _setRate(double rate) async {
    if (!_canPlay) return;
    final previous = _playbackRate;
    final player = _audio;
    final generation = _mediaGeneration;
    setState(() => _playbackRate = rate);
    if (player == null) return;
    try {
      await player.setPlaybackRate(rate).timeout(const Duration(seconds: 2));
    } catch (_) {
      if (mounted && _canPlay && generation == _mediaGeneration &&
          _playbackRate == rate) {
        setState(() => _playbackRate = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không đổi được tốc độ phát.')),
        );
      }
    }
  }

  String _rateLabel(double rate) =>
      rate == 1 ? '1x' : '${rate.toString()}x';

  Future<void> _audioSettings() async {
    if (!_canPlay) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Cài đặt âm thanh',
                          style: Theme.of(context).textTheme.titleLarge),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text('Tốc độ', style: Theme.of(context).textTheme.titleMedium),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final rate in [0.75, 1.0, 1.25, 1.5])
                      ChoiceChip(
                        label: Text(_rateLabel(rate)),
                        selected: _playbackRate == rate,
                        selectedColor: LearnHub.sky,
                        disabledColor: _playbackRate == rate ? LearnHub.sky : null,
                        labelStyle: _playbackRate == rate ?
                            const TextStyle(color: LearnHub.ink) : null,
                        checkmarkColor: _playbackRate == rate ? LearnHub.ink : null,
                        onSelected: _canPlay ? (_) async {
                          await _setRate(rate);
                          if (context.mounted) setSheetState(() {});
                        } : null,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _clock(Duration time) {
    final minutes = time.inMinutes.toString().padLeft(2, '0');
    final seconds = (time.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _audioPanel(ListeningFullSection section) {
    final colors = Theme.of(context).colorScheme;
    final progress = _duration.inMilliseconds > 0
        ? (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0).toDouble()
        : 0.0;
    return _panel([
      Row(
        children: [
          Expanded(
            child: Text('Bản ghi gốc',
                style: Theme.of(context).textTheme.titleMedium),
          ),
          IconButton(
            tooltip: 'Cài đặt âm thanh',
            onPressed: _canPlay ? _audioSettings : null,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      Row(
        children: [
          IconButton(
            tooltip: _playing ? 'Dừng âm thanh' : 'Nghe âm thanh gốc',
            onPressed: !_canPlay || _audioStarting ? null :
                _playing ? _stop : () => _play(section.audioUrl),
            icon: Icon(_playing ? Icons.stop_rounded : Icons.play_arrow_rounded),
          ),
          Expanded(
            child: _audioStarting
                ? const LinearProgressIndicator()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_duration.inMilliseconds > 0) ...[
                        Text('${_clock(_position)} / ${_clock(_duration)}'),
                        LinearProgressIndicator(value: progress),
                      ] else
                        Text(_playing ? 'Đang phát' : 'Nghe âm thanh gốc'),
                    ],
                  ),
          ),
        ],
      ),
      if (_audioError != null)
        Text(_audioError!, style: TextStyle(color: colors.error)),
    ], color: colors.secondaryContainer, compact: true);
  }

  void _switchPart(int index) {
    if (index == _part) return;
    _stop();
    setState(() {
      _part = index;
      _showTranscript = false;
      _audioError = null;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _reviewIndex == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _reviewIndex != null) _backToSummary();
        },
        child: Scaffold(
          appBar: AppBar(
            leading: AppBackButton(
              onPressed: _reviewIndex == null ? null : _backToSummary,
            ),
            title: Text(_score == null ? widget.title :
                _reviewIndex == null ? 'Tổng kết Listening' :
                _reviewOnlyWrong ? 'Ôn câu sai' : 'Xem lại bài'),
          ),
          bottomNavigationBar: _current && _attempt != null && _score == null
              ? SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_error != null) Text(_error!, textAlign: TextAlign.center),
                        SizedBox(
                          width: double.infinity,
                          child: PrimaryButton(
                            label: _frozen == null ? 'Nộp đề' : 'Thử gửi lại',
                            loading: _busy,
                            onPressed: _busy ? null : _submit,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : _current && _reviewIndex != null && _review != null
                  ? SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                        child: SizedBox(
                          width: double.infinity,
                          child: PrimaryButton(
                            label: _reviewIndex! + 1 == _reviewQuestions(_exam!).length
                                ? 'Về tổng kết' : 'Câu tiếp theo',
                            onPressed: _reviewNextAction(),
                          ),
                        ),
                      ),
                    )
                  : null,
          body: ResponsiveContent(
            child: !_current
                ? const Center(child: Text('Cần phiên đăng nhập hiện tại để chấm điểm. Hãy quay lại.'))
                : _exam == null
                    ? _startState()
                    : _score == null
                        ? _practice(_exam!)
                        : _reviewIndex == null
                            ? _result(_exam!, _score!)
                            : _reviewPage(_exam!),
          ),
        ),
      );

  Widget _startState() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) ...[
            Text(_error!),
            const SizedBox(height: 8),
            SecondaryButton(label: 'Thử lại', onPressed: _open),
          ],
        ],
      );

  Widget _parts(ListeningFullExam exam) => Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (var i = 0; i < exam.sections.length; i++)
            ChoiceChip(
              label: Text('Part ${i + 1}'),
              selected: _part == i,
              selectedColor: LearnHub.sky,
              labelStyle: _part == i ? const TextStyle(color: LearnHub.ink) : null,
              checkmarkColor: _part == i ? LearnHub.ink : null,
              onSelected: (_) => _switchPart(i),
            ),
        ],
      );

  Widget _practice(ListeningFullExam exam) {
    final section = exam.sections[_part];
    final count = _submitted().length;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Đã trả lời $count/40 câu'),
          LinearProgressIndicator(value: count / ListeningFullExam.length),
          _parts(exam),
          _audioPanel(section),
        ],
      ),
    );
    final questions = [
      Text(section.title, style: Theme.of(context).textTheme.titleLarge),
      if (section.instruction.isNotEmpty) SelectableText(section.instruction),
      const SizedBox(height: 8),
      for (final question in section.questions) _question(question),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep the player visible during ordinary practice, but allow it to
        // scroll when keyboard or large accessibility text constrains height.
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        if (constraints.maxHeight < 420 || scale > 1.3) {
          return ListView(
            key: PageStorageKey('listening-full-compact-$_part'),
            padding: const EdgeInsets.all(12),
            children: [header, ...questions],
          );
        }
        return Column(
          children: [
            header,
            Expanded(
              child: ListView(
                key: PageStorageKey('listening-full-$_part'),
                padding: const EdgeInsets.all(12),
                children: questions,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _question(ListeningFullQuestion question) => _panel([
        Text('Câu ${question.number}',
            style: Theme.of(context).textTheme.titleMedium),
        SelectableText(question.prompt),
        if (question.options.isEmpty)
          TextFormField(
            key: ValueKey('listening-full-answer-${question.number}'),
            initialValue: _answers[question.id] ?? '',
            maxLength: 120,
            readOnly: _frozen != null || _busy,
            decoration: InputDecoration(labelText: 'Đáp án câu ${question.number}'),
            onChanged: (value) => setState(() => _answers[question.id] = value),
          )
        else
          Wrap(
            spacing: 6,
            children: [
              for (final option in question.options)
                ChoiceChip(
                  key: ValueKey('listening-full-${question.number}-${option.value}'),
                  label: Text(option.label),
                  selected: _answers[question.id] == option.value,
                  selectedColor: LearnHub.sky,
                  disabledColor: _answers[question.id] == option.value ? LearnHub.sky : null,
                  labelStyle: _answers[question.id] == option.value ?
                      const TextStyle(color: LearnHub.ink) : null,
                  checkmarkColor: _answers[question.id] == option.value ? LearnHub.ink : null,
                  onSelected: _frozen != null || _busy
                      ? null
                      : (selected) => setState(() {
                            if (selected) {
                              _answers[question.id] = option.value;
                            } else {
                              _answers.remove(question.id);
                            }
                          }),
                ),
            ],
          ),
      ]);

  List<ListeningFullQuestion> _wrongQuestions(ListeningFullExam exam) {
    final answers = _frozen!;
    final review = _review!;
    return exam.questions.where((question) =>
        answers.containsKey(question.id) &&
        !review.questions[question.id]!.correct).toList();
  }

  List<ListeningFullQuestion> _reviewQuestions(ListeningFullExam exam) =>
      _reviewOnlyWrong ? _wrongQuestions(exam) : exam.questions.toList();

  void _openReview({required bool wrongOnly, int index = 0}) {
    if (!_current || _review == null || _exam == null) return;
    final questions = wrongOnly
        ? _wrongQuestions(_exam!) : _exam!.questions.toList();
    if (index < 0 || index >= questions.length) return;
    _stop();
    setState(() {
      _reviewOnlyWrong = wrongOnly;
      _reviewIndex = index;
      _part = (questions[index].number - 1) ~/ 10;
      _showTranscript = false;
      _audioError = null;
    });
  }

  void _backToSummary() {
    _stop();
    setState(() {
      _reviewIndex = null;
      _showTranscript = false;
      _audioError = null;
    });
  }

  VoidCallback _reviewNextAction() {
    final displayedIndex = _reviewIndex;
    final displayedWrongOnly = _reviewOnlyWrong;
    return () {
      // An old button can still receive a second tap before the next frame.
      // Only the displayed question may advance or stop its audio.
      if (!_current ||
          displayedIndex == null ||
          _reviewIndex != displayedIndex ||
          _reviewOnlyWrong != displayedWrongOnly ||
          _review == null ||
          _exam == null) {
        return;
      }
      final questions = _reviewQuestions(_exam!);
      if (displayedIndex + 1 >= questions.length) {
        _backToSummary();
      } else {
        _openReview(wrongOnly: displayedWrongOnly, index: displayedIndex + 1);
      }
    };
  }

  Widget _result(ListeningFullExam exam, int score) {
    final answers = _frozen!;
    final review = _review;
    final percent = score * 100 / ListeningFullExam.length;
    final percentLabel = percent.toStringAsFixed(percent % 1 == 0 ? 0 : 1);
    final colors = Theme.of(context).colorScheme;
    final incorrect = answers.length - score;
    final blank = ListeningFullExam.length - answers.length;
    final wrong = review == null ? <ListeningFullQuestion>[] : _wrongQuestions(exam);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        _panel([
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Đúng $score/40 câu',
                  style: Theme.of(context).textTheme.headlineSmall),
              Chip(
                label: Text('$percentLabel%', style: const TextStyle(color: LearnHub.ink)),
                backgroundColor: LearnHub.mint,
              ),
            ],
          ),
          LinearProgressIndicator(value: score / ListeningFullExam.length,
              color: LearnHub.green),
          Text.rich(TextSpan(children: [
            TextSpan(text: 'Sai $incorrect', style: TextStyle(color: colors.error)),
            const TextSpan(text: ' • '),
            TextSpan(text: 'Bỏ trống $blank', style: TextStyle(color: colors.onSurfaceVariant)),
          ])),
          Text('Đã trả lời ${answers.length}/40 câu'),
          const Text('Điểm từ máy chủ; không quy đổi band IELTS.'),
        ]),
        if (_reviewLoading) const LinearProgressIndicator(),
        if (!_reviewLoading && review == null) ...[
          const Text('Chưa tải được đáp án. Điểm đã xác nhận vẫn giữ nguyên.'),
          SecondaryButton(label: 'Tải lại đáp án', onPressed: _loadReview),
        ],
        if (review != null) ...[
          Text('Ôn đáp án', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (wrong.isNotEmpty) ...[
            Text('Câu sai (${wrong.length})'),
            const SizedBox(height: 4),
            for (var i = 0; i < wrong.length && i < 3; i++)
              _panel([
                Material(
                  color: Colors.transparent,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Text('${wrong[i].number}'),
                    title: Text(wrong[i].prompt),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _openReview(wrongOnly: true, index: i),
                  ),
                ),
              ], compact: true),
            PrimaryButton(
              label: 'Ôn ${wrong.length} câu sai',
              onPressed: () => _openReview(wrongOnly: true),
            ),
            const SizedBox(height: 8),
          ],
          SecondaryButton(
            label: 'Xem lại tất cả',
            onPressed: () => _openReview(wrongOnly: false),
          ),
          const SizedBox(height: 8),
        ],
        TextButton(
          onPressed: () => Navigator.maybePop(context),
          child: const Text('Về danh sách đề'),
        ),
      ],
    );
  }

  Widget _reviewPage(ListeningFullExam exam) {
    final questions = _reviewQuestions(exam);
    final index = _reviewIndex!;
    final question = questions[index];
    final answer = _frozen![question.id];
    final row = _review!.questions[question.id]!;
    final section = exam.sections[_part];
    return ListView(
      key: ValueKey('listening-review-${question.id}'),
      padding: const EdgeInsets.all(12),
      children: [
        Text('${index + 1}/${questions.length}'),
        LinearProgressIndicator(value: (index + 1) / questions.length),
        const SizedBox(height: 12),
        _reviewQuestion(question, row, answer),
        _audioPanel(section),
        TextButton(
          onPressed: () => setState(() => _showTranscript = !_showTranscript),
          child: Text(_showTranscript ? 'Ẩn bản chép lời' : 'Xem bản chép lời'),
        ),
        if (_showTranscript) _panel([SelectableText(_review!.transcripts[section.id]!)]),
        const Text('Điểm lượt gốc không thay đổi.'),
      ],
    );
  }

  Widget _reviewQuestion(ListeningFullQuestion question,
      ListeningFullReviewRow row, String? answer) {
    final colors = Theme.of(context).colorScheme;
    final answerKnown = question.options.any((option) => option.value == row.answer);
    final selectionKnown = question.options.any((option) => option.value == answer);
    Widget answerTile(String label, {bool? correct}) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: correct == null ? colors.surfaceContainer :
                correct ? LearnHub.mint : colors.errorContainer,
            border: Border.all(color: correct == null ? colors.outline :
                correct ? LearnHub.green : colors.error),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              if (correct != null) ...[
                Icon(correct ? Icons.check_circle_outline : Icons.cancel_outlined,
                    color: correct ? LearnHub.ink : colors.onErrorContainer,
                    semanticLabel: correct ? 'Đúng' : 'Sai'),
                const SizedBox(width: 8),
              ],
              Expanded(child: Text(label, style: TextStyle(
                color: correct == null ? colors.onSurface :
                    correct ? LearnHub.ink : colors.onErrorContainer,
              ))),
            ],
          ),
        );
    return _panel([
      Text('Part ${_part + 1} · Câu ${question.number}',
          style: Theme.of(context).textTheme.titleSmall),
      Text(question.prompt, style: Theme.of(context).textTheme.titleMedium),
      if (answer == null) answerTile('Bỏ trống'),
      if (question.options.isNotEmpty) ...[
        for (final option in question.options)
          answerTile(option.label,
              correct: option.value == answer
                  ? row.correct
                  : !row.correct && option.value == row.answer ? true : null),
        if (answer != null && !selectionKnown)
          answerTile('Bạn trả lời: $answer', correct: row.correct),
        if (!answerKnown && !row.correct)
          answerTile('Đáp án: ${row.answer}', correct: true),
      ] else ...[
        if (answer != null)
          answerTile('Bạn trả lời: $answer', correct: row.correct),
        if (!row.correct)
          answerTile('Đáp án: ${row.answer}', correct: true),
      ],
      if (row.explanation.isNotEmpty) Text(row.explanation),
    ]);
  }

  Widget _panel(List<Widget> children, {Color? color, bool compact = false}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: EdgeInsets.all(compact ? 8 : 14),
        decoration: LearnHub.surface(context, color: color),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: compact ? 4 : 8,
          children: children,
        ),
      );
}
