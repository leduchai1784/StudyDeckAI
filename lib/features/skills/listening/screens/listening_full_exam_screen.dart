import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../../../services/assessment_service.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/foundation_buttons.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../data/listening_full_exam_repository.dart';
import '../models/listening_full_exam.dart';

/// This screen never uses the reference catalog's answer fields or legacy
/// client-scored result screen. The server may refuse an unavailable release.
class ListeningFullExamScreen extends StatefulWidget {
  const ListeningFullExamScreen({
    super.key,
    required this.title,
    required this.repository,
  });
  final String title;
  final ListeningFullExamRepository repository;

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
  var _onlyIncorrect = false, _showTranscript = false, _playing = false;
  bool _audioStarting = false;
  AudioPlayer? _audio;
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

  Future<void> _stop() async {
    _mediaGeneration++;
    try {
      await _audio?.stop().timeout(const Duration(seconds: 1));
    } catch (_) {
      // Playback must not prevent navigation or submitting answers.
    }
    if (mounted) setState(() => _playing = false);
  }

  Future<void> _play(String url) async {
    if (!_current || _busy || _score != null || _audioStarting) return;
    setState(() => _audioStarting = true);
    try {
      await _stop();
      if (!mounted || !_current || _exam?.sections[_part].audioUrl != url) return;
      final generation = ++_mediaGeneration;
      setState(() => _audioError = null);
      await (_audio ??= AudioPlayer()).play(UrlSource(url))
          .timeout(const Duration(seconds: 15));
      if (!mounted || !_current || generation != _mediaGeneration) {
        await _audio?.stop().timeout(const Duration(seconds: 1));
        return;
      }
      setState(() => _playing = true);
    } catch (_) {
      if (mounted && _current) {
        setState(() {
          _playing = false;
          _audioError = 'Không phát được âm thanh gốc. Hãy thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _audioStarting = false);
    }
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
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: Text(_score == null ? widget.title : 'Tổng kết Listening'),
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
            : null,
        body: ResponsiveContent(
          child: !_current
              ? const Center(child: Text('Cần phiên đăng nhập hiện tại để chấm điểm. Hãy quay lại.'))
              : _exam == null
                  ? _startState()
                  : _score == null
                      ? _practice(_exam!)
                      : _result(_exam!, _score!),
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
        spacing: 6,
        runSpacing: 4,
        children: [
          for (var i = 0; i < exam.sections.length; i++)
            ChoiceChip(
              label: Text('Phần ${i + 1}'),
              selected: _part == i,
              selectedColor: LearnHub.sky,
              onSelected: (_) => _switchPart(i),
            ),
        ],
      );

  Widget _practice(ListeningFullExam exam) {
    final section = exam.sections[_part];
    final count = _submitted().length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Column(
            children: [
              _parts(exam),
              Text('Đã trả lời $count/40 câu'),
              LinearProgressIndicator(value: count / ListeningFullExam.length),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            key: PageStorageKey('listening-full-$_part'),
            padding: const EdgeInsets.all(12),
            children: [
              _panel([
                Text(section.title, style: Theme.of(context).textTheme.titleLarge),
                if (section.instruction.isNotEmpty) SelectableText(section.instruction),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy || _audioStarting ? null : () => _play(section.audioUrl),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Nghe âm thanh gốc'),
                    ),
                    if (_playing)
                      TextButton(onPressed: _stop, child: const Text('Dừng')),
                  ],
                ),
                if (_audioError != null) Text(_audioError!),
                const Text('Không sử dụng giọng đọc tổng hợp thay cho bài nghe.'),
              ]),
              for (final question in section.questions) _question(question),
            ],
          ),
        ),
      ],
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

  Widget _result(ListeningFullExam exam, int score) {
    final section = exam.sections[_part];
    final answers = _frozen!;
    final review = _review;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _panel([
          Text('Đúng $score/40 câu',
              style: Theme.of(context).textTheme.headlineSmall),
          Text('Sai ${answers.length - score} • Bỏ trống ${40 - answers.length}'),
          const Text('Điểm từ máy chủ; không quy đổi band IELTS.'),
        ]),
        if (_reviewLoading) const LinearProgressIndicator(),
        if (!_reviewLoading && review == null) ...[
          const Text('Chưa tải được đáp án. Điểm đã xác nhận vẫn giữ nguyên.'),
          SecondaryButton(label: 'Tải lại đáp án', onPressed: _loadReview),
        ],
        if (review != null) ...[
          _panel([
            Text('Ôn đáp án', style: Theme.of(context).textTheme.titleMedium),
            const Text('Chỉ xem lại bài đã nộp; điểm không thay đổi.'),
            _parts(exam),
            FilterChip(
              label: const Text('Câu sai và bỏ trống'),
              selected: _onlyIncorrect,
              selectedColor: LearnHub.sky,
              onSelected: (value) => setState(() => _onlyIncorrect = value),
            ),
            TextButton(
              onPressed: () => setState(() => _showTranscript = !_showTranscript),
              child: Text(_showTranscript ? 'Ẩn bản chép lời' : 'Xem bản chép lời'),
            ),
            if (_showTranscript) SelectableText(review.transcripts[section.id]!),
          ]),
          for (final question in section.questions)
            if (!_onlyIncorrect || !review.questions[question.id]!.correct)
              _reviewQuestion(question, review.questions[question.id]!, answers[question.id]),
          if (_onlyIncorrect &&
              section.questions.every((q) => review.questions[q.id]!.correct))
            const Text('Không có câu cần ôn trong phần này.'),
        ],
      ],
    );
  }

  Widget _reviewQuestion(ListeningFullQuestion question,
      ListeningFullReviewRow row, String? answer) {
    final colors = Theme.of(context).colorScheme;
    return _panel([
      Chip(
        label: Text('Câu ${question.number} · ${answer == null ? 'Bỏ trống' : row.correct ? 'Đúng' : 'Sai'}'),
        backgroundColor: answer == null
            ? colors.surfaceContainer
            : row.correct ? LearnHub.mint : colors.errorContainer,
      ),
      Text(question.prompt),
      if (answer != null) Text('Bạn trả lời: $answer'),
      Text('Đáp án: ${row.answer}'),
      if (row.explanation.isNotEmpty) Text(row.explanation),
    ]);
  }

  Widget _panel(List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: LearnHub.surface(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: children,
        ),
      );
}
