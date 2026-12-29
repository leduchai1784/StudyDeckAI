import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/widgets/custom_loading.dart';
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../services/ipa_progress_service.dart';
import '../../../../services/ipa_exact_review_recommendation.dart';
import '../../../../services/ipa_scoring_fingerprint.dart';
import '../../../../services/listening_service.dart';
import '../../../../services/tts_service.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/app_states.dart';
import '../../../../shared/widgets/foundation_buttons.dart';
import '../../../../shared/widgets/learning_ui.dart';
import '../../../../shared/widgets/material_progress_widgets.dart';
import '../data/ipa_browser_playback.dart';
import '../data/ipa_bundled_catalog.dart';
import '../data/ipa_bundled_playback.dart';
import '../models/dictation_model.dart';
import '../models/ipa_practice_attempt.dart';

enum _IpaPage { catalog, detail, practice, result }
enum _IpaAudioChoice { bundledUs, partialStoredUs, deviceUs, deviceUk }

// A remote history merge may advance the same active attempt without opening
// another attempt. Successful playback belongs to this exact question only.
typedef _IpaListenKey = ({String attemptId, String questionId, String targetWord});

class ListeningIpaScreen extends StatefulWidget {
  const ListeningIpaScreen(
      {super.key,
      this.initialSoundPairId,
      this.initialAttemptId,
      this.progress,
      this.bundledPlayer})
      : _reviewLease = null, _exactReview = null;

  /// Internal, typed entry for an approved review suggestion. Intentionally not
  /// registered with GoRouter, and does not accept a cached catalog object.
  const ListeningIpaScreen.forApprovedReview({
    super.key,
    required String pairId,
    required UserLease lease,
    this.progress,
    this.bundledPlayer,
  })  : initialSoundPairId = pairId,
        initialAttemptId = null,
        _reviewLease = lease,
        _exactReview = null;

  ListeningIpaScreen.forExactReview({
    super.key,
    required IpaExactReviewLaunch launch,
    this.progress,
    this.bundledPlayer,
  }) : initialSoundPairId = launch.pairId,
       initialAttemptId = null,
       _reviewLease = launch.lease,
       _exactReview = launch;
  final String? initialSoundPairId;
  final String? initialAttemptId;
  final IpaProgressService? progress;
  final IpaBundledPlayer? bundledPlayer;
  final UserLease? _reviewLease;
  final IpaExactReviewLaunch? _exactReview;

  @override
  State<ListeningIpaScreen> createState() => _ListeningIpaScreenState();
}

class _ListeningIpaScreenState extends State<ListeningIpaScreen> {
  late final IpaProgressService _progress;
  final TtsService _tts = TtsService();
  final IpaBrowserPlayback _browserPlayback = IpaBrowserPlayback();
  late final IpaBundledPlayer _bundledAudio;
  bool _bundleSelected = false;
  _IpaListenKey? _partialStoredKey;
  String? _audioPairId;
  List<IpaMinimalPairCategory> _categories = const [];
  _IpaPage _page = _IpaPage.catalog;
  IpaMinimalPairCategory? _pair;
  String? _attemptId, _loadError, _actionError, _audioError;
  bool _fromDetail = false;
  bool _loading = true, _saving = false, _playing = false;
  bool _conflictDialogOpen = false;
  _IpaListenKey? _heardFor, _playingFor, _audioErrorFor;
  int _filter = 0, _audioGeneration = 0;
  int _navigationGeneration = 0;
  int _historyOffset = 0, _historyVisible = 20, _historyGeneration = 0;
  bool _moreHistory = false, _historyLoading = false, _historyError = false;
  String? _fallbackLocale, _failedQuestionId;
  String? _heardFingerprint;
  String _failedWord = '';
  TtsVoice _voice = TtsVoice.us;
  IpaPracticeAttempt? get _attempt =>
      _attemptId == null ? null : _progress.attempt(_attemptId!);
  bool get _approvedReview => widget._reviewLease != null;

  _IpaListenKey? get _listenKey {
    final a = _attempt;
    final pair = _pair;
    if (_page != _IpaPage.practice ||
        a == null ||
        a.completed ||
        pair == null ||
        !a.matches(pair)) {
      return null;
    }
    final targetWord = a.targetWords[a.currentId];
    if (targetWord == null || targetWord.isEmpty) return null;
    return (
      attemptId: a.id,
      questionId: a.currentId,
      targetWord: targetWord,
    );
  }

  bool get _partialSelected => _partialStoredKey != null && _partialStoredKey == _listenKey;
  bool get _partialAvailable => IpaBundledCatalog.coversPartialQuestion(_pair, _listenKey?.questionId);
  bool get _usesStored => _bundleSelected || _partialSelected;

  bool get _heard {
    final key = _listenKey;
    return key != null &&
        (_attempt?.selectedWord != null || _heardFor == key);
  }

  bool get _reviewLeaseIsCurrent {
    final review = widget._reviewLease;
    final active = _progress.lease;
    return review != null &&
        review.owner != null &&
        review.isCurrent &&
        active.isCurrent &&
        identical(review.scope, active.scope) &&
        review.generation == active.generation &&
        review.owner == active.owner;
  }

  ColorScheme get _colors => Theme.of(context).colorScheme;
  TextTheme get _type => Theme.of(context).textTheme;

  @override
  void initState() {
    super.initState();
    _progress = widget.progress ?? IpaProgressService();
    _bundledAudio = widget.bundledPlayer ?? IpaBundledPlayback();
    _progress.addListener(_changed);
    _progress.lease.scope.addListener(_accountChanged);
    unawaited(_load());
  }

  void _changed() {
    if (!mounted) return;
    final key = _listenKey;
    final completed =
        _page == _IpaPage.practice && _attempt?.completed == true;
    // A history read/sync can replace our active cursor with a newer revision.
    // Stop obsolete playback; never transfer its successful listen.
    if (completed || (_playingFor != null && _playingFor != key)) {
      unawaited(_stopAudio());
    }
    setState(() {
      if (_partialStoredKey != key) _partialStoredKey = null;
      if (_heardFor != key) {
        _heardFor = null;
        _heardFingerprint = null;
      }
      if (completed || (_audioErrorFor != null && _audioErrorFor != key)) {
        _audioError = null;
        _audioErrorFor = null;
      }
      if (completed) {
        // Show the already persisted result without a new local submission.
        _page = _IpaPage.result;
        _actionError = null;
      }
    });
  }

  void _accountChanged() {
    if (!_progress.lease.isCurrent) {
      unawaited(_stopAudio());
      if (mounted) {
        setState(() {
          _pair = null;
          _audioPairId = null;
          _bundleSelected = false;
          _attemptId = null;
          _page = _IpaPage.catalog;
          _resetHistoryView();
          if (_approvedReview) {
            _loading = false;
            _loadError = _reviewUnavailable;
          } else if (_loading) {
            _loading = false;
            _loadError = _sessionChanged;
          }
        });
      }
    }
  }

  static const _sessionChanged =
      'Quay lại và mở lại IPA để tiếp tục bằng tài khoản hiện tại.';

  static const _reviewUnavailable =
      'Cặp âm được gợi ý hiện không khả dụng. Hãy kiểm tra kết nối hoặc đăng nhập lại.';

  Future<void> _loadApprovedReview() async {
    if (!_reviewLeaseIsCurrent) {
      throw const UserScopeException();
    }
    final exact = widget._exactReview;
    IpaMinimalPairCategory? approved;
    if (exact == null) {
      approved = await ListeningService.effective.fetchApprovedIpaReviewPair(widget.initialSoundPairId!);
      if (!mounted) return;
      if (!_reviewLeaseIsCurrent || approved == null || !_canPractice(approved)) {
        throw const UserScopeException();
      }
    }
    await TtsService().init();
    // Opening a suggestion must not replay queued learner writes.
    await _progress.load(synchronize: false);
    if (!mounted) return;
    if (!_reviewLeaseIsCurrent) {
      throw const UserScopeException();
    }
    // Validate after all setup waits, including the latest local snapshot.
    // The typed target enters the approved detail synchronously afterward.
    if (exact != null) approved = await exact.resolvePair();
    if (!mounted) return;
    if (!_reviewLeaseIsCurrent || approved == null || !_canPractice(approved)) {
      throw const UserScopeException();
    }
    _voice = TtsService().voice;
    setState(() => _loading = false);
    _openPair(approved);
  }

  Future<void> _load({bool refresh = false}) async {
    if (!_approvedReview && !_progress.lease.isCurrent) {
      setState(() {
        _loading = false;
        _loadError = _sessionChanged;
      });
      return;
    }
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      if (_approvedReview) {
        await _loadApprovedReview();
        return;
      }
      final categories = await ListeningService.effective
          .fetchIpaCategories(forceRefresh: refresh);
      await TtsService().init();
      _voice = TtsService().voice;
      final detail = refresh && _page == _IpaPage.detail;
      final id = detail ? _pair?.id : widget.initialSoundPairId;
      final selected = categories.where((p) => p.id == id).firstOrNull;
      if (!detail) {
        // An incomplete checkpoint must not flush queued attempts.
        await _progress.load(
            synchronize: (id == null && widget.initialAttemptId == null) ||
                (selected != null && _canPractice(selected)));
      }
      if (!mounted) return;
      if (!_progress.lease.isCurrent) {
        setState(() {
          _loading = false;
          _loadError = _sessionChanged;
        });
        return;
      }
      setState(() {
        _categories = categories;
        _loading = false;
        _pair = selected;
        _configureAudioFor(selected);
        if (selected == null) _page = _IpaPage.catalog;
      });
      if (detail || (selected != null && !_canPractice(selected))) {
        if (selected != null) _openPair(selected);
        return;
      }
      if (widget.initialAttemptId != null) {
        final saved = _progress.attempt(widget.initialAttemptId!);
        if (_pair == null ||
            saved == null ||
            !saved.matches(_pair!) ||
            (!saved.completed && !_canResume(saved, _pair!))) {
          throw const FormatException('Saved IPA attempt is unavailable');
        }
        await _openAttempt(saved);
      } else if (_pair != null) {
        await _enter(_pair!);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = _approvedReview
              ? _reviewUnavailable
              : !_progress.lease.isCurrent
                  ? _sessionChanged
                  : 'Không thể tải cặp âm. Kiểm tra kết nối và thử lại.';
        });
      }
    }
  }

  @override
  void dispose() {
    _progress.removeListener(_changed);
    _progress.lease.scope.removeListener(_accountChanged);
    if (widget.progress == null) _progress.dispose();
    ++_audioGeneration;
    _browserPlayback.stop();
    unawaited(_bundledAudio.dispose());
    _tts.stop();
    super.dispose();
  }

  void _configureAudioFor(IpaMinimalPairCategory? pair) {
    if (_audioPairId != pair?.id) {
      _partialStoredKey = null;
      _audioPairId = pair?.id;
      // Explicitly labelled stored US clips are the default only for a
      // matching pair and US preference. UK remains the requested device voice.
      _bundleSelected = _tts.voice == TtsVoice.us &&
          IpaBundledCatalog.hasMatchingClip(pair);
    } else if (!IpaBundledCatalog.hasMatchingClip(pair)) {
      _bundleSelected = false;
    }
  }

  String get _voiceLabel => _partialSelected
      ? IpaBundledCatalog.partialSourceLabel
      : _bundleSelected
      ? IpaBundledCatalog.sourceLabel
      : _fallbackLocale == null
          ? 'Giọng tổng hợp · ${_voice.label}'
          : 'Giọng thay thế · $_fallbackLocale';

  Future<void> _stopAudio() async {
    final generation = ++_audioGeneration;
    _partialStoredKey = null;
    _fallbackLocale = null;
    _heardFingerprint = null;
    _heardFor = null;
    _playingFor = null;
    _browserPlayback.stop();
    await Future.wait([_tts.stop(), _bundledAudio.stop()]);
    if (mounted && generation == _audioGeneration) {
      setState(() => _playing = false);
    }
  }

  Future<void> _play(String word,
      {bool target = false, String? questionId}) async {
    if (!mounted || _playing || !_progress.lease.isCurrent ||
        (_approvedReview && !_reviewLeaseIsCurrent)) {
      return;
    }
    final key = target ? _listenKey : null;
    if (target &&
        (key == null || key.questionId != questionId || key.targetWord != word)) {
      return;
    }
    final generation = ++_audioGeneration;
    final playedAttempt = target ? _attempt : null;
    final playedPair = _pair;
    final bundled = _usesStored;
    bool currentPlayback() =>
        mounted &&
        _progress.lease.isCurrent &&
        (!_approvedReview || _reviewLeaseIsCurrent) &&
        generation == _audioGeneration &&
        (!target || key == _listenKey);
    if (target) _heardFingerprint = null;
    setState(() {
      _fallbackLocale = null;
      _playing = true;
      _playingFor = key;
      if (target) _heardFor = null;
      _audioError = null;
      _audioErrorFor = null;
    });
    try {
      _voice = _tts.voice;
      final requestedLocale = _voice.locale;
      final rate = _tts.speechRate;
      final settingsVersion = _tts.settingsVersionNotifier.value;
      var returnedLocale = requestedLocale;
      if (bundled) {
        final clip = IpaBundledCatalog.clipFor(playedPair, questionId, word);
        if (clip == null) {
          throw const TtsPlaybackException(
              'Mẫu Mỹ lưu sẵn không khớp câu này. Hãy chọn giọng thiết bị.');
        }
        await _bundledAudio.play(clip);
      } else if (kIsWeb) {
        returnedLocale = await _browserPlayback.play(word,
            locale: requestedLocale, rate: rate);
        if (currentPlayback() &&
            returnedLocale.toLowerCase() != requestedLocale.toLowerCase()) {
          _fallbackLocale = returnedLocale;
        }
      } else {
        await _tts.speakAndWait(word);
      }
      if (currentPlayback() && target) {
        // Optional local identity is stricter than ordinary practice.
        // Successful fallback or changed TTS configuration still permits
        // the learner to answer, but cannot certify a uniform snapshot.
        final current = _attempt;
        if (!bundled &&
            playedPair != null &&
            identical(playedPair, _pair) &&
            playedAttempt != null &&
            current?.id == playedAttempt.id &&
            current?.currentId == playedAttempt.currentId &&
            playedAttempt.selectedWord == null &&
            playedAttempt.targetWords[playedAttempt.currentId] == word &&
            returnedLocale.toLowerCase() == requestedLocale.toLowerCase() &&
            _tts.voice.locale == requestedLocale &&
            _tts.speechRate == rate &&
            _tts.settingsVersionNotifier.value == settingsVersion) {
          _heardFingerprint = ipaScoringContentFingerprint(
            playedPair, playedAttempt,
            locale: requestedLocale, rate: rate, browserTts: kIsWeb,
          );
        }
        setState(() => _heardFor = key);
      }
    } catch (error) {
      if (currentPlayback()) {
        setState(() {
          _audioErrorFor = key;
          _failedQuestionId = questionId;
          _failedWord = word;
          _audioError = error is TtsPlaybackException
              ? error.message
              : bundled
                  ? 'Chưa phát được mẫu lưu sẵn. Thử lại hoặc chọn giọng thiết bị.'
                  : 'Chưa phát được âm thanh. Kiểm tra giọng đọc trên thiết bị rồi thử lại.';
        });
      }
    } finally {
      if (mounted && generation == _audioGeneration) {
        setState(() {
          _playing = false;
          _playingFor = null;
        });
      }
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_saving || !_progress.lease.isCurrent ||
        (_approvedReview && !_reviewLeaseIsCurrent)) {
      return;
    }
    setState(() {
      _saving = true;
      _actionError = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(() => _actionError =
            'Chưa lưu được thao tác. Câu trả lời trước vẫn được giữ, vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _canResume(IpaPracticeAttempt a, IpaMinimalPairCategory pair) =>
      _canPractice(pair) &&
      (a.parentId != null || a.questionIds.length == pair.questions.length) &&
      a.matches(pair);

  IpaPracticeAttempt? _resume(IpaMinimalPairCategory pair) =>
      _history(pair)
          .where((a) => !a.completed && _canResume(a, pair))
          .firstOrNull;

  Future<void> _enter(IpaMinimalPairCategory pair) async {
    if (_saving || !_progress.lease.isCurrent) return;
    ++_navigationGeneration;
    if (!_canPractice(pair) ||
        !_progress.canSave ||
        _progress.localError != null) {
      _openPair(pair);
      return;
    }
    _pair = pair;
    _configureAudioFor(pair);
    final resume = _resume(pair);
    if (resume == null) {
      await _start();
    } else {
      await _act(() => _openAttempt(resume));
    }
  }

  void _openPair(IpaMinimalPairCategory pair) {
    if (!_progress.lease.isCurrent ||
        (_approvedReview && !_reviewLeaseIsCurrent)) {
      return;
    }
    ++_navigationGeneration;
    unawaited(_stopAudio());
    setState(() {
      _pair = pair;
      _configureAudioFor(pair);
      _page = _IpaPage.detail;
      _attemptId = null;
      _actionError = null;
      _audioError = null;
      _resetHistoryView();
    });
    // An exact recommendation is a read-only local receipt check. Opening
    // this typed target must not merge remote attempts or replay writes.
    // Ordinary catalogue/history navigation retains its existing paging.
    if (widget._exactReview == null) {
      unawaited(_fetchHistory(pair));
    }
  }

  void _resetHistoryView() {
    // A late page belongs to the old detail view, even when the same pair
    // is opened again. Its account-scoped cache may still merge the rows.
    ++_historyGeneration;
    _historyOffset = 0;
    _historyVisible = 20;
    _moreHistory = false;
    _historyLoading = false;
    _historyError = false;
  }

  Future<void> _fetchHistory(IpaMinimalPairCategory pair) async {
    if (_historyLoading ||
        !_canPractice(pair) ||
        !_progress.canSave ||
        _progress.localError != null ||
        _page != _IpaPage.detail ||
        _pair?.id != pair.id) {
      return;
    }
    final generation = _historyGeneration;
    final offset = _historyOffset;
    setState(() {
      _historyLoading = true;
      _historyError = false;
    });
    final more = await _progress.loadHistory(pair.id, offset: offset);
    if (!mounted ||
        !_progress.lease.isCurrent ||
        generation != _historyGeneration ||
        _page != _IpaPage.detail ||
        _pair?.id != pair.id ||
        offset != _historyOffset) {
      return;
    }
    setState(() {
      _historyLoading = false;
      if (more == null) {
        _historyError = true;
      } else {
        _moreHistory = more;
        _historyOffset = offset + 20;
      }
    });
  }

  Future<void> _openAttempt(IpaPracticeAttempt attempt) async {
    final pair = _pair;
    if (pair == null ||
        !_progress.lease.isCurrent ||
        pair.id != attempt.categoryId ||
        (!attempt.completed && !_canResume(attempt, pair))) {
      return;
    }
    final navigation = ++_navigationGeneration;
    await _stopAudio();
    // Native stop may finish after Back or a newer pair/history selection.
    // Keep this separate from the audio generation: playback or accent
    // changes must not invalidate a saved answer/cursor transition.
    if (!mounted ||
        !_progress.lease.isCurrent ||
        navigation != _navigationGeneration) {
      return;
    }
    // Progress may also have advanced while the native stop was pending.
    final latest = _progress.attempt(attempt.id);
    if (latest == null ||
        latest.categoryId != pair.id ||
        (!latest.completed && !_canResume(latest, pair))) {
      return;
    }
    setState(() {
      // _changed may already have shown the result for this same attempt.
      // Only a newly opened attempt changes its original route provenance.
      if (_page != _IpaPage.practice && _attemptId != latest.id) {
        _fromDetail = _page == _IpaPage.detail || _page == _IpaPage.result;
      }
      _attemptId = latest.id;
      _heardFor = null;
      _page = latest.completed ? _IpaPage.result : _IpaPage.practice;
      _actionError = null;
      _audioError = null;
      _audioErrorFor = null;
    });
    // A partial bank is a deliberate, question-local choice. Never start a
    // new device clip automatically after the stored choice has ended.
    if (!latest.completed && TtsService().autoPlay &&
        !IpaBundledCatalog.hasPartialSource(pair)) {
      final question =
          pair.questions.firstWhere((q) => q.id == latest.currentId);
      unawaited(_play(question.targetWord,
          target: true, questionId: question.id));
    }
  }

  String? _currentFingerprint(IpaPracticeAttempt attempt) {
    final pair = _pair;
    // Partial source exposure is not persisted per listen. Even an answer
    // replayed with device TTS after stored audio (or after a restart) must
    // not become a uniform-device scoring snapshot.
    if (pair == null || _usesStored || IpaBundledCatalog.hasPartialSource(pair)) {
      return null;
    }
    return ipaScoringContentFingerprint(
      pair, attempt, locale: _tts.voice.locale,
      rate: _tts.speechRate, browserTts: kIsWeb,
    );
  }

  Future<void> _start({IpaPracticeAttempt? retry}) => _act(() async {
        ++_navigationGeneration;
        final pair = _pair!;
        if (!_canPractice(pair)) return;
        final missed = retry?.missed(pair).map((q) => q.id).toList();
        final attempt = IpaPracticeAttempt.start(pair,
            questionIds: missed, parentId: retry?.id);
        await _progress.save(attempt,
            contentFingerprint: _currentFingerprint(attempt));
        await _openAttempt(attempt);
      });

  Future<void> _answer(IpaQuestion q, String word) => _act(() async {
        final attempt = _attempt;
        if (!_heard ||
            _playing ||
            attempt == null ||
            attempt.completed ||
            attempt.selectedWord != null ||
            attempt.currentId != q.id) {
          return;
        }
        final fingerprint = _currentFingerprint(attempt);
        final next = attempt.answer(q, word);
        await _progress.save(next,
            contentFingerprint: fingerprint == _heardFingerprint
                ? fingerprint
                : null);
        if (mounted) setState(() {});
      });

  Future<void> _next() => _act(() async {
        final attempt = _attempt;
        final pair = _pair;
        if (_page != _IpaPage.practice ||
            attempt == null ||
            pair == null ||
            attempt.completed ||
            attempt.selectedWord == null ||
            !attempt.matches(pair)) {
          return;
        }
        final next = attempt.next();
        await _progress.save(next,
            contentFingerprint: _currentFingerprint(next));
        await _openAttempt(next);
      });

  Future<void> _chooseAudio(_IpaAudioChoice choice,
      {_IpaListenKey? partialOrigin, int? partialNavigation}) async {
    final choosingPartial = choice == _IpaAudioChoice.partialStoredUs;
    if (!_progress.lease.isCurrent ||
        (_approvedReview && !_reviewLeaseIsCurrent) ||
        (choice == _IpaAudioChoice.bundledUs &&
            !IpaBundledCatalog.hasMatchingClip(_pair)) ||
        (choosingPartial && (_playing || partialOrigin == null ||
            partialNavigation != _navigationGeneration ||
            partialOrigin != _listenKey || !_partialAvailable))) {
      return;
    }
    final generation = ++_audioGeneration;
    _browserPlayback.stop();
    setState(() {
      _playing = true;
      _heardFor = null;
      _heardFingerprint = null;
      _fallbackLocale = null;
      _audioError = null;
      _audioErrorFor = null;
    });
    try {
      await _bundledAudio.stop();
      if (choosingPartial) {
        if (mounted && generation == _audioGeneration &&
            _progress.lease.isCurrent && partialNavigation == _navigationGeneration &&
            partialOrigin == _listenKey && _partialAvailable) {
          setState(() {
            _bundleSelected = false;
            _partialStoredKey = partialOrigin;
          });
        }
      } else if (choice == _IpaAudioChoice.bundledUs) {
        // Stored US is a separate source; do not change global TTS settings.
        if (mounted && generation == _audioGeneration) {
          setState(() {
            _partialStoredKey = null;
            _bundleSelected = true;
          });
        }
      } else {
        await _tts.setVoice(choice == _IpaAudioChoice.deviceUk
            ? TtsVoice.uk
            : TtsVoice.us);
        if (mounted && generation == _audioGeneration) {
          setState(() {
            _partialStoredKey = null;
            _bundleSelected = false;
          });
        }
      }
    } finally {
      if (mounted && generation == _audioGeneration) {
        setState(() {
          _voice = _tts.voice;
          _playing = false;
        });
      }
    }
  }

  void _back() {
    if (_saving) return;
    ++_navigationGeneration;
    if (_page == _IpaPage.result ||
        (_page == _IpaPage.practice && _fromDetail)) {
      _openPair(_pair!);
      return;
    }
    unawaited(_stopAudio());
    setState(() {
      _page = _IpaPage.catalog;
      _attemptId = null;
      _actionError = null;
      _audioError = null;
      _resetHistoryView();
    });
  }

  @override
  Widget build(BuildContext context) {
    final menuOrigin = _listenKey;
    final menuNavigation = _navigationGeneration;
    return StudyTimeRoutePhase(
      active: !_loading && _loadError == null && _pair != null &&
          (_page == _IpaPage.detail ||
              ((_page == _IpaPage.practice || _page == _IpaPage.result) && _attempt != null)),
      child: PopScope(
      canPop: _page == _IpaPage.catalog ||
          (_approvedReview && _page == _IpaPage.detail && !_saving),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _page == _IpaPage.catalog ||
                  (_approvedReview && _page == _IpaPage.detail)
              ? AppBackButton(
                  enabled: !_approvedReview || !_saving,
                )
              : AppBackButton(onPressed: _back),
          title: Text(_page == _IpaPage.catalog
              ? 'Phân biệt âm IPA'
              : _pair?.soundPairTitle ?? 'IPA'),
          actions: [
            if (_page != _IpaPage.catalog)
              PopupMenuButton<_IpaAudioChoice>(
                tooltip: 'Giọng đọc',
                enabled: !_playing && _progress.lease.isCurrent,
                onSelected: (choice) => _chooseAudio(choice, partialOrigin: menuOrigin,
                    partialNavigation: menuNavigation),
                itemBuilder: (_) => [
                  if (IpaBundledCatalog.hasMatchingClip(_pair))
                    const PopupMenuItem(
                      value: _IpaAudioChoice.bundledUs,
                      child: Text(IpaBundledCatalog.sourceLabel),
                    ),
                  if (_partialAvailable)
                    const PopupMenuItem(
                      value: _IpaAudioChoice.partialStoredUs,
                      child: Text(IpaBundledCatalog.partialSourceLabel),
                    ),
                  PopupMenuItem(
                      value: _IpaAudioChoice.deviceUk,
                      child: Text(TtsVoice.uk.label)),
                  PopupMenuItem(
                      value: _IpaAudioChoice.deviceUs,
                      child: Text(TtsVoice.us.label)),
                ],
                icon: const Icon(Icons.settings_outlined),
              ),
          ],
        ),
        body: SafeArea(
            top: false,
            child: _loading
                ? const LoadingState(title: 'Đang tải cặp âm IPA…')
                : _loadError == _sessionChanged
                    ? const AppStatePanel(
                        kind: LearningStateKind.sessionExpired,
                        title: 'Phiên học đã thay đổi',
                        message: _sessionChanged)
                    : _loadError != null
                        ? ErrorState(
                            title: 'Chưa tải được bài luyện',
                            message: _loadError,
                            onRetry: () => _load(refresh: true))
                        : _body()),
        bottomNavigationBar: _footer(),
      ),
    ));
  }

  Widget _scroll(List<Widget> children) => SingleChildScrollView(
        // Answering must not reset scroll while the result grows below choices.
        key: ValueKey((_page, _attemptId, _attempt?.cursor)),
        child: Center(
            child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
          child: Padding(
              padding: EdgeInsets.all(
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children)),
        )),
      );

  Widget _body() => switch (_page) {
        _IpaPage.catalog when _approvedReview => const SizedBox.shrink(),
        _IpaPage.catalog => _catalog(),
        _IpaPage.detail => _detail(),
        _IpaPage.practice => _practice(),
        _IpaPage.result => _result(),
      };

  Widget _panel(List<Widget> children, {Color? color}) => Card(
        color: color,
        margin: EdgeInsets.zero,
        child: Padding(
            padding: const EdgeInsets.all(AppSpace.s20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children)),
      );

  Widget _note(String text, {bool error = false}) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.s12),
        child: Semantics(
            liveRegion: true,
            child: Text(text,
                style: _type.bodySmall?.copyWith(
                    color: error ? _colors.error : _colors.onSurfaceVariant))),
      );

  Widget _syncNote([String? id]) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if ((id == null ? _progress.status : _progress.statusFor(id)) !=
            IpaSyncStatus.saved) _note(_progress.message(id)),
        if (_progress.canSave &&
            (id == null ? _progress.status : _progress.statusFor(id)) !=
                IpaSyncStatus.saved)
          Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  onPressed: _saving
                      ? null
                      : () => _act(() async {
                            await _progress.refresh();
                          }),
                  icon: const Icon(Icons.sync, size: 18),
                  label: const Text('Thử đồng bộ'))),
        if (id != null && _progress.statusFor(id) == IpaSyncStatus.conflict)
          TextButton(
              onPressed: () => _resolveConflict(id),
              child: const Text('Chọn bản để tiếp tục')),
      ]);

  Future<void> _resolveConflict(String id) async {
    if (!mounted || _conflictDialogOpen || _saving || !_progress.lease.isCurrent ||
        ModalRoute.of(context)?.isCurrent != true ||
        (_approvedReview && !_reviewLeaseIsCurrent) ||
        _attemptId != id ||
        _progress.statusFor(id) != IpaSyncStatus.conflict) {
      return;
    }
    _conflictDialogOpen = true;
    final navigation = _navigationGeneration;
    bool currentRoute() => mounted && _progress.lease.isCurrent &&
        (!_approvedReview || _reviewLeaseIsCurrent) &&
        _navigationGeneration == navigation && _attemptId == id &&
        ModalRoute.of(context)?.isCurrent == true;
    var dismissed = false;
    void decide(BuildContext dialogContext, [bool? choice]) {
      if (dismissed || !dialogContext.mounted ||
          ModalRoute.of(dialogContext)?.isCurrent != true) {
        return;
      }
      dismissed = true;
      Navigator.pop<bool>(dialogContext, choice);
    }

    try {
      final useRemote = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('Tiếp tục lượt nào?'),
                content: const Text(
                    'Lượt này đã thay đổi trên thiết bị khác. Bạn có thể dùng bản trên tài khoản hoặc giữ bản trên máy thành một lượt mới.'),
                actions: [
                  TextButton(
                      onPressed: () => decide(context),
                      child: const Text('Để sau')),
                  TextButton(
                      onPressed: () => decide(context, false),
                      child: const Text('Giữ thành lượt mới')),
                  TextButton(
                      onPressed: () => decide(context, true),
                      child: const Text('Dùng bản tài khoản')),
                ],
              ));
      if (useRemote == null || !currentRoute() ||
          _progress.statusFor(id) != IpaSyncStatus.conflict) {
        return;
      }
      await _act(() async {
        final resolved =
            await _progress.resolveConflict(id, useRemote: useRemote);
        if (!currentRoute()) return;
        final attempt = _progress.attempt(resolved);
        if (_pair != null && attempt != null && attempt.matches(_pair!)) {
          await _openAttempt(attempt);
        }
      });
    } finally {
      _conflictDialogOpen = false;
    }
  }

  List<IpaPracticeAttempt> _history(IpaMinimalPairCategory pair) =>
      _progress.attempts.where((a) => a.categoryId == pair.id).toList();

  Widget _catalog() {
    final filters = [
      'Tất cả',
      'Nguyên âm',
      'Phụ âm',
    ];
    final pairs = _categories
        .where((p) =>
            _filter == 0 ||
            (_filter == 1
                ? p.soundType == IpaSoundType.vowel
                : p.soundType == IpaSoundType.consonant))
        .toList();
    final resumable = _progress.attempts
        .where((a) =>
            !a.completed &&
            _categories.any((p) =>
                a.matches(p) && _canPractice(p) && _resume(p)?.id == a.id))
        .firstOrNull;
    return _scroll([
      Text('Nghe rõ từng cặp âm', style: _type.titleLarge),
      if (!_progress.lease.isCurrent) _note(_sessionChanged, error: true),
      if (_progress.status != IpaSyncStatus.saved) _syncNote(),
      if (_actionError != null) _note(_actionError!, error: true),
      if (resumable != null) ...[
        const SizedBox(height: AppSpace.s20),
        _panel([
          Text('Tiếp tục bài đang học', style: _type.titleMedium),
          const SizedBox(height: AppSpace.s8),
          Text(
              _categories
                  .firstWhere((p) => p.id == resumable.categoryId)
                  .soundPairTitle,
              style: _type.headlineSmall?.copyWith(color: _colors.primary)),
          _note(
              'Đã trả lời ${resumable.answers.length}/${resumable.questionIds.length} câu'),
          const SizedBox(height: AppSpace.s12),
          PrimaryButton(
              label: 'Tiếp tục luyện',
              onPressed: _saving
                  ? null
                  : () => _enter(_categories
                      .firstWhere((p) => p.id == resumable.categoryId))),
        ], color: _colors.primaryContainer),
      ],
      const SizedBox(height: AppSpace.s20),
      Text('Chọn nhóm âm', style: _type.titleMedium),
      const SizedBox(height: AppSpace.s8),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (var i = 0; i < filters.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            ChoiceChip(
                padding: EdgeInsets.zero,
                showCheckmark: false,
                label: Text(filters[i]),
                selected: _filter == i,
                onSelected: (_) => setState(() => _filter = i)),
          ],
        ]),
      ),
      const SizedBox(height: AppSpace.s16),
      Text('${pairs.length} cặp âm', style: _type.titleSmall),
      const SizedBox(height: AppSpace.s12),
      if (pairs.isEmpty)
        const EmptyState(title: 'Chưa có cặp âm trong nhóm này'),
      for (final pair in pairs) ...[
        Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _saving || !_progress.lease.isCurrent ? null : () => _enter(pair),
              child: Padding(
                  padding: const EdgeInsets.all(AppSpace.s12),
                  child: Row(children: [
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(pair.soundPairTitle,
                              style: _type.titleLarge
                                  ?.copyWith(color: _colors.primary)),
                          const SizedBox(height: AppSpace.s4),
                          Text(pair.wordPairLabel, style: _type.titleMedium),
                          const SizedBox(height: AppSpace.s4),
                          Text(
                              '${_pairCount(pair)} · ${_pairStatus(pair)}',
                              style: _type.bodySmall),
                          if (_pairEvidence(pair) case final attempt?) ...[
                            const SizedBox(height: AppSpace.s8),
                            Text(
                              '${attempt.answers.length}/${attempt.questionIds.length} câu đã trả lời',
                              style: _type.bodySmall,
                            ),
                            const SizedBox(height: AppSpace.s4),
                            LinearProgressIndicator(
                              key: ValueKey('ipa-pair-progress-${pair.id}'),
                              value: attempt.answers.length / attempt.questionIds.length,
                              semanticsLabel: attempt.parentId == null
                                  ? 'Tiến độ lượt luyện' : 'Tiến độ lượt ôn',
                              minHeight: 5,
                            ),
                          ],
                        ])),
                    IconButton(
                        tooltip: 'Nghe mẫu và xem lịch sử',
                        onPressed: _saving || !_progress.lease.isCurrent
                            ? null : () => _openPair(pair),
                        icon: const Icon(Icons.history)),
                  ])),
            )),
        const SizedBox(height: AppSpace.s12),
      ],
    ]);
  }

  String _pairCount(IpaMinimalPairCategory pair) {
    final declared = pair.declaredTotalQuestions;
    if (declared != null && declared > 0 && declared != pair.questions.length) {
      return 'Đã tải ${pair.questions.length}/$declared câu';
    }
    return '${pair.questions.length} câu';
  }

  // A retry or a completed but truncated/changed catalogue never proves the
  // current full pair was completed. Resume the exact active attempt only.
  IpaPracticeAttempt? _pairEvidence(IpaMinimalPairCategory pair) {
    if (!_canPractice(pair)) return null;
    final active = _resume(pair);
    if (active != null) return active;
    return _history(pair).where((attempt) =>
        attempt.completed &&
        attempt.parentId == null &&
        attempt.questionIds.length == pair.questions.length &&
        attempt.matches(pair)).firstOrNull;
  }

  String _pairStatus(IpaMinimalPairCategory pair) {
    if (!_canPractice(pair)) return 'Chưa đủ dữ liệu';
    final evidence = _pairEvidence(pair);
    if (evidence != null) {
      if (evidence.completed) return 'Đã hoàn thành';
      return evidence.parentId == null ? 'Đang học' : 'Đang ôn';
    }
    return _history(pair).isNotEmpty ? 'Có lượt trước' : 'Chưa học';
  }

  bool _canPractice(IpaMinimalPairCategory pair) =>
      pair.questions.isNotEmpty &&
      pair.questions.length <= 100 &&
      (pair.declaredTotalQuestions ?? pair.questions.length) ==
          pair.questions.length &&
      pair.questions.map((q) => q.id).toSet().length == pair.questions.length &&
      pair.questions.every((q) =>
          q.id.trim().isNotEmpty &&
          q.wordA.trim().isNotEmpty &&
          q.wordB.trim().isNotEmpty &&
          q.wordA.trim() != q.wordB.trim() &&
          (q.targetWord == q.wordA || q.targetWord == q.wordB));

  Widget _retryAudio({bool target = false}) {
    final origin = _listenKey;
    final navigation = _navigationGeneration;
    final partial = target && _partialAvailable &&
        origin?.questionId == _failedQuestionId &&
        IpaBundledCatalog.clipFor(_pair, _failedQuestionId, _failedWord) != null;
    final full = IpaBundledCatalog.hasMatchingClip(_pair) &&
        IpaBundledCatalog.clipFor(_pair, _failedQuestionId, _failedWord) != null;
    return Column(children: [
      Semantics(liveRegion: true, child: _note(_audioError!, error: true)),
      TextButton(
        onPressed: _playing
            ? null
            : () => _play(_failedWord,
                target: target, questionId: _failedQuestionId),
        child: const Text('Thử lại'),
      ),
      if (!_usesStored && (partial || full))
        TextButton(
          onPressed: _playing ? null : () => _chooseAudio(
              partial ? _IpaAudioChoice.partialStoredUs : _IpaAudioChoice.bundledUs,
              partialOrigin: origin, partialNavigation: navigation),
          child: Text(partial ? 'Chọn mẫu Mỹ cho câu này' : 'Chọn mẫu Mỹ lưu sẵn'),
        ),
    ]);
  }

  Widget _sample(String word, String ipa, String questionId) => OutlinedButton.icon(
      onPressed: _playing ? null : () => _play(word, questionId: questionId),
      icon: const Icon(Icons.volume_up_rounded),
      label: Text(ipa.trim().isEmpty ? word : '$word  $ipa'));

  Widget _detail() {
    final pair = _pair!;
    final history = _history(pair);
    final resume = _resume(pair);
    final validQuestions = _canPractice(pair);
    final sample = pair.questions
        .where((q) =>
            q.wordA.trim().isNotEmpty &&
            q.wordB.trim().isNotEmpty &&
            q.wordA != q.wordB)
        .firstOrNull;
    return _scroll([
      LearningPageHeader(
          title: pair.wordPairLabel,
          eyebrow:
              pair.soundType == IpaSoundType.vowel ? 'NGUYÊN ÂM' : 'PHỤ ÂM',
          description: _pairCount(pair)),
      const SizedBox(height: AppSpace.s20),
      if (pair.description.trim().isNotEmpty || sample != null)
        _panel([
        if (pair.description.trim().isNotEmpty) ...[
          Text(pair.description),
        ],
        if (sample != null) ...[
          if (pair.description.trim().isNotEmpty)
            const SizedBox(height: AppSpace.s12),
          Text('Nghe mẫu', style: _type.titleMedium),
          _note(_voiceLabel),
          const SizedBox(height: AppSpace.s8),
          _sample(sample.wordA, sample.ipaA, sample.id),
          const SizedBox(height: AppSpace.s8),
          _sample(sample.wordB, sample.ipaB, sample.id),
          if (_audioError != null) _retryAudio(),
        ],
      ]),
      const SizedBox(height: AppSpace.s20),

      if (!validQuestions) ...[
        _note('Cặp âm này chưa đủ dữ liệu để luyện.', error: true),
        TextButton(
            onPressed: _saving ? null : () => _load(refresh: true),
            child: const Text('Tải lại cặp âm')),
      ],
      if (resume != null)
        TextButton(
            onPressed: _saving ? null : () => _start(),
            child: const Text('Bắt đầu lượt mới')),
      if (validQuestions && _progress.status != IpaSyncStatus.saved) _syncNote(),
      if (_actionError != null) _note(_actionError!, error: true),
      if (history.isNotEmpty) ...[
        const LearningSection('Lượt luyện gần đây',
            description:
                'Mỗi lượt được giữ riêng; luyện lại không thay kết quả cũ.'),
        for (final a in history.take(_historyVisible))
          Card(
              child: ListTile(
            title: Text(
                a.parentId == null ? 'Luyện cả cặp âm' : 'Luyện lại câu sai'),
            subtitle: Text(
                '${_date(a.startedAt)} · ${a.completed ? 'Hoàn thành' : '${a.answers.length}/${a.questionIds.length} câu'}'),
            trailing: a.completed
                ? Text('${a.correct(pair)}/${a.questionIds.length}',
                    style: _type.titleMedium)
                : const Icon(Icons.chevron_right),
            onTap: a.completed || _canResume(a, pair)
                ? () => _openAttempt(a)
                : null,
          )),
      ],
      if (_historyLoading) const CustomLoading(),
      if (_historyError) ...[
        _note('Chưa tải được lịch sử của cặp âm này.', error: true),
        TextButton(
            onPressed: _historyLoading ? null : () => _fetchHistory(pair),
            child: const Text('Thử tải lại lịch sử')),
      ],
      if (history.length > _historyVisible || (_moreHistory && !_historyError))
        TextButton(
            onPressed: _historyLoading
                ? null
                : () async {
                    setState(() => _historyVisible += 20);
                    if (_moreHistory && !_historyError) {
                      await _fetchHistory(pair);
                    }
                  },
            child: const Text('Xem lượt cũ hơn')),
      _note(
          'Nội dung tham khảo · Kết quả không dùng để xác nhận trình độ hoặc tính điểm IELTS.'),
    ]);
  }

  String _date(DateTime value) {
    final local = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)}';
  }

  Widget _practice() {
    final a = _attempt;
    if (a == null || !a.matches(_pair!)) {
      return const EmptyState(
          title: 'Nội dung đã thay đổi. Hãy mở lại cặp âm.');
    }
    final q = _pair!.questions.firstWhere((q) => q.id == a.currentId);
    final answered = a.selectedWord != null;
    return _scroll([
      LearningSessionProgressHeader(
        title: 'Phân biệt âm IPA',
        done: a.answers.length,
        total: a.questionIds.length,
        position: a.cursor + 1,
      ),
      const SizedBox(height: AppSpace.s16),
      Text('Bạn nghe được từ nào?',
          style: _type.titleMedium, textAlign: TextAlign.center),
      const SizedBox(height: AppSpace.s12),
      Center(
        child: Tooltip(
          message: _heard ? 'Nghe lại đề' : 'Nghe từ cần chọn',
          child: SizedBox.square(
            dimension: 56,
            child: FilledButton(
              style: FilledButton.styleFrom(padding: EdgeInsets.zero),
              onPressed:
                  _playing ? null : () => _play(q.targetWord,
                      target: true, questionId: q.id),
              child: Icon(_playing ? Icons.graphic_eq : Icons.volume_up_rounded,
                  size: 26),
            ),
          ),
        ),
      ),
      const SizedBox(height: AppSpace.s8),
      Text(_voiceLabel, textAlign: TextAlign.center, style: _type.bodySmall),
      if (IpaBundledCatalog.hasPartialSource(_pair) && !_partialSelected)
        _note(_partialAvailable
            ? 'Có mẫu Mỹ lưu sẵn cho câu này trong Giọng đọc.'
            : 'Chưa có mẫu lưu sẵn cho câu này.'),
      if (_audioError != null) _retryAudio(target: true),
      const SizedBox(height: AppSpace.s16),
      _choice(q, first: true),
      const SizedBox(height: AppSpace.s12),
      _choice(q, first: false),
      if (answered) ...[
        const SizedBox(height: AppSpace.s16),
        Semantics(
            liveRegion: true,
            child: Text('Từ vừa nghe: ${q.targetWord}',
                style: _type.titleMedium)),
        if (q.exampleSentence.isNotEmpty) Text(q.exampleSentence),
        if (q.meaningA.isNotEmpty) _note('${q.wordA} · ${q.meaningA}'),
        if (q.meaningB.isNotEmpty) _note('${q.wordB} · ${q.meaningB}'),
      ] else if (_audioError == null && !_heard)
        _note('Nhấn loa để nghe trước khi chọn.'),
      if (_actionError != null) _note(_actionError!, error: true),
      if (_progress.statusFor(a.id) != IpaSyncStatus.saved) _syncNote(a.id),
    ]);
  }

  Color get _success => _colors.brightness == Brightness.dark
      ? AppTheme.brandSuccess
      : AppTheme.success;

  Widget _choice(IpaQuestion q, {required bool first}) {
    final word = first ? q.wordA : q.wordB;
    final a = _attempt!;
    final answered = a.selectedWord != null;
    final selected = a.selectedWord == word;
    final correct = answered && word == q.targetWord;
    final color = correct
        ? _success
        : selected
            ? _colors.error
            : _colors.outlineVariant;
    final enabled = !answered && _heard && !_playing && !_saving &&
        _progress.lease.isCurrent;
    final foreground = correct
        ? LearningArea.vocabulary.foregroundFor(context)
        : selected ? _colors.onErrorContainer : _colors.onSurface;
    final fill = correct
        ? LearningArea.vocabulary.backgroundFor(context)
        : selected ? _colors.errorContainer : null;

    Widget label(String text, String ipa) => Wrap(
            spacing: AppSpace.s12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(text, style: _type.titleLarge?.copyWith(color: foreground)),
              if (ipa.trim().isNotEmpty)
                Text(ipa,
                    style: _type.titleMedium
                        ?.copyWith(color: selected || correct
                            ? foreground : _colors.onSurfaceVariant)),
            ]);

    return Semantics(
      selected: selected,
      button: true,
      enabled: enabled,
      child: Card(
        color: fill,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(color: color, width: selected || correct ? 2 : 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? () => _answer(q, word) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s16, vertical: AppSpace.s16),
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: Row(children: [
                  Icon(
                      correct
                          ? Icons.check_circle
                          : selected
                              ? Icons.cancel
                              : Icons.radio_button_unchecked,
                      semanticLabel: correct
                          ? 'Đáp án đúng'
                          : selected
                              ? 'Bạn đã chọn sai'
                              : null,
                      color: selected || correct
                          ? color
                          : _colors.onSurfaceVariant),
                  const SizedBox(width: AppSpace.s12),
                  // Lay out both labels so even wrapped choices have identical height.
                  Expanded(
                      child: Stack(alignment: Alignment.centerLeft, children: [
                    Visibility(
                        visible: first,
                        maintainSize: true,
                        maintainAnimation: true,
                        maintainState: true,
                        child: label(q.wordA, q.ipaA)),
                    Visibility(
                        visible: !first,
                        maintainSize: true,
                        maintainAnimation: true,
                        maintainState: true,
                        child: label(q.wordB, q.ipaB)),
                  ])),
                ])),
          ),
        ),
      ),
    );
  }

  Widget? _footer() {
    if (_loading || _loadError != null || !_progress.lease.isCurrent ||
        (_approvedReview && !_reviewLeaseIsCurrent)) {
      return null;
    }
    final pair = _pair;
    final a = _attempt;
    if (pair == null) return null;
    if (_page == _IpaPage.practice && a != null && !a.completed && a.matches(pair)) {
      return _practiceFooter();
    }
    if (_page == _IpaPage.detail) {
      final resume = _resume(pair);
      return _fixedFooter(PrimaryButton(
        label: resume != null ? 'Tiếp tục bài dở' : 'Bắt đầu luyện',
        loading: _saving,
        onPressed: !_saving && _canPractice(pair) &&
                _progress.canSave && _progress.localError == null
            ? () {
                if (resume != null) {
                  unawaited(_openAttempt(resume));
                } else {
                  unawaited(_start());
                }
              }
            : null,
      ));
    }
    if (_page == _IpaPage.result && a != null) {
      return _fixedFooter(SecondaryButton(
        label: 'Về cặp âm',
        onPressed: _saving ? null : _back,
      ));
    }
    return null;
  }

  Widget _fixedFooter(Widget button) => SafeArea(
    top: false,
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
              AppSpace.s12,
              AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
              AppSpace.s16),
          child: SizedBox(width: double.infinity, child: button),
        ),
      ),
    ),
  );

  Widget _practiceFooter() {
    final a = _attempt!;
    return SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
                  AppSpace.s16,
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
                  AppSpace.s24),
              child: SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(
                      label: a.cursor == a.questionIds.length - 1
                          ? 'Xem kết quả'
                          : 'Câu tiếp theo',
                      loading: _saving,
                      onPressed:
                          a.selectedWord != null && !_saving ? _next : null)),
            ),
          ),
        ));
  }

  Widget _result() {
    final a = _attempt;
    if (a == null) {
      return const EmptyState(title: 'Không đọc được kết quả lượt này.');
    }
    final correct = a.correct(_pair!);
    final contentMatches = a.matches(_pair!);
    final missed = contentMatches ? a.missed(_pair!) : <IpaQuestion>[];
    return _scroll([
      const LearningPageHeader(
          title: 'Bạn đã hoàn thành!',
          description: 'Xem lại những âm cần luyện thêm.'),
      const SizedBox(height: AppSpace.s20),
      _panel([
        Icon(Icons.task_alt_rounded, size: 40, color: _success),
        const SizedBox(height: AppSpace.s12),
        Text('$correct/${a.questionIds.length}',
            textAlign: TextAlign.center,
            style: _type.displaySmall?.copyWith(
                color: _success, fontWeight: FontWeight.bold)),
        Text(
            'câu đúng · ${(correct * 100 / a.questionIds.length).round()}% chính xác',
            textAlign: TextAlign.center),
        _note(a.parentId == null
            ? 'Lượt luyện cả cặp âm'
            : 'Lượt luyện lại câu sai · không thay kết quả bài trước'),
      ]),
      if (_canPractice(_pair!) &&
          _progress.statusFor(a.id) != IpaSyncStatus.saved) _syncNote(a.id),
      const SizedBox(height: AppSpace.s20),
      if (!contentMatches)
        _note(
            'Nội dung cặp âm đã thay đổi. Điểm lượt cũ được giữ theo đáp án lúc làm; hãy bắt đầu lượt mới.'),
      if (missed.isNotEmpty) ...[
        PrimaryButton(
            label: 'Luyện lại ${missed.length} câu sai',
            loading: _saving,
            onPressed: _saving || !_canPractice(_pair!)
                ? null
                : () => _start(retry: a)),
        const SizedBox(height: AppSpace.s12),
      ],
      SecondaryButton(
          label: 'Làm lại cả bài',
          onPressed: _saving || !_canPractice(_pair!) ? null : () => _start()),
      if (_actionError != null) _note(_actionError!, error: true),
      if (missed.isNotEmpty) ...[
        const LearningSection('Các câu cần luyện lại'),
        for (final q in missed) ...[
          _panel([
            Text('${q.wordA} / ${q.wordB}', style: _type.titleMedium),
            _note('Bạn chọn: ${a.answers[q.id]} · Đúng: ${q.targetWord}'),
            Wrap(spacing: AppSpace.s12, children: [
              TextButton.icon(
                  onPressed:
                      _playing ? null : () => _play(q.wordA, questionId: q.id),
                  icon: const Icon(Icons.volume_up_rounded),
                  label: Text(q.wordA)),
              TextButton.icon(
                  onPressed:
                      _playing ? null : () => _play(q.wordB, questionId: q.id),
                  icon: const Icon(Icons.volume_up_rounded),
                  label: Text(q.wordB)),
            ]),
            if (_audioError != null && _failedQuestionId == q.id) _retryAudio(),
          ]),
          const SizedBox(height: AppSpace.s12),
        ],
      ] else if (contentMatches)
        _note('Bạn đã phân biệt đúng tất cả các câu trong lượt này.'),
      _note(
          'Kết quả luyện nghe nội dung tham khảo, không quy đổi thành điểm IELTS.'),
    ]);
  }
}
