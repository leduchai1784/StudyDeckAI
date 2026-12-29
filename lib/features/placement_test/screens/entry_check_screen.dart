import '../../../core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes/study_time_tracking.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../learning/vocabulary_topic_launch.dart';
import '../../../services/entry_check_recommendation.dart';
import '../../../services/entry_check_service.dart';
import '../../../services/entry_check_sync.dart';
import '../../../services/learner_setup.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/foundation_buttons.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../domain/entry_check.dart';
import '../widgets/entry_check_audio.dart';

abstract final class EntryCheckConfiguration {
  // Enable only after the bundled player has passed target-device verification.
  static const listeningVerified = true;
  static String get activeFormId => listeningVerified &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android
      ? EntryCheckForms.twelve.id
      : EntryCheckForms.ten.id;
}

class EntryCheckScreen extends StatefulWidget {
  const EntryCheckScreen(
      {super.key,
      this.service,
      this.scope,
      this.setup,
      this.recommender,
      this.formId});
  final EntryCheckService? service;
  final UserScope? scope;
  final LearnerSetup? setup;
  final EntryCheckRecommender? recommender;
  final String? formId;

  @override
  State<EntryCheckScreen> createState() => _EntryCheckScreenState();
}

class _EntryCheckScreenState extends State<EntryCheckScreen> {
  late final _scope = widget.scope ?? UserScope.instance;
  late final _lease = _scope.capture();
  late final _store = widget.service ??
      (widget.scope == null && _setup != null
          ? _setup!.createEntryCheckService()
          : EntryCheckService(scope: _scope));
  late final _setup = widget.setup ??
      (widget.service == null && widget.scope == null
          ? LearnerSetup.instance
          : null);
  EntryCheckState? _data;
  EntryCheckRecommendation? _recommendation;
  bool _loading = true, _busy = false, _failed = false, _finding = false;
  EntryCheckSyncInfo _syncInfo =
      const EntryCheckSyncInfo(EntryCheckSyncStatus.localOnly);
  bool _syncBusy = false;
  bool _openingResult = false;
  int _syncRead = 0;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _scope.addListener(_scopeChanged);
    EntryCheckService.changes.addListener(_syncChanged);
    _load();
  }

  @override
  void dispose() {
    _revision++;
    _scope.removeListener(_scopeChanged);
    EntryCheckService.changes.removeListener(_syncChanged);
    super.dispose();
  }

  bool get _current => mounted && _lease.isCurrent;
  void _scopeChanged() {
    if (mounted && !_lease.isCurrent) {
      _revision++;
      setState(() {
        _data = null;
        _recommendation = null;
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _load() async {
    if (!_current) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final value = await _store.load();
      final syncInfo = await _store.syncInfo();
      if (!_current) return;
      setState(() {
        _data = value;
        _syncInfo = syncInfo;
      });
      if (value?.isComplete == true) _findLesson();
      if (_store.canSynchronize) {
        unawaited(_manualSync());
      }
    } catch (_) {
      if (_current) setState(() => _failed = true);
    } finally {
      if (_current) setState(() => _loading = false);
    }
  }

  Future<void> _change(Future<EntryCheckState> Function() action) async {
    if (!_current || _busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final value = await action();
      if (!_current) return;
      setState(() => _data = value);
      await _setup?.reloadEntryCheck(synchronize: false);
      if (!mounted || !_lease.isCurrent) return;
      if (value.status == EntryCheckStatus.deferred) {
        context.go('/');
      } else if (value.isComplete) {
        _findLesson();
      }
    } catch (_) {
      if (_current) setState(() => _failed = true);
    } finally {
      if (_current) setState(() => _busy = false);
    }
  }

  void _syncChanged() {
    if (_current) unawaited(_refreshSync());
  }

  Future<void> _refreshSync() async {
    if (!_current) return;
    final revision = ++_syncRead;
    try {
      final value = await _store.load();
      final info = await _store.syncInfo();
      if (!_current || revision != _syncRead) return;
      final becameComplete =
          _data?.isComplete != true && value?.isComplete == true;
      setState(() {
        _data = value;
        _syncInfo = info;
      });
      await _setup?.reloadEntryCheck(synchronize: false);
      if (_current && becameComplete) _findLesson();
    } catch (_) {
      if (_current) setState(() => _failed = true);
    }
  }

  Future<void> _manualSync() async {
    if (!_current || _syncBusy) return;
    setState(() => _syncBusy = true);
    try {
      await _store.synchronize();
      await _refreshSync();
    } catch (_) {
      if (_current) setState(() => _failed = true);
    } finally {
      if (_current) setState(() => _syncBusy = false);
    }
  }

  Future<void> _resolveSync(bool useRemote) async {
    if (!_current || _busy) return;
    setState(() => _busy = true);
    try {
      final value = await _store.resolveSyncConflict(useRemote: useRemote);
      await _refreshSync();
      if (!mounted || !_lease.isCurrent) return;
      if (value == null || value.status == EntryCheckStatus.deferred) {
        context.go('/');
      } else if (value.isComplete) {
        _findLesson();
      }
    } catch (_) {
      if (_current) setState(() => _failed = true);
    } finally {
      if (_current) setState(() => _busy = false);
    }
  }

  List<Widget> _syncPanel() {
    final remote = _syncInfo.remote?.state;
    final canKeepLocal = remote == null ||
        (!remote.isComplete &&
            (remote.formId == null || remote.formId == _data?.formId));
    return [
      const SizedBox(height: 12),
      Text(_syncInfo.message, style: Theme.of(context).textTheme.bodySmall),
      if (_syncInfo.hasConflict) ...[
        if (remote != null)
          TextButton(
              onPressed: _busy ? null : () => _resolveSync(true),
              child: const Text('Dùng bản trên tài khoản')),
        if (canKeepLocal)
          TextButton(
              onPressed: _busy ? null : () => _resolveSync(false),
              child: const Text('Giữ bản trên thiết bị')),
        if (!canKeepLocal)
          const Text(
              'Kết quả hoàn tất hoặc phiên bản đề trên tài khoản được giữ nguyên. Bản thiết bị được sao lưu khi bạn chọn bản tài khoản.'),
      ] else if (_store.canSynchronize)
        TextButton(
            onPressed: _syncBusy ? null : _manualSync,
            child:
                _syncBusy ? const CustomLoading() : const Text('Thử đồng bộ')),
    ];
  }

  Future<void> _findLesson() async {
    final revision = ++_revision;
    setState(() {
      _finding = true;
      _recommendation = null;
    });
    final survey = _setup?.survey;
    final result = await (widget.recommender ?? EntryCheckRecommender())
        .suggest(_data,
            priority: survey?.practicePriority,
            goal: _setup?.savedGoal,
            studyMinutes: survey?.studyMinutes);
    if (!_current || revision != _revision) return;
    setState(() {
      _recommendation = result;
      _finding = false;
    });
  }

  bool get _visible {
    if (!_current || ModalRoute.of(context)?.isCurrent != true) return false;
    final router = GoRouter.of(context);
    return router.routerDelegate.currentConfiguration.last.matchedLocation ==
        GoRouterState.of(context).matchedLocation;
  }

  void _exit() {
    if (!_visible || _busy || _openingResult) return;
    _setup?.suspendEntryCheck();
    context.go('/');
  }

  void _back() {
    if (!_visible || _busy || _openingResult) return;
    final value = _data;
    if (value?.status == EntryCheckStatus.inProgress &&
        value!.currentIndex > 0) {
      _change(() => _store.moveTo(value.currentIndex - 1));
    } else {
      _exit();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_lease.isCurrent) {
      return const StudyTimeRoutePhase(
        active: false,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: Text('Tài khoản đã thay đổi. Hãy mở lại bài.'),
            ),
          ),
        ),
      );
    }
    final question = _data?.status == EntryCheckStatus.inProgress
        ? _data!.form!.questions[_data!.currentIndex]
        : null;
    // Opening an invitation, waiting for storage, or looking at the final
    // score is not the same as working on an entry-check question.
    return StudyTimeRoutePhase(
      active: !_loading && !_busy && !_failed && question != null,
      child: _buildQuestionPage(question),
    );
  }

  Widget _buildQuestionPage(EntryCheckQuestion? question) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Kiểm tra đầu vào'),
          leading: AppBackButton(onPressed: _back),
          actions: [
            if (question != null)
              IconButton(
                  tooltip: 'Lưu nháp và về Trang chủ',
                  onPressed: _busy ? null : _exit,
                  icon: const Icon(Icons.close_rounded)),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppSpace.readingWidth),
              child: _loading
                  ? const LearningStatePanel(kind: LearningStateKind.loading)
                  : _failed && _data == null
                      ? LearningStatePanel(
                          kind: LearningStateKind.error, onRetry: _load)
                      : SingleChildScrollView(
                          key: ValueKey(question?.id ?? 'entry-overview'),
                          padding: const EdgeInsets.all(AppSpace.s20),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_lease.owner == null && _data == null)
                                  const Text(
                                      'Đăng nhập để lưu bài kiểm tra. Bạn vẫn có thể học bình thường.')
                                else if (question != null)
                                  ..._question(question)
                                else if (_data?.isComplete == true)
                                  ..._result()
                                else
                                  ..._invitation(),
                                if (_data != null &&
                                    (question == null ||
                                        _syncInfo.status !=
                                            EntryCheckSyncStatus.localOnly))
                                  ..._syncPanel(),
                                if (_failed) ...[
                                  const SizedBox(height: 12),
                                  const Text(
                                      'Chưa lưu được thao tác. Bản nháp trước đó được giữ; hãy thử lại.'),
                                ],
                              ])),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.all(16),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppSpace.readingWidth),
              child: SizedBox(
                width: double.infinity,
                child: _actions(question),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _invitation() {
    final form = _data?.form ??
        EntryCheckForms.byId(
            widget.formId ?? EntryCheckConfiguration.activeFormId)!;
    return [
      Text('Nên bắt đầu từ đâu?',
          style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 12),
      Text('${form.questions.length} câu · Không giới hạn thời gian'),
      const SizedBox(height: 12),
      const Text('Không bắt buộc. Kết quả giúp gợi ý bài học đầu tiên.'),
      const SizedBox(height: 12),
      for (final section in EntryCheckSection.values)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
                '${_sectionLabel(section)} · ${form.questions.any((q) => q.section == section) ? '${form.questions.where((q) => q.section == section).length} câu' : 'Chưa đánh giá'}')),
    ];
  }

  List<Widget> _question(EntryCheckQuestion question) {
    final value = _data!;
    final selected = value.answers[question.id];
    final colors = Theme.of(context).colorScheme;
    return [
      Text('Câu ${value.currentIndex + 1}/${value.form!.questions.length}',
          key: const ValueKey('entry-question-number')),
      const SizedBox(height: 8),
      LinearProgressIndicator(
          value: (value.currentIndex + 1) / value.form!.questions.length),
      const SizedBox(height: 16),
      Text(_sectionLabel(question.section),
          style: Theme.of(context).textTheme.labelLarge),
      if (question.readingText != null) ...[
        const SizedBox(height: 12),
        Card(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(question.readingText!))),
      ],
      if (question.audioAsset != null)
        EntryCheckAudio(
            key: ValueKey(question.id), asset: question.audioAsset!),
      const SizedBox(height: 16),
      Text(question.prompt, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 16),
      for (final choice in question.choices) ...[
        Semantics(
          key: ValueKey('entry-choice-${question.id}-${choice.id}'),
          button: true,
          selected: selected == choice.id,
          inMutuallyExclusiveGroup: true,
          child: Material(
            color: selected == choice.id
                ? colors.primaryContainer
                : colors.surface,
            shape: HubBorder(
                borderRadius: BorderRadius.circular(AppRadius.card),
                side: BorderSide(
                    width: selected == choice.id ? 2 : 1.5,
                    color: selected == choice.id
                        ? colors.primary
                        : colors.outlineVariant)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _busy
                  ? null
                  : () => _change(() => _store.answer(question.id, choice.id)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Text(choice.id.toUpperCase()),
                  const SizedBox(width: 12),
                  Expanded(child: Text(choice.label)),
                  const SizedBox(width: 8),
                  ExcludeSemantics(
                      child: Icon(selected == choice.id
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off)),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }

  List<Widget> _result() {
    final score = _data!.score!;
    return [
      Text('Kết quả đầu vào',
          style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s20),
          child: Column(
            children: [
              Text('${score.correct}/${score.total}',
                  style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 4),
              const Text('Câu đúng'),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      for (final section in EntryCheckSection.values)
        ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_sectionLabel(section)),
            trailing: Text(score.sections[section] == null
                ? 'Chưa đánh giá'
                : '${score.sections[section]!.correct}/${score.sections[section]!.total}')),
      const Text(
          'Chỉ phản ánh bài vừa làm, không phải trình độ CEFR hay IELTS. Nói và Viết chưa được đánh giá.'),
      const SizedBox(height: 16),
      if (_finding)
        const Text('Đang tìm bài phù hợp…')
      else if (_recommendation case final recommendation?)
        Card(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(recommendation.lesson.title,
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text(recommendation.reason),
                    ])))
      else
        const Text('Chưa tìm được bài phù hợp. Bạn có thể tự chọn.'),
      const SizedBox(height: 12),
      const Text('Bài kiểm tra không ghi hoàn thành bài học.'),
    ];
  }

  void _openResultRoute(String route,
      {Object? extra, bool replace = false}) {
    // This guard covers queued actions in the same frame, not the lifetime
    // of a child route. A vocabulary loader replaces its route with a deck;
    // waiting for the old imperative push Future can leave this result locked
    // forever even after Android Back returns here.
    if (!_visible || _busy || _openingResult || _data?.isComplete != true) {
      return;
    }
    _openingResult = true;
    try {
      if (replace) {
        context.go(route);
      } else {
        final arguments = switch (route) {
          '/profile/roadmap' => <String, dynamic>{'launchLease': _lease},
          '/grammar/lesson' || '/speaking/practice' || '/writing/practice'
              when extra is Map => {...extra, 'launchLease': _lease},
          '/ielts-topic' when extra is VocabularyTopicSummary =>
            VocabularyTopicLaunch(extra, _lease),
          _ => extra,
        };
        unawaited(context.push<void>(route, extra: arguments).then<void>(
          (_) {},
          onError: (Object error, StackTrace stack) {
            if (mounted && _visible) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                const SnackBar(content: Text('Chưa mở được bài. Vui lòng thử lại.')),
              );
            }
          },
        ));
      }
    } finally {
      // A still-covered result rejects callbacks via its own route identity.
      // Release after dispatch paints, independently of replacement/pop.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openingResult = false;
      });
    }
  }

  Widget _actions(EntryCheckQuestion? question) {
    if (question != null) {
      final value = _data!;
      return PrimaryButton(
          label: value.currentIndex == value.form!.questions.length - 1
              ? 'Xem kết quả'
              : 'Tiếp tục',
          loading: _busy,
          onPressed: _busy || !value.answers.containsKey(question.id)
              ? null
              : () => _change(() =>
                  value.currentIndex == value.form!.questions.length - 1
                      ? _store.complete()
                      : _store.moveTo(value.currentIndex + 1)));
    }
    if (_data?.isComplete == true) {
      // Bind the action to the lesson shown in this frame. A late suggestion
      // cannot silently change a queued "Chọn bài" tap into another route.
      final lesson = _recommendation?.lesson;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PrimaryButton(
            label: lesson == null
                ? 'Chọn bài trong Học tập'
                : 'Mở bài đề xuất',
            onPressed: _busy
                ? null
                : () {
                    if (lesson == null) {
                      _openResultRoute('/learning', replace: true);
                    } else if (identical(_recommendation?.lesson, lesson)) {
                      _openResultRoute(lesson.route, extra: lesson.extra);
                    }
                  },
          ),
          TextButton(
            onPressed: _busy ? null : () => _openResultRoute('/profile/roadmap'),
            child: const Text('Xem lộ trình'),
          ),
          TextButton(
            onPressed: _busy ? null : _exit,
            child: const Text('Về Trang chủ'),
          ),
        ],
      );
    }
    if (_lease.owner == null || _loading || _failed) {
      return TextButton(onPressed: _exit, child: const Text('Về Trang chủ'));
    }
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
      PrimaryButton(
          label: _data?.formId == null
              ? 'Bắt đầu kiểm tra'
              : 'Tiếp tục bài đang dở',
          loading: _busy,
          onPressed: _busy
              ? null
              : () => _change(() => _store.start(
                  widget.formId ?? EntryCheckConfiguration.activeFormId))),
      TextButton(
          onPressed: _busy
              ? null
              : _data == null
                  ? _exit
                  : () => _change(_store.defer),
          child: const Text('Để sau')),
    ]);
  }

  String _sectionLabel(EntryCheckSection section) => switch (section) {
        EntryCheckSection.vocabulary => 'Từ vựng',
        EntryCheckSection.grammar => 'Ngữ pháp',
        EntryCheckSection.reading => 'Đọc',
        EntryCheckSection.listening => 'Nghe',
      };
}
