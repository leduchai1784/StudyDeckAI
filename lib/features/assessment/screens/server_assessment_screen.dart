import '../../../core/widgets/custom_loading.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../../core/network/supabase_service.dart';
import '../../../services/assessment_service.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/learning_ui.dart';

/// Server-only assessment flow. No local question banks or client scoring.
class ServerAssessmentScreen extends StatefulWidget {
  const ServerAssessmentScreen({
    super.key,
    required this.kind,
    this.service,
    this.readingQaOnly = false,
  }) : assert(!readingQaOnly || kind == 'reading');
  final String kind;
  final AssessmentService? service;
  final bool readingQaOnly;

  @override
  State<ServerAssessmentScreen> createState() => _ServerAssessmentScreenState();
}

class _ServerAssessmentScreenState extends State<ServerAssessmentScreen> {
  late final AssessmentService _service =
      widget.service ?? AssessmentService(SupabaseService.instance.client);
  AudioPlayer? _audio;
  final Map<String, String> _answers = {};
  List<Map<String, dynamic>> _catalog = [];
  Map<String, dynamic>? _content, _outcome, _review;
  String? _attempt, _submissionKey, _title, _error;
  bool _loading = true,
      _submitting = false,
      _more = false,
      _submissionSent = false;

  String get _label => switch (widget.kind) {
        'reading' => widget.readingQaOnly ? 'Reading QA' : 'Reading',
        'dictation' => 'Chép chính tả',
        'ipa' => 'Luyện nghe IPA',
        _ => 'Listening',
      };

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  Future<void> _loadCatalog({bool more = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final offset = more ? _catalog.length : 0;
      final rows = widget.readingQaOnly
          ? await _service.listReadingQaAssessments(offset: offset)
          : await _service.listAssessments(widget.kind, offset: offset);
      if (mounted) {
        setState(() {
          _catalog = more ? [..._catalog, ...rows] : rows;
          _more = rows.length == 20;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
            () => _error = 'Chưa thể tải bài từ máy chủ. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> item) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final id = item['id'] as String;
      final content = await _service.getContent(widget.kind, id);
      final questions = content['questions'] as List;
      if (questions.isEmpty) throw const FormatException('No questions');
      final key = AssessmentService.submissionKey();
      final attempt = await _service.beginAttempt(widget.kind, id, key);
      if (!mounted) return;
      setState(() {
        _content = content;
        _title = item['title'] as String;
        _submissionKey = key;
        _attempt = attempt;
        _outcome = null;
        _review = null;
        _answers.clear();
        _submissionSent = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Bài này chưa sẵn sàng. Vui lòng chọn bài khác hoặc thử lại sau.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    final attempt = _attempt;
    if (attempt == null || _submitting || _submissionKey == null) return;
    setState(() {
      _submitting = true;
      _submissionSent = true;
      _error = null;
    });
    try {
      final outcome = await _service.submitAnswers(attempt, Map.from(_answers));
      final review = await _service.getReview(attempt);
      if (mounted) {
        setState(() {
          _outcome = outcome;
          _review = review;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Chưa xác nhận được kết quả. Các lựa chọn được giữ lại; hãy thử nộp lại.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _play(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    try {
      await (_audio ??= AudioPlayer()).play(UrlSource(url));
    } catch (_) {
      if (mounted) {
        setState(
            () => _error = 'Chưa phát được âm thanh gốc. Vui lòng thử lại.');
      }
    }
  }

  @override
  void dispose() {
    _audio?.dispose();
    super.dispose();
  }

  String _plain(Object? value) => (value?.toString() ?? '')
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            leading: const AppBackButton(), title: Text(_title ?? _label)),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: _loading
                    ? const LearningStatePanel(kind: LearningStateKind.loading)
                    : ListView(padding: const EdgeInsets.all(20), children: [
                        if (_error != null)
                          LearningStatePanel(
                              kind: LearningStateKind.error,
                              message: _error,
                              onRetry:
                                  _content == null ? _loadCatalog : _submit),
                        if (_content == null) ...[
                          Text('Bài học trên máy chủ',
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 12),
                          if (_catalog.isEmpty && _error == null)
                            const LearningStatePanel(
                                kind: LearningStateKind.empty,
                                title: 'Chưa có bài sẵn sàng',
                                message:
                                    'Bài kiểm tra sẽ xuất hiện khi học liệu và quyền chấm bài trên máy chủ được xác nhận.'),
                          for (final item in _catalog)
                            Card(
                                child: ListTile(
                                    title: Text(item['title'] as String),
                                    subtitle: Text(
                                        '${item['total_questions'] ?? 0} câu'),
                                    trailing: const Icon(Icons.arrow_forward),
                                    onTap: () => _open(item))),
                          if (_more)
                            TextButton(
                                onPressed: () => _loadCatalog(more: true),
                                child: const Text('Xem thêm')),
                          if (widget.kind == 'listening') ...[
                            TextButton(
                                onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const ServerAssessmentScreen(
                                                kind: 'dictation'))),
                                child: const Text('Chép chính tả')),
                            TextButton(
                                onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const ServerAssessmentScreen(
                                                kind: 'ipa'))),
                                child: const Text('Luyện nghe IPA')),
                          ],
                        ] else ...[
                          if (_outcome != null)
                            Card(
                                child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Text(
                                        'Kết quả: ${_outcome!['score']}/${_outcome!['total_questions']} câu đúng',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge))),
                          for (final section
                              in _content!['sections'] as List) ...[
                            Text(_plain(section['title']),
                                style: Theme.of(context).textTheme.titleMedium),
                            SelectableText(_plain(section['body'])),
                            if (section['audio_url'] is String)
                              TextButton.icon(
                                  onPressed: () =>
                                      _play(section['audio_url'] as String),
                                  icon: const Icon(Icons.play_arrow),
                                  label: const Text('Phát âm thanh gốc')),
                            const SizedBox(height: 16),
                          ],
                          for (final question in _content!['questions'] as List)
                            _question(
                                Map<String, dynamic>.from(question as Map)),
                          if (_review == null)
                            FilledButton(
                                onPressed: _submitting ? null : _submit,
                                child: _submitting
                                    ? const CustomLoading()
                                    : const Text('Nộp bài')),
                          if (_review != null) ...[
                            for (final text
                                in (_review!['transcripts'] as Map).values)
                              if (text is String && text.isNotEmpty)
                                Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 16),
                                    child: SelectableText(text)),
                            TextButton(
                                onPressed: () {
                                  _audio?.stop();
                                  setState(() {
                                    _content = null;
                                    _title = null;
                                    _error = null;
                                  });
                                },
                                child: const Text('Về danh sách bài')),
                          ],
                        ],
                      ]))),
      );

  Widget _question(Map<String, dynamic> q) {
    final id = q['id'] as String;
    final key = (_review?['questions'] as Map?)?[id] as Map?;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${q['number'] ?? ''}. ${_plain(q['prompt'])}',
                      style: Theme.of(context).textTheme.titleMedium),
                  if (q['audio_url'] is String)
                    TextButton.icon(
                        onPressed: () => _play(q['audio_url'] as String),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Phát âm thanh gốc')),
                  if (q['options'] is List)
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final option in q['options'] as List)
                        ChoiceChip(
                            label: Text(_plain(
                                option is Map ? option['text'] : option)),
                            selected: _answers[id] ==
                                (option is Map
                                    ? option['id'].toString()
                                    : option.toString()),
                            onSelected: _review != null ||
                                    _submitting ||
                                    _submissionSent
                                ? null
                                : (_) => setState(() => _answers[id] =
                                    option is Map
                                        ? option['id'].toString()
                                        : option.toString())),
                    ])
                  else
                    TextFormField(
                        key: ValueKey('answer-$id'),
                        enabled:
                            _review == null && !_submitting && !_submissionSent,
                        decoration:
                            const InputDecoration(labelText: 'Câu trả lời'),
                        maxLength: 512,
                        onChanged: (value) => _answers[id] = value),
                  if (key != null) ...[
                    const SizedBox(height: 8),
                    Text('Đáp án: ${key['answer']}'),
                    if (key['explanation'] is String)
                      Text(key['explanation'] as String),
                    if (key['transcript_evidence'] is String)
                      Text(key['transcript_evidence'] as String),
                  ],
                ])));
  }
}
