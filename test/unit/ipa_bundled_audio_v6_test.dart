import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_bundled_catalog.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_mock_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('V6 exact US vowel category, 20 bank bytes and one category-bound contraction', () async {
    final pair = IpaMockData.allCategories.firstWhere((p) => p.id == 'want-vs-wont');
    expect(IpaBundledCatalog.coversPair(pair), isTrue);
    expect(pair.questions.length, 10);
    final q1 = pair.questions.first, q2 = pair.questions[1];
    final contraction = IpaBundledCatalog.clipFor(pair, q1.id, "won't")!;
    expect(contraction.manifestVersion, 'v6');
    expect(IpaBundledCatalog.clipFor(pair, q2.id, "won't"), isNull);
    expect(IpaBundledCatalog.clipFor(pair, q1.id, 'won’t'), isNull);
    expect(IpaBundledCatalog.clipFor(pair, q1.id, "won't "), isNull);
    expect(IpaBundledCatalog.clipFor(pair, q1.id, "wouldn't"), isNull);
    final bank = jsonDecode(await rootBundle.loadString(contraction.assetPath))
        as Map<String, dynamic>;
    final rows = (bank['clips'] as List).cast<Map<String, dynamic>>();
    expect(rows, hasLength(20));
    final audio = IpaBundledAssets();
    final digests = <String>{};
    var bytesTotal = 0;
    for (final q in pair.questions) {
      for (final w in [q.wordA, q.wordB]) {
        final clip = IpaBundledCatalog.clipFor(pair, q.id, w)!;
        final actual = await audio.verifiedBytes(clip);
        final row = rows.singleWhere((r) => r['word'] == w);
        final digest = sha256.convert(actual).toString();
        expect(digest, row['audio_sha256']);
        expect(digests.add(digest), isTrue);
        expect(actual, orderedEquals(base64Decode(row['audio_base64'] as String)));
        bytesTotal += actual.length;
      }
    }
    expect(digests.length, 20);
    expect(bytesTotal, 71152);
  });
}
