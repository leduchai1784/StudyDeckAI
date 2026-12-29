import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/learning_choice_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  late UserLease lease;
  const candidates = [
    LearningChoiceCandidate(skill: 'cefr', progress: LearningChoiceProgress.unknown,
        goalMatch: true),
    LearningChoiceCandidate(skill: 'ielts', progress: LearningChoiceProgress.notStarted,
        goalMatch: false),
  ];
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('private-account');
    lease = scope.capture();
  });
  tearDown(() => scope.dispose());

  test('only ephemeral aliases and coarse values cross transport', () async {
    Map<String, Object?>? sent;
    final service = LearningChoiceService(lease, enabled: true,
        transport: (request) async {
          sent = request;
          return {'slot': 's1'};
        });
    expect(await service.select(purpose: LearningChoicePurpose.recommendation,
        candidates: candidates, consent: true), 1);
    expect(sent!.keys.toSet(), {'operation','purpose','request_id','candidates','remaining_minutes'});
    expect(sent!['request_id'], matches(RegExp(
        r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$')));
    expect(sent!['candidates'], [
      {'slot':'s0','skill':'cefr','progress':'unknown','goal_match':true},
      {'slot':'s1','skill':'ielts','progress':'not_started','goal_match':false},
    ]);
    expect(sent.toString(), isNot(contains('private-account')));
  });

  test('disabled, unconsented, single, invalid time never call transport', () async {
    var calls = 0;
    Future<Object?> send(Map<String, Object?> _) async {
      calls++;
      return {'slot':'s0'};
    }
    final off = LearningChoiceService(lease, enabled:false, transport:send);
    final on = LearningChoiceService(lease, enabled:true, transport:send);
    expect(await off.select(purpose: LearningChoicePurpose.recommendation,
        candidates:candidates, consent:true), isNull);
    expect(await on.select(purpose: LearningChoicePurpose.recommendation,
        candidates:candidates, consent:false), isNull);
    expect(await on.select(purpose: LearningChoicePurpose.recommendation,
        candidates:[candidates.first], consent:true), isNull);
    expect(await on.select(purpose: LearningChoicePurpose.agent,
        candidates:candidates, consent:true, remainingMinutes:31), isNull);
    expect(await on.select(purpose: LearningChoicePurpose.agent,
        candidates:candidates, consent:true), isNull);
    expect(calls, 0);
  });

  test('invalid, unknown, extra, missing, null output uses fallback', () async {
    for (final response in [null, {'slot':null}, {'slot':'s9'}, {'slot':'s2'},
        {'slot':'s1','score':100}, {'slot':'id0'}, {'slot':1}, {'other':'s1'}]) {
      final service = LearningChoiceService(lease, enabled:true,
          transport: (_) async => response);
      expect(await service.select(purpose:LearningChoicePurpose.recommendation,
          candidates:candidates, consent:true), isNull);
    }
  });

  test('timeout, offline and owner switch discard result', () async {
    final delayed = Completer<Object?>();
    final slow = LearningChoiceService(lease, enabled:true,
        transport: (_) => delayed.future);
    expect(await slow.select(purpose:LearningChoicePurpose.recommendation,
        candidates:candidates, consent:true, budget:const Duration(milliseconds:10)), isNull);
    delayed.complete({'slot':'s1'});
    final offline = LearningChoiceService(lease, enabled:true,
        transport: (_) async => throw StateError('offline'));
    expect(await offline.select(purpose:LearningChoicePurpose.recommendation,
        candidates:candidates, consent:true), isNull);
    final switched = LearningChoiceService(lease, enabled:true,
        transport: (_) async {
          scope.selectForTesting('other-account');
          return {'slot':'s1'};
        });
    expect(await switched.select(purpose:LearningChoicePurpose.recommendation,
        candidates:candidates, consent:true), isNull);
  });

  test('strict availability and explicit versioned consent only', () async {
    final messages = <Map<String,Object?>>[];
    final service = LearningChoiceService(lease, enabled:true,
        transport:(request) async {
          messages.add(request);
          if (request['operation']=='availability') {
            return {'available':true,'consent':false};
          }
          return {'consent':request['allowed'],'policy_version':'learning-selector-v1'};
        });
    expect(await service.availability(), (available:true,consent:false));
    expect(await service.setConsent(true), true);
    expect(await service.setConsent(false), false);
    expect(messages, [
      {'operation':'availability'},
      {'operation':'consent','allowed':true,'policy_version':'learning-selector-v1'},
      {'operation':'consent','allowed':false,'policy_version':'learning-selector-v1'},
    ]);
  });

  test('offline revoke survives new service and new same-owner session', () async {
    final offline = LearningChoiceService(lease, enabled:true,
        transport: (_) async => throw StateError('offline'));
    expect(await offline.setConsent(false), isNull);
    expect(offline.revokePending, isTrue);
    final reopened = UserScope.forTesting()..selectForTesting('private-account');
    addTearDown(reopened.dispose);
    var selections = 0;
    final service = LearningChoiceService(reopened.capture(), enabled:true,
        transport:(request) async {
          if (request['operation'] == 'availability') {
            return {'available':true,'consent':true};
          }
          if (request['operation'] == 'consent') {
            return {'consent':false,'policy_version':'learning-selector-v1'};
          }
          selections++;
          return {'slot':'s1'};
        });
    expect(await service.availability(), (available:true,consent:false));
    expect(service.revokePending, isTrue);
    expect(await service.select(purpose:LearningChoicePurpose.recommendation,
        candidates:candidates, consent:true), isNull);
    expect(selections, 0);
    expect(await service.setConsent(false), false);
    expect(service.revokePending, isFalse);
  });


  test('public v2 requires distinct policy and independent persisted revoke', () async {
    final pilot = LearningChoiceService(lease, enabled:true, publicLane:false,
        transport: (_) async => throw StateError('offline'));
    expect(await pilot.setConsent(false), isNull);
    final messages = <Map<String,Object?>>[];
    final pub = LearningChoiceService(lease, enabled:true,publicLane:true,
        transport:(request) async {
          messages.add(request);
          if (request['operation']=='availability') {
            return {'available':true,'consent':false};
          }
          if (request['operation']=='consent') {
            return {'consent':request['allowed'],'policy_version':'learning-selector-v2-public'};
          }
          return {'slot':'s1'};
        });
    expect(await pub.availability(), (available:true,consent:false));
    expect(pub.revokePending,isFalse);
    expect(await pub.select(purpose:LearningChoicePurpose.recommendation,
        candidates:candidates,consent:false),isNull);
    expect(await pub.setConsent(true),true);
    expect(messages.last, {'operation':'consent','allowed':true,
        'policy_version':'learning-selector-v2-public'});
    expect(await pub.select(purpose:LearningChoicePurpose.recommendation,
        candidates:candidates,consent:true),1);
    expect(pilot.revokePending,isTrue);
  });

}
