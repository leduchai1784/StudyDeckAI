// Explicit repository-source fixture, never an application asset or fallback.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';

void useWritingTranslationFixture() {
  setUpAll(() {
    // Preload before the fake widget clock starts so route-created repository
    // instances can use the same fixture without asset-channel caches.
    final sources = {
      for (var step = 1; step <= 5; step++)
        step: File('assets/data/writing_translation_buoc$step.json')
            .readAsStringSync(),
    };
    WritingTranslationRepository.fixtureLoaderForTesting =
        (step) async => sources[step]!;
  });
  tearDownAll(() {
    WritingTranslationRepository.fixtureLoaderForTesting = null;
  });
}
