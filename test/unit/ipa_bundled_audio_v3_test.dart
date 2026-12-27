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

  test('V3 manifest verifies every explicit category word row and shared spelling identity', () async {
    final text = await rootBundle.loadString(IpaBundledCatalog.manifestV3Path);
    expect(sha256.convert(utf8.encode(text)).toString(),
        IpaBundledCatalog.manifestV3Sha256);
    final manifest = jsonDecode(text) as Map<String, dynamic>;
    final rows = (manifest['clips'] as List).cast<Map<String, dynamic>>();
    final expectedBytes = rows.fold<int>(0,
        (total, row) => total + (row['bytes'] as int));
    final assets = IpaBundledAssets();
    final paths = <String>{}, digests = <String>{}, bindings = <String>{};
    var total = 0;
    for (final category in ['cheap-vs-sheep', 's-z-bus-vs-buzz', 'sing-vs-thing']) {
      final source = pair(category);
      expect(IpaBundledCatalog.coversPair(source), isTrue);
      expect(source.questions.length, 10);
      expect(IpaBundledCatalog.wordsFor(category).length,
          category == 'cheap-vs-sheep' ? 19 : 20);
      for (final q in source.questions) {
        for (final word in [q.wordA, q.wordB]) {
          final clip = IpaBundledCatalog.clipFor(source, q.id, word)!;
          expect(clip.categoryId, category);
          expect(clip.manifestVersion, 'v3');
          if (!bindings.add('$category/$word')) continue;
          paths.add(clip.assetPath);
          final bytes = await assets.verifiedBytes(clip);
          digests.add(sha256.convert(bytes).toString());
          total += bytes.length;
        }
      }
    }
    expect(bindings.length, 59);
    expect(paths.length, 59);
    expect(digests.length, 57);
    expect(total, expectedBytes);
  });

  test('same gross and repeated wish remain explicit individual question/category bindings', () async {
    final first = pair('s-z-bus-vs-buzz');
    final second = pair('sing-vs-thing');
    final a = first.questions.firstWhere((q) => q.wordA == 'gross');
    final b = second.questions.firstWhere((q) => q.wordA == 'gross');
    final clipA = IpaBundledCatalog.clipFor(first, a.id, 'gross')!;
    final clipB = IpaBundledCatalog.clipFor(second, b.id, 'gross')!;
    expect(a.ipaA, b.ipaA);
    expect(clipA.categoryId, isNot(clipB.categoryId));
    final assets = IpaBundledAssets();
    expect(await assets.verifiedBytes(clipA),
        orderedEquals(await assets.verifiedBytes(clipB)));
    expect(IpaBundledCatalog.clipFor(first, b.id, 'gross'), isNull);
    expect(IpaBundledCatalog.clipFor(second, a.id, 'gross'), isNull);
    final cheap = pair('cheap-vs-sheep');
    final wishQuestions = cheap.questions.where((q) => q.wordB == 'wish').toList();
    expect(wishQuestions, hasLength(2));
    final wishA = IpaBundledCatalog.clipFor(cheap, wishQuestions.first.id, 'wish')!;
    final wishB = IpaBundledCatalog.clipFor(cheap, wishQuestions.last.id, 'wish')!;
    expect(wishA.questionId, isNot(wishB.questionId));
    expect(await assets.verifiedBytes(wishA),
        orderedEquals(await assets.verifiedBytes(wishB)));
    expect(IpaBundledCatalog.clipFor(cheap, cheap.questions.first.id, 'wish'), isNull);
    expect(IpaBundledCatalog.hasMatchingClip(pair('bank-vs-bang')), isFalse);
  });
}
