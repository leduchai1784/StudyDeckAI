import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/services/speaking_service.dart';

import 'speaking_cloud_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Speaking source archives are preserved, not bundled', () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    for (final file in SpeakingService.inventories.keys) {
      final path = 'assets/data/$file';
      expect(File(path).existsSync(), isTrue);
      expect(manifest.listAssets(), isNot(contains(path)));
    }
  });

  if (SpeakingService.enabled) {
    var fault = 'unready';
    useSpeakingFixture(fault: () => fault);
    test('Cloud failure and retry never invoke the explicit fixture loader',
        () async {
      var calls = 0;
      SpeakingForecastRepository.clearCache();
      SpeakingForecastRepository.fixtureLoaderForTesting = (_) async {
        calls++;
        throw StateError('Cloud must never call this loader');
      };
      addTearDown(() {
        SpeakingForecastRepository.fixtureLoaderForTesting = null;
        SpeakingForecastRepository.clearCache();
      });
      await expectLater(SpeakingForecastRepository.ensureLoaded(),
          throwsA(isA<FormatException>()));
      expect(calls, 0);
      expect(SpeakingForecastRepository.getAllTopics(), isEmpty);

      fault = 'none';
      await SpeakingForecastRepository.ensureLoaded();
      expect(calls, 0);
      expect(SpeakingForecastRepository.getAllTopics(), hasLength(112));
    });
  } else {
    test('explicit fixture mode requires a loader, then reads source files',
        () async {
      SpeakingForecastRepository.clearCache();
      addTearDown(() {
        SpeakingForecastRepository.fixtureLoaderForTesting = null;
        SpeakingForecastRepository.clearCache();
      });
      await expectLater(SpeakingForecastRepository.ensureLoaded(),
          throwsA(isA<FormatException>()));
      expect(SpeakingForecastRepository.getAllTopics(), isEmpty);

      final files = <String>[];
      SpeakingForecastRepository.fixtureLoaderForTesting = (file) async {
        files.add(file);
        return File('assets/data/$file').readAsString();
      };
      await SpeakingForecastRepository.ensureLoaded();
      expect(files, unorderedEquals(SpeakingService.inventories.keys));
      final topics = SpeakingForecastRepository.getAllTopics();
      expect(topics, hasLength(112));
      expect(topics.fold<int>(0, (sum, topic) => sum + topic.questions.length),
          576);
    });
  }
}
