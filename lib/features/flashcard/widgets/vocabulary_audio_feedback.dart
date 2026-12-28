import 'dart:async';

import 'package:flutter/material.dart';

import '../../../services/tts_service.dart';

// The audio service is a singleton: a newer vocabulary request retires all
// feedback and alternative actions from earlier vocabulary requests, even
// within the same mounted topic or deck and the same learner lease.
int _latestWordFeedbackRequest = 0;

/// Visible feedback for actual vocabulary playback. Known bundled words use
/// their real fixed US source; explicit device mode remains UK/US. A failure
/// never becomes a heard result. A device failure can offer a deliberate
/// one-time bundled alternative for an exact known word.
Future<String?> playVocabularyWord(
  BuildContext context,
  TtsService tts,
  String word, {
  required Object owner,
  required bool Function() isCurrent,
  bool announce = true,
  bool announceFailure = true,
  bool forceBundled = false,
  double? speechRateOverride,
}) async {
  if (!context.mounted || !isCurrent()) return null;
  final request = ++_latestWordFeedbackRequest;
  bool current() => request == _latestWordFeedbackRequest &&
      context.mounted && isCurrent();
  try {
    final source = await tts.speakWordAndWait(
      word,
      playbackOwner: owner,
      isCurrent: current,
      forceBundled: forceBundled,
      speechRateOverride: speechRateOverride,
    );
    if (!context.mounted || !current()) return null;
    if (announce) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(
        content: Text(source),
        duration: const Duration(milliseconds: 1400),
      ));
    }
    return source;
  } catch (error) {
    if (!context.mounted || !current() || !announceFailure) return null;
    final message = error is TtsPlaybackException
        ? error.message : 'Chưa phát được âm thanh. Vui lòng thử lại.';
    if (message == 'Đã hủy phát âm thanh.') return null;
    // A one-time alternate is offered only after explicitly selected device
    // playback fails, never on stale ownership or an unknown word.
    final canTryBundled = !forceBundled &&
        tts.wordSource == VocabularyWordSource.device &&
        await tts.hasBundledWord(word);
    if (!context.mounted || !current()) return null;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(
      content: Text(canTryBundled
          ? '$message\nCó bản Mỹ lưu sẵn của StudyDeck.'
          : message),
      // Keep the explicit fallback readable at 320 dp / large text.
      actionOverflowThreshold: 0.15,
      action: canTryBundled ? SnackBarAction(
        label: 'Nghe Mỹ',
        onPressed: () {
          if (!context.mounted || !current()) return;
          unawaited(playVocabularyWord(context, tts, word,
              owner: owner, isCurrent: isCurrent,
              forceBundled: true, speechRateOverride: speechRateOverride));
        },
      ) : null,
    ));
    return null;
  }
}
