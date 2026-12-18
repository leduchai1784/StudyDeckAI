import '../../../core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/edu_word.dart';
import '../../../models/material_progress.dart';
import '../../../services/material_progress_repository.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/material_progress_widgets.dart';

/// Profile's progress center. Learning remains the content discovery surface.
class MaterialRoadmapScreen extends StatefulWidget {
  const MaterialRoadmapScreen(
      {super.key, this.module, this.activityId, this.repository});
  final MaterialModule? module;
  final String? activityId;
  final MaterialProgressRepository? repository;
  @override
  State<MaterialRoadmapScreen> createState() => _MaterialRoadmapScreenState();
}

class _MaterialRoadmapScreenState extends State<MaterialRoadmapScreen> {
  late final _repo = widget.repository ?? MaterialProgressRepository();
  final _lease = UserScope.instance.capture();
  MaterialProgressSnapshot? _data;
  MaterialActivity? _detailActivity;
  Set<int> _detailAnsweredIds = {};
  Map<String, dynamic>? _topic;
  String? _error, _topicError;
  bool _loading = true, _opening = false, _showAll = false;
  int _request = 0, _filter = 0;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _load();
  }

  void _scopeChanged() {
    if (mounted && !_lease.isCurrent) {
      setState(() {
        ++_request;
        _data = null;
        _detailActivity = null;
        _detailAnsweredIds = {};
        _topic = null;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    ++_request;
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  MaterialActivity? get _activity =>
      _detailActivity ??
      _data?.modules
          .where((m) => m.module == widget.module)
          .firstOrNull
          ?.activities
          .where((a) => a.id == widget.activityId)
          .firstOrNull;

  Future<void> _load() async {
    if (!_lease.isCurrent) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
      _topicError = null;
      _topic = null;
      _detailActivity = null;
      _detailAnsweredIds = {};
    });
    try {
      final data = await _repo.load();
      if (!mounted || !_lease.isCurrent || request != _request) return;
      setState(() => _data = data);
      final activity = _activity;
      if (activity?.deck != null) {
        try {
          final topic = await _repo.vocabularyTopic(activity!);
          final stats = await _repo.flashcards.getCardStats(activity.id);
          final ids =
              (topic['words'] as List).map((w) => w['id'] as int).toSet();
          final done = stats.values
              .where((s) => ids.contains(s.wordId) && s.lastReviewedAt != null)
              .length;
          if (mounted && _lease.isCurrent && request == _request) {
            setState(() {
              _topic = topic;
              _detailAnsweredIds = stats.values
                  .where(
                      (s) => ids.contains(s.wordId) && s.lastReviewedAt != null)
                  .map((s) => s.wordId)
                  .toSet();
              _detailActivity = MaterialActivity(
                  id: activity.id,
                  module: activity.module,
                  title: topic['title'] as String,
                  done: done,
                  total: ids.length,
                  status: done == ids.length && ids.isNotEmpty
                      ? MaterialProgressStatus.completed
                      : done > 0
                          ? MaterialProgressStatus.inProgress
                          : MaterialProgressStatus.notStarted,
                  position: activity.position,
                  deck: activity.deck,
                  updatedAt: activity.updatedAt);
            });
          }
        } catch (_) {
          if (mounted && _lease.isCurrent && request == _request) {
            setState(() => _topicError =
                'Chưa xác nhận được học liệu hiện tại. Có thể kết nối bị gián đoạn, bài đã thay đổi hoặc liên kết cũ chưa được lưu. Mở đúng bài trong Học tập để liên kết lại.');
          }
        }
      }
    } catch (_) {
      if (mounted && _lease.isCurrent && request == _request) {
        setState(() => _error =
            'Chưa đọc được tiến độ. Dữ liệu của bạn vẫn được giữ nguyên.');
      }
    } finally {
      if (mounted && _lease.isCurrent && request == _request) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _open(String path, {Object? extra}) async {
    await context.push(path, extra: extra);
    if (mounted && _lease.isCurrent) await _load();
  }

  String _activityPath(MaterialActivity a) =>
      '/profile/roadmap/${a.module.name}/${Uri.encodeComponent(a.id)}';
  String _catalogPath(MaterialModule module) => switch (module) {
        MaterialModule.cefr => '/learning/vocabulary',
        MaterialModule.ielts => '/learning/ielts',
        MaterialModule.grammar => '/learning/grammar',
        MaterialModule.reading => '/reading',
        MaterialModule.listening => '/listening',
        MaterialModule.writing => '/writing',
        MaterialModule.speaking => '/speaking',
      };
  Future<void> _resume(MaterialActivity a) async {
    if (_opening || !_lease.isCurrent) return;
    setState(() => _opening = true);
    try {
      if (a.deck != null) {
        // Recheck eligibility on every resume, including after returning from a
        // different route. Stored checkpoint metadata never grants access.
        final topic = await _repo.vocabularyTopic(a);
        final words = (topic['words'] as List).cast<Map<String, dynamic>>();
        if (words.isEmpty) throw const FormatException('Empty topic');
        final progress = await _repo.flashcards.getDeckProgress(a.id);
        final stable = progress?.lastViewedWordId;
        final found =
            stable == null ? -1 : words.indexWhere((w) => w['id'] == stable);
        final index = found >= 0
            ? found
            : stable != null
                ? 0
                : (progress?.lastStudiedIndex ?? 0).clamp(0, words.length - 1);
        await _repo.flashcards.saveDeckCheckpoint(a.id,
            wordIds: words.map((w) => w['id'] as int).toList(),
            index: index,
            title: topic['title'] as String?,
            catalogLessonId: topic['catalog_lesson_id'] as String?,
            catalogCollection: topic['catalog_collection'] as String? ??
                a.deck!.catalogCollection);
        if (!mounted || !_lease.isCurrent) return;
        if (stable != null && found < 0) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Từ tại checkpoint cũ không còn trong bài. Đã mở từ đầu nội dung hiện tại.')));
        }
        await _open('/flashcard-review', extra: {
          'level': topic['id'],
          'levelTitle': topic['title'],
          'mode': 'study',
          'customWords': words.map(EduWord.fromJson).toList(),
          'startIndex': index,
        });
      } else if (a.ipaCategoryId != null) {
        await _open(Uri(
                path: '/listening/ipa',
                queryParameters: {'pair': a.ipaCategoryId!, 'attempt': a.id})
            .toString());
      } else if (a.module == MaterialModule.grammar) {
        await _open('/grammar/lesson', extra: {'lessonId': a.id});
      }
    } catch (_) {
      if (mounted && _lease.isCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Chưa mở được bài đã lưu. Kiểm tra kết nối và quyền truy cập rồi thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.activityId != null
        ? 'Tiến độ bài học'
        : widget.module?.label ?? 'Lộ trình & học liệu';
    return LearningPage(
        title: title,
        showBackButton: true,
        onRefresh: _load,
        children: [
          if (!_lease.isCurrent)
            const LearningStatePanel(kind: LearningStateKind.unauthorized)
          else if (_loading)
            const LearningStatePanel(kind: LearningStateKind.loading)
          else if (_error != null)
            LearningStatePanel(
                kind: LearningStateKind.error, message: _error, onRetry: _load)
          else if (_data != null) ...[
            if (widget.activityId != null)
              ..._lesson()
            else if (widget.module != null)
              ..._module()
            else
              ..._overview(),
          ],
          const SizedBox(height: 24),
        ]);
  }

  Widget _section(String title, {String? description}) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: LearningSection(title, description: description));
  Widget _panel(List<Widget> children, {bool purple = false}) => Card(
      color: purple
          ? AppColors.of(context).primaryContainer
          : AppColors.of(context).surface,
      margin: EdgeInsets.zero,
      child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children)));
  Widget _text(String text) => Text(text,
      style: Theme.of(context)
          .textTheme
          .bodySmall
          ?.copyWith(color: AppColors.of(context).onSurfaceVariant));

  List<Widget> _overview() {
    final data = _data!;
    final active = data.continuing;
    return [
      _panel([
        Text('Mục tiêu học tập',
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(color: AppColors.of(context).primary)),
        const SizedBox(height: 8),
        Text(
            data.targetBand == null
                ? 'Chưa lưu mục tiêu IELTS / CEFR'
                : 'IELTS ${data.targetBand!.toStringAsFixed(1)}',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        _text('Mục tiêu tự chọn · Chưa có trình độ thực tế được xác minh.'),
        const Divider(height: 28),
        Text('Chưa thiết lập lộ trình cá nhân',
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        _text(
            'Tiến độ tổng thể và số bài trong lộ trình sẽ xuất hiện khi có lộ trình được tạo và xác nhận.'),
        const SizedBox(height: 12),
        OutlinedButton(
            onPressed: () => _open('/ai/tools/agent'),
            child: const Text('Xem trạng thái lộ trình AI')),
      ], purple: true),
      _section('Đang học', description: 'Tiếp tục từ checkpoint đã lưu.'),
      if (active.isEmpty)
        _panel([
          const Text('Chưa có bài đang học có thể tiếp tục.'),
          const SizedBox(height: 8),
          _text('Khi bạn mở bài và lưu checkpoint, bài sẽ xuất hiện tại đây.'),
        ])
      else ...[
        for (final a in _showAll ? active : active.take(1))
          LessonProgressTile(
              activity: a,
              continueLabel: 'Tiếp tục học',
              onTap: () => _resume(a)),
        if (active.length > 1)
          TextButton(
              onPressed: () => setState(() => _showAll = !_showAll),
              child: Text(_showAll
                  ? 'Thu gọn'
                  : 'Xem tất cả ${active.length} bài đang học')),
      ],
      _section('Tiến độ học liệu',
          description:
              'Chỉ tính học liệu đã theo dõi trên tài khoản này. Không phải mức độ thành thạo kỹ năng.'),
      for (final module in data.modules)
        ModuleProgressCard(
            data: module,
            onTap: () => _open('/profile/roadmap/${module.module.name}')),
      _section('Flashcards & ôn tập'),
      _panel([
        _metric('Thẻ đến hạn ôn tập', '${data.dueCards}', Icons.schedule),
        _metric('Thẻ đã ôn hôm nay', 'Chưa xác định', Icons.today_outlined),
        _metric('Bộ thẻ đã hoàn tất có đủ dữ liệu', '${data.completedDecks}',
            Icons.task_alt),
        const SizedBox(height: 8),
        _text(
            '${data.reviewedToday} thẻ có tương tác hôm nay; bản ghi hiện tại chưa phân biệt học lần đầu và ôn SRS.'),
        const SizedBox(height: 8),
        _text(
            'Mỗi thẻ chỉ được tính một lần trong các bộ đã theo dõi. Lượt ôn không làm tăng số bài học hoàn thành.'),
        const SizedBox(height: 12),
        if (data.dueCards > 0)
          FilledButton(
              onPressed: () => _open('/flashcard-review', extra: {
                    'level': 'SM2_REVIEW',
                    'levelTitle': 'Ôn đến hạn',
                    'mode': 'smart_review',
                  }),
              child: const Text('Mở hàng đợi ôn tập')),
        TextButton(
            onPressed: () => _open('/personal-decks'),
            child: const Text('Mở thư viện bộ thẻ')),
      ]),
      _section('Lộ trình AI cá nhân hóa'),
      _panel([
        const ProgressStatusIndicator(MaterialProgressStatus.unavailable),
        const SizedBox(height: 10),
        _text(
            'Lộ trình AI cá nhân hóa chưa sẵn sàng. Khi có lộ trình được xác nhận, giai đoạn, bài tiếp theo và lý do đề xuất sẽ xuất hiện tại đây.'),
        const SizedBox(height: 12),
        OutlinedButton(
            onPressed: () => _open('/ai/tools/agent'),
            child: const Text('Xem tính năng lộ trình AI')),
      ]),
    ];
  }

  Widget _metric(String title, String value, IconData icon) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Icon(icon, size: 20, color: AppColors.of(context).primary),
        const SizedBox(width: 10),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 3),
          Text(value, style: Theme.of(context).textTheme.titleMedium),
        ])),
      ]));

  List<Widget> _module() {
    final module = _data!.modules.singleWhere((m) => m.module == widget.module);
    final all = List<MaterialActivity>.of(module.activities)
      ..sort((a, b) {
        final aActive = a.status == MaterialProgressStatus.inProgress ? 0 : 1;
        final bActive = b.status == MaterialProgressStatus.inProgress ? 0 : 1;
        return aActive != bActive
            ? aActive.compareTo(bActive)
            : (b.updatedAt ?? DateTime(1970))
                .compareTo(a.updatedAt ?? DateTime(1970));
      });
    final filtered = all
        .where((a) => switch (_filter) {
              1 => a.status == MaterialProgressStatus.inProgress,
              2 => a.finished,
              3 => a.status == MaterialProgressStatus.notStarted,
              _ => true,
            })
        .toList();
    return [
      _panel([
        Icon(materialIcon(module.module),
            color: materialArea(module.module).foregroundFor(context),
            size: 28),
        const SizedBox(height: 12),
        Text(module.module.label,
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        Text(
            '${module.completed}/${all.length} học liệu đã theo dõi hoàn thành'),
        const SizedBox(height: 12),
        LearningProgressBar(value: module.fraction),
        if (module.fraction != null) ...[
          const SizedBox(height: 8),
          Text('${(module.fraction! * 100).round()}%'),
        ],
        const SizedBox(height: 10),
        _text(
            'Chỉ tính học liệu đã theo dõi. Bạn có thể khám phá học liệu mới trong Học tập.'),
      ], purple: true),
      const SizedBox(height: 20),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (i, label)
            in ['Tất cả', 'Đang học', 'Hoàn thành', 'Chưa học'].indexed)
          FilterChip(
              label: Text(label),
              selected: _filter == i,
              onSelected: (_) => setState(() => _filter = i)),
      ]),
      const SizedBox(height: 16),
      if (module.error != null)
        LearningStatePanel(
            kind: LearningStateKind.error,
            message: module.error,
            onRetry: _load)
      else if (filtered.isEmpty)
        _panel([
          Text(all.isEmpty
              ? 'Chưa có dữ liệu tiến độ cho mục học liệu này.'
              : 'Không có học liệu ở trạng thái đã chọn.'),
          const SizedBox(height: 10),
          _text(switch (module.module) {
            MaterialModule.writing ||
            MaterialModule.speaking =>
              'Phần luyện này chưa hỗ trợ lưu vị trí và tiến độ. Việc mở học liệu không được tính là hoàn thành.',
            MaterialModule.reading =>
              'Hiện chỉ đọc kết quả đã nộp. Bản nháp từng câu chưa được lưu.',
            _ =>
              'Mở học liệu để bắt đầu; dữ liệu sẽ được hiển thị sau khi có bản ghi được lưu.',
          }),
        ])
      else
        for (final a in filtered)
          LessonProgressTile(activity: a, onTap: () => _open(_activityPath(a))),
      const SizedBox(height: 16),
      OutlinedButton(
          onPressed: () => _open(_catalogPath(module.module)),
          child: const Text('Mở học liệu trong Học tập')),
    ];
  }

  List<Widget> _lesson() {
    final a = _activity;
    if (a == null) {
      return [
        const LearningStatePanel(
            kind: LearningStateKind.empty,
            title: 'Không tìm thấy tiến độ',
            message: 'Bản ghi không còn thuộc tài khoản này trên thiết bị.')
      ];
    }
    final words = (_topic?['words'] as List?)?.cast<Map<String, dynamic>>();
    return [
      _panel([
        Text(a.module.label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        Text(_topic?['title'] as String? ?? a.title,
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        ProgressStatusIndicator(a.status),
        const SizedBox(height: 12),
        LearningProgressBar(value: a.fraction),
        if (a.fraction != null) ...[
          const SizedBox(height: 8),
          Text('${(a.fraction! * 100).round()}%'),
        ],
        if (a.done != null && a.total != null) ...[
          const SizedBox(height: 10),
          Text(
              '${a.done}/${a.total} ${a.module == MaterialModule.grammar ? 'bài ghi nhận' : '${a.module.unit} đã làm'}'),
        ],
        if (a.position != null) ...[
          const SizedBox(height: 8),
          Text('Vị trí đã lưu: ${a.position}')
        ],
        const SizedBox(height: 8),
        _text(a.syncLabel),
        if (a.note != null) ...[const SizedBox(height: 12), _text(a.note!)],
      ], purple: true),
      const SizedBox(height: 16),
      if (_topicError != null)
        LearningStatePanel(
            kind: LearningStateKind.error,
            message: _topicError,
            onRetry: _load),
      if (a.canOpen && (a.deck == null || words != null))
        FilledButton(
            onPressed: _opening ? null : () => _resume(a),
            child: _opening
                ? const CustomLoading()
                : Text(a.finished
                    ? 'Ôn lại'
                    : a.status == MaterialProgressStatus.notStarted
                        ? 'Học ngay'
                        : 'Tiếp tục học')),
      if (!a.canOpen)
        _panel([
          const ProgressStatusIndicator(MaterialProgressStatus.unavailable),
          const SizedBox(height: 8),
          _text(
              'Chưa có checkpoint có thể khôi phục cho bản ghi này. Kết quả đã lưu không bị thay đổi.'),
        ]),
      if (words != null) ...[
        _section('Nội dung trong bài',
            description:
                '${words.length} từ · Thứ tự hiện tại của học liệu được phép học.'),
        // Only the selected lesson payload is loaded. Limit the initial list.
        for (final (i, word)
            in words.take(_showAll ? words.length : 20).indexed)
          Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                  leading: Text('${i + 1}'),
                  title: Text(word['title'] as String),
                  subtitle: Text(word['viword'] as String? ?? ''),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_detailAnsweredIds.contains(word['id']))
                      const Tooltip(
                          message: 'Đã học / tự đánh giá',
                          child: Icon(Icons.check_circle_outline, size: 20)),
                    if (a.deck?.lastViewedWordId == word['id'])
                      const Tooltip(
                          message: 'Vị trí đã lưu',
                          child: Icon(Icons.bookmark_outline, size: 20)),
                  ]))),
        if (words.length > 20)
          TextButton(
              onPressed: () => setState(() => _showAll = !_showAll),
              child:
                  Text(_showAll ? 'Thu gọn' : 'Xem tất cả ${words.length} từ')),
      ],
      const SizedBox(height: 16),
      OutlinedButton(
          onPressed: () => _open(_catalogPath(a.module)),
          child: const Text('Mở học liệu trong Học tập')),
    ];
  }
}
