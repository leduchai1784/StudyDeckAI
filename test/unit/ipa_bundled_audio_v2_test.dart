import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_bundled_catalog.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_mock_data.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';

IpaMinimalPairCategory pair(String id) =>
    IpaMockData.allCategories.firstWhere((p) => p.id == id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('V2 manifests bind forty decoded isolated common words to exactly two categories', () async {
    final text = await rootBundle.loadString(IpaBundledCatalog.manifestV2Path);
    expect(sha256.convert(utf8.encode(text)).toString(),
        IpaBundledCatalog.manifestV2Sha256);
    final assets = IpaBundledAssets();
    final digests = <String>{};
    var total = 0;
    for (final category in ['k-g-cold-vs-gold', 'm-n-mine-vs-nine']) {
      final source = pair(category);
      expect(IpaBundledCatalog.coversPair(source), isTrue);
      expect(IpaBundledCatalog.wordsFor(category), hasLength(20));
      for (final q in source.questions) {
        for (final word in [q.wordA, q.wordB]) {
          final clip = IpaBundledCatalog.clipFor(source, q.id, word)!;
          expect(clip.categoryId, category);
          expect(clip.manifestVersion, 'v2');
          expect(clip.assetPath, 'assets/audio/ipa_sd_v2_$word.mp3');
          final bytes = await assets.verifiedBytes(clip);
          expect(digests.add(sha256.convert(bytes).toString()), isTrue);
          total += bytes.length;
        }
      }
    }
    expect(digests.length, 40);
    expect(total, 144752);
  });

  test('same spelling pig requires separate source binding even with same waveform', () async {
    final first = pair(IpaBundledCatalog.categoryId);
    final second = pair('k-g-cold-vs-gold');
    final q1 = first.questions.firstWhere((q) => q.wordB == 'pig');
    final q2 = second.questions.firstWhere((q) => q.wordB == 'pig');
    final clip1 = IpaBundledCatalog.clipFor(first, q1.id, 'pig')!;
    final clip2 = IpaBundledCatalog.clipFor(second, q2.id, 'pig')!;
    expect(clip1.categoryId, isNot(clip2.categoryId));
    expect(clip1.manifestVersion, 'v1');
    expect(clip2.manifestVersion, 'v2');
    expect(clip1.assetPath, isNot(clip2.assetPath));
    final assets = IpaBundledAssets();
    expect(await assets.verifiedBytes(clip1),
        orderedEquals(await assets.verifiedBytes(clip2)));
    expect(IpaBundledCatalog.clipFor(first, q2.id, 'pig'), isNull);
    expect(IpaBundledCatalog.clipFor(second, q1.id, 'pig'), isNull);
    expect(IpaBundledCatalog.clipFor(second, q2.id, 'big'), isNull);
    expect(IpaBundledCatalog.hasMatchingClip(pair('t-d-tie-vs-die')), isFalse);
    expect(IpaBundledCatalog.hasMatchingClip(pair('h-r-hat-vs-rat')), isFalse);
  });
}
