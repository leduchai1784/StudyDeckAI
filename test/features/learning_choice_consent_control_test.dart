import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/learning_choice_service.dart';
import 'package:studydeck_ai/shared/widgets/learning_choice_consent_control.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('consent and offline retry $width ${brightness.name}', (tester) async {
        tester.view.physicalSize = Size(width, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        final scope = UserScope.forTesting()..selectForTesting('consent-fixture');
        addTearDown(scope.dispose);
        var allowed = false, offline = false, providerCalls = 0;
        final changed = <bool>[];
        final service = LearningChoiceService(scope.capture(), enabled:true,
            transport:(input) async {
              if (input['operation'] == 'availability') {
                return {'available':true,'consent':allowed};
              }
              if (input['operation'] == 'consent') {
                if (offline) throw StateError('offline');
                allowed = input['allowed'] as bool;
                return {'consent':allowed,'policy_version':'learning-selector-v1'};
              }
              providerCalls++;
              return {'slot':null};
            });
        await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness:brightness),
            builder:(context, child) => MediaQuery(
                data:MediaQuery.of(context).copyWith(textScaler:const TextScaler.linear(1.5)),
                child:child!),
            home:Scaffold(body: LearningChoiceConsentControl(service:service,
                onChanged:changed.add))));
        await tester.pumpAndSettle();
        expect(find.text('Bật gợi ý AI'), findsOneWidget);
        await tester.tap(find.text('Bật gợi ý AI'));
        await tester.pumpAndSettle();
        expect(find.text('Bật gợi ý AI?'), findsOneWidget);
        await tester.tap(find.text('Bỏ qua'));
        await tester.pumpAndSettle();
        expect(allowed,isFalse);
        await tester.tap(find.text('Bật gợi ý AI'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Đồng ý'));
        await tester.pumpAndSettle();
        expect(allowed,isTrue);
        expect(changed.last,isTrue);
        expect(tester.takeException(),isNull);
        offline = true;
        await tester.tap(find.text('Tắt gợi ý AI'));
        await tester.pumpAndSettle();
        expect(changed.last,isFalse);
        expect(service.revokePending,isTrue);
        expect(find.text('Thử tắt gợi ý AI lại'),findsOneWidget);
        offline = false;
        await tester.tap(find.text('Thử tắt gợi ý AI lại'));
        await tester.pumpAndSettle();
        expect(allowed,isFalse);
        expect(service.revokePending,isFalse);
        expect(find.text('Bật gợi ý AI'),findsOneWidget);
        expect(providerCalls,0);
        expect(tester.takeException(),isNull);
      });
    }
  }
}
