import 'setup_error.dart';
import '../core/storage/user_scope.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/network/supabase_service.dart';
import '../models/learner_onboarding.dart';
import 'auth_service.dart';
import 'survey_service.dart';
import 'entry_check_service.dart';
import '../features/placement_test/domain/entry_check.dart';

enum AuthEntryPoint { welcomeLogin, onboardingCompleted, sessionExpired }

enum AuthenticationPhase {
  initializing,
  unauthenticated,
  authenticating,
  authenticated,
  sessionExpired,
  profileLoading,
  profileIncomplete,
  onboardingRequired,
  ready,
  error
}

enum SetupStatus {
  loading,
  guest,
  consent,
  survey,
  claimDraft,
  conflict,
  ready,
  error
}

class LearnerSetup extends ChangeNotifier {
  LearnerSetup(this._client, this.survey, this._auth) {
    UserScope.instance.attach(_client);
    // A restored account waits on Welcome until this launch's Start action.
    // Keep the SDK session and server-derived destination intact.
    _welcomeAccountId = _client.auth.currentUser?.id;
    _subscription = _client.auth.onAuthStateChange.listen(
      _onAuthChange,
      onError: _onAuthError,
    );
    unawaited(refresh());
  }

  static final instance = LearnerSetup(
    SupabaseService.instance.client,
    SurveyService(),
    AuthService(),
  );
  static const termsVersion = 1;
  static const privacyVersion = 1;
  static const ageDeclaration = 'over16_or_guardian_consent';

  final SupabaseClient _client;
  final SurveyService survey;
  final AuthService _auth;
  late final StreamSubscription<AuthState> _subscription;
  SetupStatus _status = SetupStatus.loading;
  SetupStatus get status => _status;
  bool get hasValidSession =>
      _client.auth.currentSession?.isExpired == false &&
      _client.auth.currentUser?.id == _userId &&
      UserScope.instance.owner == _userId;
  String? get accountId => hasValidSession ? _userId : null;
  EntryCheckState? _entryCheck;
  bool _entryCheckSuspended = false;
  EntryCheckState? get entryCheck => hasValidSession ? _entryCheck : null;
  String? savedGoal;
  EntryCheckService createEntryCheckService() =>
      EntryCheckService(client: _client);
  bool get needsEntryCheck =>
      !_entryCheckSuspended &&
      entryCheck != null &&
      const {EntryCheckStatus.invited, EntryCheckStatus.inProgress}
          .contains(entryCheck!.status);

  Future<void> reloadEntryCheck({bool synchronize = true}) async {
    final generation = _generation;
    final userId = _userId;
    if (!hasValidSession || userId == null) return;
    final store = createEntryCheckService();
    final value = synchronize ? await store.restore() : await store.load();
    if (!_current(generation, userId)) return;
    _entryCheck = value;
    notifyListeners();
  }

  void suspendEntryCheck() {
    _entryCheckSuspended = true;
    if (!_disposed) notifyListeners();
  }

  String loadingMessage = 'Đang tải hồ sơ học tập…';
  String error = '';
  SetupError failure = const SetupError(SetupErrorKind.unknown);

  void _fail(Object exception) {
    failure = SetupError.classify(exception);
    error = failure.description;
    _set(SetupStatus.error);
  }

  String? oauthError;
  bool oauthBusy = false;
  bool oauthCancelled = false;
  bool sessionExpired = false;
  bool _returnToWelcomeAfterGoogle = false;
  String? _welcomeAccountId;
  bool get awaitingWelcomeContinue =>
      hasValidSession &&
      _welcomeAccountId == accountId &&
      const {SetupStatus.survey, SetupStatus.ready}.contains(_status);

  void returnToWelcome() {
    if (!hasValidSession ||
        !const {SetupStatus.survey, SetupStatus.ready}.contains(_status)) {
      return;
    }
    _welcomeAccountId = accountId;
    _returnToWelcomeAfterGoogle = false;
    notifyListeners();
  }

  void continueFromWelcome() {
    if (!awaitingWelcomeContinue) return;
    _welcomeAccountId = null;
    _returnToWelcomeAfterGoogle = false;
    notifyListeners();
  }

  bool _explicitSignOut = false;
  bool _rejectingExpiredSession = false;
  bool _acceptedBeforeGoogle = false;
  OnboardingDraft? _googleDraft;
  String? _googleDraftOwner;
  int _googleAttempt = 0;

  void _clearGoogleDraft() {
    ++_googleAttempt;
    _googleDraft = null;
    _googleDraftOwner = null;
  }

  String? _userId;
  String? _completedDraftId;
  int _surveyRevision = 0;
  String? surveySaveError;
  Future<bool>? _savingSurvey;
  Future<void> Function()? _retry;
  int _generation = 0;
  bool _disposed = false;

  AuthenticationPhase get authenticationPhase {
    if (oauthBusy) return AuthenticationPhase.authenticating;
    if (sessionExpired && _status == SetupStatus.guest) {
      return AuthenticationPhase.sessionExpired;
    }
    return switch (_status) {
      SetupStatus.loading => _userId == null
          ? AuthenticationPhase.initializing
          : AuthenticationPhase.profileLoading,
      SetupStatus.guest => AuthenticationPhase.unauthenticated,
      SetupStatus.consent => AuthenticationPhase.authenticated,
      SetupStatus.survey => AuthenticationPhase.onboardingRequired,
      SetupStatus.claimDraft ||
      SetupStatus.conflict =>
        AuthenticationPhase.profileIncomplete,
      SetupStatus.ready => AuthenticationPhase.ready,
      SetupStatus.error => AuthenticationPhase.error,
    };
  }

  bool _current(int generation, String? userId) =>
      !_disposed &&
      _generation == generation &&
      _client.auth.currentUser?.id == userId;

  void _set(SetupStatus value) {
    if (_disposed) return;
    _status = value;
    notifyListeners();
  }

  void _onAuthChange(AuthState data) {
    final userId = _client.auth.currentUser?.id;
    if (_googleDraft != null) {
      if (userId == null ||
          (_googleDraftOwner != null && _googleDraftOwner != userId)) {
        _clearGoogleDraft();
      } else {
        _googleDraftOwner = userId;
      }
    }
    if (data.event == AuthChangeEvent.passwordRecovery &&
        data.session?.accessToken == _client.auth.currentSession?.accessToken &&
        data.session != null) {
      unawaited(_rejectRecovery());
      return;
    }
    if (userId == _userId &&
        data.event != AuthChangeEvent.signedOut &&
        data.event != AuthChangeEvent.userUpdated &&
        (data.session?.isExpired != true || _status == SetupStatus.loading)) {
      return;
    }
    if (userId == null) {
      _welcomeAccountId = null;
      _returnToWelcomeAfterGoogle = false;
      _clearGoogleDraft();
      _acceptedBeforeGoogle = false;
      _explicitSignOut = !_rejectingExpiredSession &&
          data.signOutReason == SignOutReason.userInitiated;
      sessionExpired = _rejectingExpiredSession ||
          (data.event == AuthChangeEvent.signedOut &&
              data.signOutReason != SignOutReason.userInitiated);
      _rejectingExpiredSession = false;
      // The SDK has ended the session. Do not hold Welcome behind cache I/O
      // or a profile read belonging to the account that just signed out.
      ++_generation;
      _userId = null;
      _entryCheck = null;
      _entryCheckSuspended = false;
      savedGoal = null;
      _surveyRevision = 0;
      _completedDraftId = null;
      _savingSurvey = null;
      surveySaveError = null;
      oauthBusy = false;
      oauthError = null;
      survey.selectAccount(null);
      _retry = refresh;
      _set(SetupStatus.guest);
      unawaited(_clearLocalProfile());
      return;
    } else {
      if (_returnToWelcomeAfterGoogle) _welcomeAccountId = userId;
      _explicitSignOut = false;
      sessionExpired = false;
    }
    oauthBusy = false;
    oauthError = null;
    unawaited(refresh());
  }

  Future<void> _rejectRecovery() async {
    try {
      await _auth.signOut();
    } catch (_) {
      ++_generation;
      error = 'Không thể đóng phiên cũ. Vui lòng đăng xuất và thử lại.';
      _retry = _rejectRecovery;
      _set(SetupStatus.error);
    }
  }

  Future<void> _clearLocalProfile() async {
    try {
      await _auth.clearSignedOutProfile();
    } catch (_) {
      // Cached presentation fields do not control authentication.
    }
  }

  void _onAuthError(Object exception, StackTrace stack) {
    if (_disposed) return;
    if (_client.auth.currentSession?.isExpired == true) {
      _clearGoogleDraft();
      ++_generation;
      _retry = refresh;
      _fail(exception);
      return;
    }
    if (!oauthBusy || _client.auth.currentUser != null) return;
    _clearGoogleDraft();
    _acceptedBeforeGoogle = false;
    oauthBusy = false;
    oauthCancelled =
        exception is AuthException && exception.code == 'access_denied';
    oauthError = exception is AuthException && exception.code == 'access_denied'
        ? 'Đăng nhập đã được hủy. Bạn có thể tiếp tục bất cứ lúc nào.'
        : 'Không thể hoàn tất đăng nhập Google. Kiểm tra kết nối và thử lại.';
    notifyListeners();
  }

  Future<void> beginGoogle(AuthEntryPoint entry,
      {bool acceptedConsent = false}) async {
    if (_disposed || oauthBusy || _client.auth.currentUser != null) return;
    _clearGoogleDraft();
    final attempt = _googleAttempt;
    oauthBusy = true;
    _returnToWelcomeAfterGoogle = entry == AuthEntryPoint.welcomeLogin;
    oauthCancelled = false;
    _acceptedBeforeGoogle = acceptedConsent;
    oauthError = null;
    notifyListeners();
    try {
      await survey.prepareGoogle(
          fromSurvey: entry == AuthEntryPoint.onboardingCompleted);
      if (_disposed ||
          attempt != _googleAttempt ||
          _client.auth.currentUser != null) {
        return;
      }
      final guest = survey.guestDraft;
      if (entry == AuthEntryPoint.onboardingCompleted &&
          guest?.complete == true &&
          guest?.status == DraftStatus.pendingAuthentication) {
        _googleDraft = guest;
      }
      final result = await _auth.signInWithGoogle();
      if (_disposed ||
          attempt != _googleAttempt ||
          _client.auth.currentUser != null) {
        return;
      }
      if (result['success'] != true) {
        oauthCancelled = result['cancelled'] == true;
        _clearGoogleDraft();
        _acceptedBeforeGoogle = false;
        oauthBusy = false;
        oauthError = result['message'] as String?;
        await survey.prepareGoogle(fromSurvey: false);
      }
    } catch (_) {
      if (_disposed || attempt != _googleAttempt) return;
      _clearGoogleDraft();
      _acceptedBeforeGoogle = false;
      oauthBusy = false;
      oauthError = 'Không thể mở đăng nhập Google. Vui lòng thử lại.';
    }
    if (!_disposed) notifyListeners();
  }

  void dismissExpired() {
    sessionExpired = false;
    if (!_disposed) notifyListeners();
  }

  void returnedWithoutAuthentication(
      {bool revokeConsent = true, bool notify = true}) {
    if (_disposed || _client.auth.currentUser != null) return;
    if (revokeConsent) {
      _acceptedBeforeGoogle = false;
      _clearGoogleDraft();
    }
    if (!oauthBusy) return;
    oauthBusy = false;
    oauthCancelled = true;
    oauthError = 'Đăng nhập chưa hoàn tất. Bạn có thể tiếp tục bất cứ lúc nào.';
    // Keep the draft intent in case a callback is still being exchanged.
    if (notify) notifyListeners();
  }

  Future<void>? _refreshing;
  String? _refreshOwner;

  Future<void> refresh() {
    if (_disposed) return Future.value();
    final owner = _client.auth.currentUser?.id;
    if (_refreshing != null && _refreshOwner == owner) return _refreshing!;
    if (_status == SetupStatus.loading &&
        _generation > 0 &&
        _userId == owner &&
        _refreshing == null) {
      return Future.value();
    }
    _refreshOwner = owner;
    final completer = Completer<void>();
    final pending = completer.future;
    _refreshing = pending;
    unawaited(() async {
      try {
        await _refresh();
        completer.complete();
      } catch (error, stack) {
        completer.completeError(error, stack);
      } finally {
        if (identical(_refreshing, pending)) _refreshing = null;
      }
    }());
    return pending;
  }

  Future<void> _refresh() async {
    final generation = ++_generation;
    final userId = _client.auth.currentUser?.id;
    final accountChanged = _userId != userId;
    if (userId != null && _returnToWelcomeAfterGoogle) {
      _welcomeAccountId = userId;
      oauthBusy = false;
    }
    _userId = userId;
    if (accountChanged) {
      _entryCheck = null;
      _entryCheckSuspended = false;
      savedGoal = null;
      _surveyRevision = 0;
      _savingSurvey = null;
      surveySaveError = null;
    }
    _retry = refresh;
    survey.selectAccount(userId);
    loadingMessage =
        userId == null ? 'Đang mở StudyDeck AI…' : 'Đang tải hồ sơ học tập…';
    _set(SetupStatus.loading);
    try {
      if (accountChanged) {
        await _auth.clearProfilePresentation();
        if (!_current(generation, userId)) return;
      }
      await survey.loadSurveyData();
      if (!_current(generation, userId)) return;
      if (userId == null) {
        final prefs = await SharedPreferences.getInstance();
        if (!_current(generation, userId)) return;
        if (!_explicitSignOut && prefs.getBool('is_logged_in') == true) {
          // A presentation cache is not evidence of an expired Auth session.
          // A cold start without a session stays on Welcome until user action.
          await _clearLocalProfile();
          if (!_current(generation, userId)) return;
        }
        _set(SetupStatus.guest);
        return;
      }

      if (_client.auth.currentSession?.isExpired == true) {
        try {
          await _client.auth.refreshSession();
        } on AuthException catch (exception) {
          if (!_current(generation, userId)) return;
          if (const {
            'refresh_token_not_found',
            'refresh_token_already_used',
            'session_not_found',
            'bad_jwt'
          }.contains(exception.code)) {
            _rejectingExpiredSession = true;
            await _auth.signOut();
            return;
          }
          rethrow;
        }
        if (!_current(generation, userId)) return;
        if (_client.auth.currentSession?.isExpired != false) {
          throw const FormatException(
              'Session refresh did not restore a valid session');
        }
      }

      final prefs = await SharedPreferences.getInstance();
      if (!_current(generation, userId)) return;
      await prefs.setBool('is_logged_in', true);
      if (!_current(generation, userId)) {
        if (_client.auth.currentSession == null) await _clearLocalProfile();
        return;
      }

      final row = await _readOnboarding(userId);
      if (!_current(generation, userId)) return;
      final consent = row?.hasConsent(
              terms: termsVersion,
              privacy: privacyVersion,
              age: ageDeclaration) ==
          true;
      if (!consent) {
        if (_acceptedBeforeGoogle) {
          await acceptConsent();
        } else {
          _set(SetupStatus.consent);
        }
        return;
      }
      _acceptedBeforeGoogle = false;

      final completed = row?.complete == true;
      _surveyRevision = row?.surveyRevision ?? 0;
      _completedDraftId = row?.completedDraftId;
      final responses = row?.data['responses'];
      savedGoal = responses is Map && responses['goal'] is String
          ? responses['goal'] as String
          : null;
      // Anonymous drafts are never used as the identity or setup of a Google user.
      survey.discardGuestDraft();
      _clearGoogleDraft();
      final draft = survey.draft;
      if (draft?.status == DraftStatus.pendingSync && draft!.complete) {
        final action = draft.hasAnswers ? 'complete' : 'skip';
        if (row?.confirmsSurvey(draft.id, draft.responses,
                draft.skippedSteps.map((s) => s.name).toSet(), action) ==
            true) {
          await survey.finishSync(userId, draft);
        } else if (completed) {
          _set(SetupStatus.conflict);
          return;
        } else {
          await _sync(userId, generation, draft, inviteEntryCheck: true);
          return;
        }
      }
      if (!_current(generation, userId)) return;
      if (!completed && row != null) {
        await survey.restoreServerAnswers(userId, row.draftResponses, null,
            draftId: row.surveyDraftId,
            skippedSteps: {
              for (final step in SurveyStep.values)
                if (row.skippedQuestions.contains(step.name)) step,
            });
        if (!_current(generation, userId)) return;
      }
      survey.selectAccount(userId,
          savedStudyMinutes: row?.studyMinutes,
          savedPracticePriority: row?.practicePriority);
      await _readEntryCheckSafely();
      if (!_current(generation, userId)) return;
      _set(completed ? SetupStatus.ready : SetupStatus.survey);
    } catch (exception) {
      if (_current(generation, userId)) {
        _fail(exception);
      }
    }
  }

  Future<void> acceptConsent() async {
    final userId = _userId;
    if (userId == null ||
        (_status != SetupStatus.consent &&
            _status != SetupStatus.error &&
            !(_status == SetupStatus.loading && _acceptedBeforeGoogle))) {
      return;
    }
    final generation = ++_generation;
    _acceptedBeforeGoogle = false;
    _retry = acceptConsent;
    loadingMessage = 'Đang lưu xác nhận của bạn…';
    _set(SetupStatus.loading);
    try {
      await _client.rpc<void>('accept_learner_consent', params: {
        'p_expected_user_id': userId,
        'p_terms_version': termsVersion,
        'p_privacy_version': privacyVersion,
        'p_age_declaration': ageDeclaration,
      }).timeout(const Duration(seconds: 20));
      if (_current(generation, userId)) await _refresh();
    } catch (exception) {
      if (_current(generation, userId)) {
        _fail(exception);
      }
    }
  }

  Future<void> submitSurvey() async {
    final userId = _userId;
    if (userId == null ||
        !const {SetupStatus.survey, SetupStatus.ready, SetupStatus.error}
            .contains(_status)) {
      return;
    }
    final generation = ++_generation;
    _retry = submitSurvey;
    loadingMessage = 'Đang hoàn tất khảo sát…';
    _set(SetupStatus.loading);
    try {
      await survey.markForSync(userId);
      if (_current(generation, userId)) await _refresh();
    } catch (exception) {
      if (_current(generation, userId)) _fail(exception);
    }
  }

  Future<void> resolveConflict({required bool replace}) async {
    final userId = _userId;
    final draft = survey.draft;
    if (_status != SetupStatus.conflict || userId == null || draft == null) {
      return;
    }
    final generation = ++_generation;
    _retry = refresh;
    if (replace) {
      await _sync(userId, generation, draft, replace: true);
      return;
    }
    _set(SetupStatus.loading);
    try {
      await survey.keepForLater(userId);
      if (_current(generation, userId)) await _refresh();
    } catch (exception) {
      if (_current(generation, userId)) _fail(exception);
    }
  }

  Future<void> resolveGuestDraft(
      {required bool useDraft, bool submit = true}) async {
    final userId = _userId;
    if (_status != SetupStatus.claimDraft || userId == null) return;
    final generation = ++_generation;
    _retry = refresh;
    _set(SetupStatus.loading);
    try {
      if (useDraft) {
        await survey.claimGuestDraft(userId);
        if (!_current(generation, userId)) return;
        if (!submit) await survey.keepForLater(userId);
      } else {
        await survey.deferGuestDraft(userId);
      }
      if (_current(generation, userId)) await _refresh();
    } catch (exception) {
      if (_current(generation, userId)) _fail(exception);
    }
  }

  Future<void> _sync(String userId, int generation, OnboardingDraft draft,
      {bool replace = false, bool inviteEntryCheck = false}) async {
    _retry = () async {
      if (_userId != userId || _client.auth.currentUser?.id != userId) return;
      await _sync(userId, ++_generation, draft,
          replace: replace, inviteEntryCheck: inviteEntryCheck);
    };
    loadingMessage = 'Đang hoàn tất khảo sát…';
    _set(SetupStatus.loading);
    try {
      final action = draft.hasAnswers ? 'complete' : 'skip';
      await _client.rpc<void>('save_learner_setup', params: {
        'p_expected_user_id': userId,
        'p_draft_id': draft.id,
        'p_responses': draft.responses,
        'p_skipped_questions': [
          for (final step in SurveyStep.values)
            if (draft.skippedSteps.contains(step)) step.name
        ],
        'p_action': action,
        'p_expected_revision': _surveyRevision,
        'p_replace': replace,
        'p_expected_draft_id': _completedDraftId,
      }).timeout(const Duration(seconds: 20));
      if (!_current(generation, userId)) return;
      final saved = await _readOnboarding(userId);
      if (!_current(generation, userId)) return;
      if (saved?.confirmsSurvey(draft.id, draft.responses,
              draft.skippedSteps.map((s) => s.name).toSet(), action) !=
          true) {
        _syncError();
        return;
      }
      _surveyRevision = saved!.surveyRevision;
      _completedDraftId = saved.completedDraftId;
      await survey.finishSync(userId, draft);
      if (!_current(generation, userId)) return;
      if (inviteEntryCheck && !replace) {
        try {
          await createEntryCheckService().inviteIfAbsent(synchronize: false);
        } catch (_) {/* Optional test invitation cannot block Home. */}
        if (!_current(generation, userId)) return;
      }
      survey.selectAccount(userId,
          savedStudyMinutes: draft.studyMinutes,
          savedPracticePriority: draft.practicePriority);
      savedGoal = draft.responses['goal'] as String?;
      await _readEntryCheckSafely();
      if (!_current(generation, userId)) return;
      _set(SetupStatus.ready);
    } on PostgrestException catch (exception) {
      if (!_current(generation, userId)) return;
      if (exception.code == '23505') {
        await _refresh();
      } else {
        _fail(exception);
      }
    } catch (exception) {
      if (_current(generation, userId)) _fail(exception);
    }
  }

  void _syncError() {
    failure = const SetupError(SetupErrorKind.unknown);
    error =
        'Chưa thể hoàn tất khảo sát. Câu trả lời của bạn vẫn được giữ trong phiên này.';
    _set(SetupStatus.error);
  }

  Future<void> _readEntryCheckSafely() async {
    final generation = _generation;
    final owner = _userId;
    try {
      final value = await createEntryCheckService().restore();
      if (_current(generation, owner)) _entryCheck = value;
    } catch (_) {
      // Its independent draft remains intact; the test is optional.
      if (_current(generation, owner)) _entryCheck = null;
    }
  }

  Future<LearnerOnboarding?> _readOnboarding(String userId) async {
    final row = await _client.rpc<Map<String, dynamic>>('get_learner_setup',
        params: {
          'p_expected_user_id': userId
        }).timeout(const Duration(seconds: 20));
    return LearnerOnboarding(row, expectedUserId: userId);
  }

  Future<bool> saveSurveyProgress() {
    if (_savingSurvey != null) return _savingSurvey!;
    final future = _saveSurveyProgress();
    _savingSurvey = future;
    return future.whenComplete(() {
      if (identical(_savingSurvey, future)) _savingSurvey = null;
    });
  }

  Future<bool> _saveSurveyProgress() async {
    final userId = _userId;
    final draft = survey.draft;
    final generation = _generation;
    if (userId == null ||
        !hasValidSession ||
        _status != SetupStatus.survey ||
        draft == null) {
      return false;
    }
    surveySaveError = null;
    try {
      await _client.rpc<void>('save_learner_setup', params: {
        'p_expected_user_id': userId,
        'p_draft_id': draft.id,
        'p_responses': draft.validResponses,
        'p_skipped_questions': [
          for (final step in SurveyStep.values)
            if (draft.skippedSteps.contains(step)) step.name
        ],
        'p_action': 'draft',
        'p_expected_revision': _surveyRevision,
        'p_replace': false,
        'p_expected_draft_id': _completedDraftId,
      }).timeout(const Duration(seconds: 20));
      if (!_current(generation, userId)) return false;
      final saved = await _readOnboarding(userId);
      if (!_current(generation, userId)) return false;
      if (saved?.confirmsSurvey(draft.id, draft.validResponses,
              draft.skippedSteps.map((s) => s.name).toSet(), 'draft') !=
          true) {
        throw const FormatException('Survey save was not confirmed');
      }
      _surveyRevision = saved!.surveyRevision;
      return true;
    } catch (_) {
      if (_current(generation, userId)) {
        surveySaveError = 'Chưa lưu được lựa chọn. Vui lòng thử lại.';
        notifyListeners();
      }
      return false;
    }
  }

  Future<void> skipSurvey() async {
    if (!hasValidSession || _status != SetupStatus.survey) return;
    final generation = _generation;
    final owner = _userId;
    await survey.skipAllQuestions();
    if (_current(generation, owner)) await submitSurvey();
  }

  Future<void> reauthenticate() async {
    if (_disposed ||
        _status != SetupStatus.error ||
        failure.kind != SetupErrorKind.session) {
      return;
    }
    final generation = ++_generation;
    final owner = _client.auth.currentUser?.id;
    _retry = reauthenticate;
    _set(SetupStatus.loading);
    try {
      await _auth.signOut().timeout(const Duration(seconds: 20));
      if (_disposed || _client.auth.currentUser != null) return;
      await beginGoogle(AuthEntryPoint.sessionExpired);
    } catch (exception) {
      if (_current(generation, owner)) _fail(exception);
    }
  }

  Future<void> retry() async {
    if (_status == SetupStatus.error) await _retry?.call();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription.cancel();
    super.dispose();
  }
}
