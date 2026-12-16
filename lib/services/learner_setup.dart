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
  bool sessionExpired = false;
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
      _clearGoogleDraft();
      _acceptedBeforeGoogle = false;
      _explicitSignOut = !_rejectingExpiredSession &&
          data.signOutReason == SignOutReason.userInitiated;
      sessionExpired = _rejectingExpiredSession ||
          (data.event == AuthChangeEvent.signedOut &&
              data.signOutReason != SignOutReason.userInitiated);
      _rejectingExpiredSession = false;
      unawaited(_clearLocalProfile());
    } else {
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
    _userId = userId;
    if (accountChanged) {
      _entryCheck = null;
      _entryCheckSuspended = false;
      savedGoal = null;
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
          sessionExpired = true;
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
      final responses = row?.data['responses'];
      savedGoal = responses is Map && responses['goal'] is String
          ? responses['goal'] as String
          : null;
      var guest = survey.guestDraft;
      // The survey CTA already authorizes saving this exact draft in the
      // current Google attempt. Persisted intent alone never authorizes a claim.
      if (!completed &&
          _googleDraftOwner == userId &&
          guest != null &&
          guest.complete &&
          guest.status == DraftStatus.pendingAuthentication &&
          guest.id == _googleDraft?.id &&
          guest.updatedAt == _googleDraft?.updatedAt &&
          !guest.dismissedBy.contains(userId) &&
          survey.draft == null &&
          (responses is! Map || responses.isEmpty)) {
        await survey.claimGuestDraft(userId,
            expectedDraft: _googleDraft,
            isCurrent: () =>
                _current(generation, userId) && _googleDraftOwner == userId);
        if (!_current(generation, userId)) return;
        _clearGoogleDraft();
        guest = survey.guestDraft;
      } else {
        _clearGoogleDraft();
      }
      if (!completed &&
          survey.draft == null &&
          (guest?.status == DraftStatus.pendingAuthentication ||
              (guest?.status == DraftStatus.inProgress &&
                  !guest!.dismissedBy.contains(userId) &&
                  survey.draft == null))) {
        _set(SetupStatus.claimDraft);
        return;
      }

      if (!completed && row != null) {
        final responses = row.data['responses'];
        await survey.restoreServerAnswers(
            userId,
            responses is Map ? Map<String, dynamic>.from(responses) : {},
            row.studyMinutes);
        if (!_current(generation, userId)) return;
      }

      _completedDraftId = row?.completedDraftId;
      final draft = survey.draft;
      if (draft?.status == DraftStatus.pendingSync && draft!.complete) {
        if (row?.confirmsDraft(draft.id, draft.responses, draft.studyMinutes) ==
            true) {
          await survey.finishSync(userId, draft);
        } else if (completed) {
          _set(SetupStatus.conflict);
          return;
        } else {
          await _sync(userId, generation, draft, inviteEntryCheck: !completed);
          return;
        }
      }
      if (!_current(generation, userId)) return;
      survey.selectAccount(userId,
          savedStudyMinutes: row?.studyMinutes,
          savedPracticePriority: row?.practicePriority);
      _entryCheck = await createEntryCheckService().restore();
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
    loadingMessage = 'Đang lưu lộ trình học tập của bạn…';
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
    loadingMessage = 'Đang lưu lộ trình học tập của bạn…';
    _set(SetupStatus.loading);
    try {
      // Only the new-setup save path enrolls an account. Persist the independent
      // invitation before the RPC so a lost acknowledgement can be retried.
      // The router cannot expose it until onboarding itself is confirmed ready.
      if (inviteEntryCheck && !replace) {
        await createEntryCheckService().inviteIfAbsent(synchronize: false);
        if (!_current(generation, userId)) return;
      }
      await _client.rpc<void>('complete_learner_onboarding_priority', params: {
        'p_expected_user_id': userId,
        'p_draft_id': draft.id,
        'p_responses': draft.responses,
        'p_study_minutes': draft.studyMinutes,
        'p_replace': replace,
        'p_expected_draft_id': _completedDraftId,
      }).timeout(const Duration(seconds: 20));
      if (!_current(generation, userId)) return;
      final saved = await _readOnboarding(userId);
      if (!_current(generation, userId)) return;
      if (saved?.confirmsDraft(draft.id, draft.responses, draft.studyMinutes) !=
          true) {
        _syncError();
        return;
      }
      await survey.finishSync(userId, draft);
      if (!_current(generation, userId)) return;
      survey.selectAccount(userId,
          savedStudyMinutes: draft.studyMinutes,
          savedPracticePriority: draft.practicePriority);
      savedGoal = draft.responses['goal'] as String?;
      _entryCheck = await createEntryCheckService().restore();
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
    error = 'Chưa thể lưu lộ trình. Kết quả khảo sát của bạn vẫn được giữ lại.';
    _set(SetupStatus.error);
  }

  Future<LearnerOnboarding?> _readOnboarding(String userId) async {
    final row = await _client
        .from('learner_onboarding')
        .select(LearnerOnboarding.columns)
        .eq('user_id', userId)
        .maybeSingle()
        .timeout(const Duration(seconds: 20));
    return row == null ? null : LearnerOnboarding(row, expectedUserId: userId);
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
