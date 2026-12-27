import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_bundled_catalog.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_mock_data.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';

const ids = [
  'wet-vs-wait', 'f-h-fat-vs-hat', 'f-p-fan-vs-pan',
  'so-vs-show', 'tank-vs-thank',
];

IpaMinimalPairCategory pair(String id) =>
    IpaMockData.allCategories.firstWhere((p) => p.id == id);

class _ReplacingBank extends CachingAssetBundle {
  _ReplacingBank(this.target, this.replacement);
  final String target;
  final ByteData replacement;

  @override
  Future<ByteData> load(String key) async {
    if (key == target) {
      return ByteData.view(Uint8List.fromList(replacement.buffer.asUint8List(
          replacement.offsetInBytes, replacement.lengthInBytes)).buffer);
    }
    return rootBundle.load(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('V4 checks every exact word in its pinned category bank before returning bytes', () async {
    final assets = IpaBundledAssets();
    var count = 0, total = 0;
    final crossBankDigests = <String>{};
    for (final id in ids) {
      final category = pair(id);
      expect(IpaBundledCatalog.coversPair(category), isTrue);
      expect(category.questions.length, 10);
      final first = category.questions.first;
      final clip = IpaBundledCatalog.clipFor(category, first.id, first.wordA)!;
      final manifest = jsonDecode(await rootBundle.loadString(clip.assetPath))
          as Map<String, dynamic>;
      final rows = (manifest['clips'] as List).cast<Map<String, dynamic>>();
      expect(rows, hasLength(20));
      final categoryDigests = <String>{};
      final words = <String>{};
      for (final q in category.questions) {
        for (final word in [q.wordA, q.wordB]) {
          final exact = IpaBundledCatalog.clipFor(category, q.id, word)!;
          expect(exact.manifestVersion, 'v4');
          expect(exact.categoryId, id);
          expect(exact.assetPath, clip.assetPath);
          expect(words.add(word), isTrue);
          final row = rows.singleWhere((r) => r['word'] == word);
          final bytes = await assets.verifiedBytes(exact);
          final digest = sha256.convert(bytes).toString();
          expect(digest, row['audio_sha256']);
          expect(bytes.length, row['bytes']);
          expect(bytes, orderedEquals(base64Decode(row['audio_base64'] as String)));
          expect(categoryDigests.add(digest), isTrue);
          crossBankDigests.add(digest);
          count++;
          total += bytes.length;
          final repeated = await assets.verifiedBytes(exact);
          expect(repeated, orderedEquals(bytes));
          expect(identical(repeated, bytes), isFalse);
        }
      }
    }
    expect(count, 100);
    expect(total, 367712);
    expect(crossBankDigests.length, 99);
  });

  test('wrong category bank and cross-category question cannot lend a playable clip', () async {
    final a = pair('f-h-fat-vs-hat'), b = pair('tank-vs-thank');
    final qA = a.questions.singleWhere((q) => q.wordA == 'fate');
    final qB = b.questions.singleWhere((q) => q.wordA == 'fate');
    final clipA = IpaBundledCatalog.clipFor(a, qA.id, 'fate')!;
    final clipB = IpaBundledCatalog.clipFor(b, qB.id, 'fate')!;
    expect(clipA.assetPath, isNot(clipB.assetPath));
    expect(IpaBundledCatalog.clipFor(a, qB.id, 'fate'), isNull);
    expect(IpaBundledCatalog.clipFor(b, qA.id, 'fate'), isNull);
    final invalid = IpaBundledAssets(
        bundle: _ReplacingBank(clipA.assetPath, await rootBundle.load(clipB.assetPath)));
    FormatException? rejected;
    try {
      await invalid.verifiedBytes(clipA);
    } on FormatException catch (error) {
      rejected = error;
    }
    expect(rejected, isNotNull);
    expect(rejected?.message, 'IPA V4 bank digest');
    final normal = IpaBundledAssets();
    expect(await normal.verifiedBytes(clipA),
        orderedEquals(await normal.verifiedBytes(clipB)));
    final vowel = pair('wet-vs-wait');
    final wrongType = IpaMinimalPairCategory(
      id: vowel.id, soundPairTitle: vowel.soundPairTitle,
      wordPairLabel: vowel.wordPairLabel, description: vowel.description,
      soundType: IpaSoundType.consonant, questions: vowel.questions,
    );
    expect(IpaBundledCatalog.hasMatchingClip(wrongType), isFalse);
    expect(IpaBundledCatalog.hasMatchingClip(pair('cat-vs-cut')), isFalse);
    expect(IpaBundledCatalog.hasMatchingClip(pair('e-i-bet-vs-bit')), isFalse);
  });
}
