import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_bundled_catalog.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_mock_data.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';

IpaMinimalPairCategory pair(String id) =>
    IpaMockData.allCategories.firstWhere((p) => p.id == id);

IpaMinimalPairCategory change(IpaMinimalPairCategory pair, List<IpaQuestion> questions) =>
    IpaMinimalPairCategory(id: pair.id, soundPairTitle: pair.soundPairTitle,
      wordPairLabel: pair.wordPairLabel, description: pair.description,
      soundType: pair.soundType, questions: questions);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('partial two categories retain uncovered questions and verify 36 exact clip rows', () async {
    final assets = IpaBundledAssets();
    var total = 0, byteTotal = 0;
    for (final (id, excluded) in [
      ('cat-vs-cut', 'cat_vs_cut_q5'), ('h-r-hat-vs-rat', 'h_r_hat_vs_rat_q3'),
    ]) {
      final category = pair(id);
      expect(category.questions.length, 10);
      expect(IpaBundledCatalog.hasPartialSource(category), isTrue);
      expect(IpaBundledCatalog.coversPair(category), isFalse);
      expect(IpaBundledCatalog.hasMatchingClip(category), isFalse);
      expect(IpaBundledCatalog.wordsFor(id).length, 18);
      final first = category.questions.first;
      final sample = IpaBundledCatalog.clipFor(category, first.id, first.wordA)!;
      final manifest = jsonDecode(await rootBundle.loadString(sample.assetPath))
          as Map<String, dynamic>;
      final rows = (manifest['clips'] as List).cast<Map<String, dynamic>>();
      expect(rows, hasLength(18));
      final digests = <String>{};
      for (final q in category.questions) {
        final expected = q.id != excluded;
        expect(IpaBundledCatalog.coversPartialQuestion(category, q.id), expected);
        for (final word in [q.wordA, q.wordB]) {
          final clip = IpaBundledCatalog.clipFor(category, q.id, word);
          if (!expected) {
            expect(clip, isNull);
            continue;
          }
          expect(clip, isNotNull);
          final verified = clip!;
          expect(verified.manifestVersion, 'partial-v1');
          expect(verified.categoryId, id);
          expect(verified.questionId, q.id);
          final bytes = await assets.verifiedBytes(verified);
          final row = rows.singleWhere((r) => r['word'] == word);
          final digest = sha256.convert(bytes).toString();
          expect(digest, row['audio_sha256']);
          expect(digests.add(digest), isTrue);
          expect(bytes, orderedEquals(base64Decode(row['audio_base64'] as String)));
          total++;
          byteTotal += bytes.length;
        }
      }
      expect(digests.length, 18);
    }
    expect(total, 36);
    expect(byteTotal, 121824);
  });

  test('partial coverage fails closed on source or question revision, duplicate and incomplete IDs', () {
    final a = pair('cat-vs-cut'), b = pair('h-r-hat-vs-rat');
    final q = a.questions.first;
    final changed = IpaQuestion(id: q.id, wordA: q.wordA, ipaA: '/wrong/',
        wordB: q.wordB, ipaB: q.ipaB, targetWord: q.targetWord);
    final changedPair = change(a, [changed, ...a.questions.skip(1)]);
    expect(IpaBundledCatalog.hasPartialSource(changedPair), isTrue);
    expect(IpaBundledCatalog.coversPartialQuestion(changedPair, q.id), isFalse);
    expect(IpaBundledCatalog.clipFor(changedPair, q.id, q.wordA), isNull);
    final incomplete = change(a, a.questions.take(9).toList());
    expect(IpaBundledCatalog.hasPartialSource(incomplete), isFalse);
    expect(IpaBundledCatalog.clipFor(incomplete, q.id, q.wordA), isNull);
    final duplicate = change(a, [q, q, ...a.questions.skip(2)]);
    expect(IpaBundledCatalog.hasPartialSource(duplicate), isFalse);
    expect(IpaBundledCatalog.clipFor(duplicate, q.id, q.wordA), isNull);
    expect(IpaBundledCatalog.clipFor(b, q.id, q.wordA), isNull);
    expect(IpaBundledCatalog.coversPartialQuestion(pair('b-p-big-vs-pig'),
        'b_p_big_vs_pig_q1'), isFalse);
  });
}
