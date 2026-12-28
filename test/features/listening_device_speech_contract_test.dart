import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_hub_screen.dart';
import 'package:studydeck_ai/services/listening_service.dart';

class _CatalogFixture extends ListeningService {
  @override
  Future<List<ListeningTest>> fetchTests({bool forceRefresh = false}) async => [];
}

/// This channel fixture models the pinned FlutterTts 4.2.5 protocol, not
/// acoustic playback. The real Dart adapter and the original Hub route use
/// this shared channel, without an injected ListeningReferenceSpeech.
class _SpeechChannel {
  static const channel = MethodChannel('flutter_tts');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  bool awaitCompletion = false;
  Object? availability = true, localeAck = 1, modeAck = 1;
  Completer<Object?>? awaitedSpeech, dispatchHold, modeHold;
  Completer<Object?>? _activeDispatch;

  _SpeechChannel() {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'awaitSpeakCompletion':
          if (call.arguments == true) {
            awaitCompletion = true;
            return 1;
          }
          final acknowledgement = modeHold == null
              ? modeAck : await modeHold!.future;
          if (acknowledgement == 1) awaitCompletion = false;
          return acknowledgement;
        case 'isLanguageAvailable':
          return availability;
        case 'setLanguage':
          return localeAck;
        case 'speak':
          if (awaitCompletion) {
            // Native/Browser await mode can take the full transcript length;
            // it is not the short dispatch acknowledgement expected here.
            final pending = awaitedSpeech = Completer<Object?>();
            return pending.future;
          }
          final hold = dispatchHold;
          if (hold != null) {
            _activeDispatch = hold;
            return hold.future.whenComplete(() {
              if (identical(_activeDispatch, hold)) _activeDispatch = null;
            });
          }
          return kIsWeb ? null : 1;
        case 'stop':
          final pending = awaitedSpeech;
          if (pending != null && !pending.isCompleted) pending.complete(0);
          awaitedSpeech = null;
          // A prior stop retires only an actual in-flight speak, not an
          // upcoming fixture hold configured before the next play request.
          final dispatch = _activeDispatch;
          _activeDispatch = null;
          if (dispatch != null && !dispatch.isCompleted) dispatch.complete(0);
          return 1;
        default:
          return 1;
      }
    });
  }

  int get speakCount => calls.where((call) => call.method == 'speak').length;

  Future<void> emit(String event) async {
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall(event, true)),
      null,
    );
  }

  void close() {
    final pending = awaitedSpeech;
    if (pending != null && !pending.isCompleted) pending.complete(0);
    for (final hold in [dispatchHold,modeHold,_activeDispatch]) {
      if (hold != null && !hold.isCompleted) hold.complete(0);
    }
    messenger.setMockMethodCallHandler(channel, null);
  }
}

Future<void> _show(WidgetTester tester, Finder target, {bool up = false}) async {
  if (target.evaluate().isEmpty) {
    final list = find.byType(ListView).first;
    final scrollable = find.descendant(of:list,matching:find.byType(Scrollable)).first;
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(up ? position.maxScrollExtent : 0);
    await tester.pumpAndSettle();
    for (var step=0;step<300 && target.evaluate().isEmpty;step++) {
      final next=(position.pixels+(up ? -120 : 120))
          .clamp(0,position.maxScrollExtent).toDouble();
      if (position.pixels==next) break;
      position.jumpTo(next);
      await tester.pumpAndSettle();
    }
  }
  expect(target,findsOneWidget);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target, {bool up = false}) async {
  await _show(tester,target,up:up);
  expect(target.hitTestable(),findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openOriginal(WidgetTester tester,
    {double width=390,bool dark=false}) async {
  tester.view.devicePixelRatio=1;
  tester.view.physicalSize=Size(width,844);
  addTearDown(tester.view.reset);
  UserScope.instance.selectForTesting('device-speech-contract-owner');
  await tester.pumpWidget(MaterialApp(
    theme:dark ? AppTheme.darkTheme : AppTheme.lightTheme,
    builder:(context,child)=>MediaQuery(
      data:MediaQuery.of(context).copyWith(textScaler:const TextScaler.linear(1.5)),
      child:child!,
    ),
    home:ListeningHubScreen(archivedFixtureIds: const ['studydeck-listening-original-v1', 'studydeck-listening-original-02-v1'], 
      originalAudioFactory:()=>throw StateError('No automatic bundled fallback'),
    ),
  ));
  await tester.pumpAndSettle();
  await _tap(tester,find.byKey(ValueKey(dark
      ? 'listening-studydeck-original-02' : 'listening-studydeck-original')));
  await _tap(tester,find.text('Chọn giọng đọc thiết bị'),up:true);
  expect(find.text('Bản đọc máy'),findsOneWidget);
}

Future<void> _heard(WidgetTester tester,int count) async {
  await _show(tester,find.byKey(const ValueKey('original-listening-heard')),up:true);
  expect(find.text('Đã nghe trọn vẹn $count/4 Part'),findsOneWidget);
}

Future<void> _leave(WidgetTester tester,_SpeechChannel fixture) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  fixture.close();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ListeningService.overrideForTesting = _CatalogFixture();
  });
  tearDown(() {
    ListeningService.overrideForTesting = null;
    UserScope.instance.selectForTesting(null);
  });

  for (final width in [320.0,390.0]) {
    for (final dark in [false,true]) {
      testWidgets('device speech restores dispatch mode after a prior checked route $width dark=$dark',
          (tester) async {
        expect(kIsWeb || defaultTargetPlatform==TargetPlatform.android,isTrue);
        final fixture=_SpeechChannel();
        // Real FlutterTts Dart API sets global native/browser completion mode;
        // the next screen creates a different instance on the same channel.
        await FlutterTts().awaitSpeakCompletion(true);
        expect(fixture.awaitCompletion,isTrue);
        try {
          await _openOriginal(tester,width:width,dark:dark);
          final play=find.byTooltip('Nghe bản đọc máy');
          await _tap(tester,play,up:true);
          expect(fixture.speakCount,1);
          expect(fixture.awaitCompletion,isFalse,
              reason:'Long Listening speech must not inherit checked await mode');
          final methods=fixture.calls.map((call)=>call.method).toList();
          final lastMode=fixture.calls.lastIndexWhere((call)=>
              call.method=='awaitSpeakCompletion' && call.arguments==false);
          expect(lastMode,greaterThanOrEqualTo(0));
          expect(lastMode,lessThan(methods.indexOf('speak')));
          expect(methods,contains('isLanguageAvailable'));
          await _heard(tester,0);

          // A dispatch result (including Web null) is not heard. Even an end
          // before start must not count for this raw plugin adapter.
          await fixture.emit('speak.onComplete');
          await tester.pumpAndSettle();
          await _heard(tester,0);
          await fixture.emit('speak.onStart');
          await tester.pumpAndSettle();
          expect(find.byTooltip('Tạm dừng'),findsOneWidget);
          await fixture.emit('speak.onComplete');
          await tester.pumpAndSettle();
          await _heard(tester,1);
          await fixture.emit('speak.onComplete'); // duplicate end
          await tester.pumpAndSettle();
          await _heard(tester,1);

          await _tap(tester,find.byKey(const ValueKey('reference-part-1')),up:true);
          fixture.modeAck=null;
          await _tap(tester,play,up:true);
          expect(fixture.speakCount,1,reason:'Missing dispatch-mode ACK must stop before speak');
          expect(find.text('Không phát được bản đọc máy.'),findsOneWidget);
          fixture.modeAck=1;
          fixture.availability=false;
          await _tap(tester,find.text('Thử lại'),up:true);
          expect(fixture.speakCount,1,reason:'Unavailable voice must not dispatch');
          fixture.availability=true;
          fixture.localeAck=0;
          await _tap(tester,find.text('Thử lại'),up:true);
          expect(fixture.speakCount,1,reason:'Rejected locale must not dispatch');
          fixture.localeAck=1;
          await _tap(tester,find.text('Thử lại'),up:true);
          expect(fixture.speakCount,2);
          await fixture.emit('speak.onStart');
          await tester.pumpAndSettle();
          await fixture.emit('speak.onComplete');
          await tester.pumpAndSettle();
          await _heard(tester,2);

          await _tap(tester,find.byKey(const ValueKey('reference-part-2')),up:true);
          await _tap(tester,play,up:true);
          expect(fixture.speakCount,3);
          await fixture.emit('speak.onComplete'); // no start for current utterance
          await tester.pumpAndSettle();
          await tester.pump(const Duration(seconds:9));
          await tester.pumpAndSettle();
          await _heard(tester,2);
          expect(find.text('Không phát được bản đọc máy.'),findsOneWidget);
          // Unexpected native cancellation must become retryable, not
          // leave an indefinitely playing or falsely completed transcript.
          await _tap(tester,find.text('Thử lại'),up:true);
          expect(fixture.speakCount,4);
          await fixture.emit('speak.onStart');
          await tester.pumpAndSettle();
          await fixture.emit('speak.onCancel');
          await tester.pumpAndSettle();
          await _heard(tester,2);
          expect(find.text('Không phát được bản đọc máy.'),findsOneWidget);

          // Even true start/end before a rejected dispatch ACK cannot count.
          fixture.dispatchHold=Completer<Object?>();
          await _tap(tester,find.text('Thử lại'),up:true);
          expect(fixture.speakCount,5);
          await fixture.emit('speak.onStart');
          await fixture.emit('speak.onComplete');
          await tester.pumpAndSettle();
          await _heard(tester,2);
          fixture.dispatchHold!.complete(0);
          fixture.dispatchHold=null;
          await tester.pumpAndSettle();
          await _heard(tester,2);
          expect(find.text('Không phát được bản đọc máy.'),findsOneWidget);

          await _tap(tester,find.text('Thử lại'),up:true);
          expect(fixture.speakCount,6);
          await fixture.emit('speak.onStart');
          await tester.pumpAndSettle();
          await fixture.emit('speak.onComplete');
          await tester.pumpAndSettle();
          await _heard(tester,3);

          await _tap(tester,find.byKey(const ValueKey('reference-part-3')),up:true);
          fixture.dispatchHold=Completer<Object?>();
          await _tap(tester,play,up:true);
          expect(fixture.speakCount,7);
          // A valid start/end while dispatch's result is still pending must
          // be buffered, then counted only after the supported result.
          await fixture.emit('speak.onStart');
          await fixture.emit('speak.onComplete');
          await tester.pumpAndSettle();
          await _heard(tester,3);
          fixture.dispatchHold!.complete(kIsWeb ? null : 1);
          fixture.dispatchHold=null;
          await tester.pumpAndSettle();
          await _heard(tester,4);
          final submit=find.byKey(const ValueKey('original-listening-submit'));
          expect(tester.widget<FilledButton>(submit).onPressed,isNotNull);
          expect(await ListeningOriginalReceipt.loadFirst(UserScope.instance,
            sourceId:dark ? ListeningOriginalPractice.secondId : ListeningOriginalPractice.id),
            isNull); // no submit or learner write
          expect(tester.takeException(),isNull);
        } finally {
          await _leave(tester,fixture);
        }
      });
    }
  }

  testWidgets('raw device adapter does not dispatch without mode acknowledgement',
      (tester) async {
    final fixture=_SpeechChannel()..modeAck=null;
    try {
      await _openOriginal(tester);
      await _tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
      expect(fixture.speakCount,0);
      expect(find.text('Không phát được bản đọc máy.'),findsOneWidget);
      await _heard(tester,0);
    } finally {
      await _leave(tester,fixture);
    }
  });

  testWidgets('Web supported null dispatch is accepted only after actual start',
      (tester) async {
    final fixture=_SpeechChannel();
    try {
      await _openOriginal(tester);
      await _tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
      expect(fixture.speakCount,1);
      await fixture.emit('speak.onStart');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tạm dừng'),findsOneWidget);
      await _heard(tester,0);
      await fixture.emit('speak.onComplete');
      await tester.pumpAndSettle();
      await _heard(tester,1);
    } finally {
      await _leave(tester,fixture);
    }
  },skip:!kIsWeb);

  testWidgets('Android raw device end without actual start cannot count',
      (tester) async {
    final fixture=_SpeechChannel();
    try {
      await _openOriginal(tester);
      await _tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
      expect(fixture.speakCount,1);
      await fixture.emit('speak.onComplete');
      await tester.pumpAndSettle();
      await _heard(tester,0);
      await fixture.emit('speak.onStart');
      await tester.pumpAndSettle();
      await fixture.emit('speak.onComplete');
      await tester.pumpAndSettle();
      await _heard(tester,1);
    } finally {
      await _leave(tester,fixture);
    }
  },skip:kIsWeb);
  testWidgets('owner retirement during pending mode ACK cannot dispatch late',
      (tester) async {
    final fixture=_SpeechChannel()..modeHold=Completer<Object?>();
    try {
      await _openOriginal(tester);
      await _tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
      expect(fixture.speakCount,0);
      UserScope.instance.selectForTesting('different-device-speech-owner');
      await tester.pumpAndSettle();
      fixture.modeHold!.complete(1);
      fixture.modeHold=null;
      await tester.pumpAndSettle();
      expect(fixture.speakCount,0);
      expect(find.text('Phiên đã đổi. Hãy quay lại danh sách đề.'),findsOneWidget);
      expect(await ListeningOriginalReceipt.loadFirst(UserScope.instance),isNull);
      expect(tester.takeException(),isNull);
    } finally {
      await _leave(tester,fixture);
    }
  });

}
