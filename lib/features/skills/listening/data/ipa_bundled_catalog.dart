import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../models/dictation_model.dart';

/// Fixed synthetic US examples for exact versioned minimal-pair snapshots.
/// These are isolated-word clips, not imported recordings or a pronunciation
/// assessment. A spelling alone is never a source identity.
class IpaBundledClip {
  const IpaBundledClip._(
      this.categoryId, this.questionId, this.word, this.manifestVersion);
  final String categoryId, questionId, word, manifestVersion;
  String get assetPath => 'assets/audio/ipa_sd_${manifestVersion}_$word.mp3';
}

typedef _PairQuestion = ({
  String a, String ipaA, String b, String ipaB, String target
});
typedef _PairDefinition = ({
  String title, String label, String version, Map<String, _PairQuestion> questions
});
typedef _ManifestDefinition = ({
  String path, String sha, List<String> categories
});
typedef _AudioDigest = ({String digest, int bytes});

class IpaBundledCatalog {
  // V1 identities retained for the original independently reviewed b/p batch.
  static const categoryId = 'b-p-big-vs-pig';
  static const sourceLabel = 'Giọng Mỹ tổng hợp · lưu sẵn';
  static const manifestPath = 'assets/audio/ipa_sd_v1_manifest.json';
  static const manifestSha256 =
      'bb310b49b0ad0b9095de5dbfb2c05cb3f3511e240a22d509efcac0c68bb05ecc';
  static const manifestV2Path = 'assets/audio/ipa_sd_v2_manifest.json';
  static const manifestV2Sha256 =
      '8ee7ed3988e698cf070845585c0e7814baa4f27e1cd3264d701bf7d18d42d7cc';

  static const Map<String, _ManifestDefinition> _manifests = {
    'v1': (path: manifestPath, sha: manifestSha256, categories: [categoryId]),
    'v2': (path: manifestV2Path, sha: manifestV2Sha256,
        categories: ['k-g-cold-vs-gold', 'm-n-mine-vs-nine']),
  };

  static const Map<String, _PairDefinition> _definitions = {
    'b-p-big-vs-pig': (
      title: '/b/ – /p/', label: 'big / pig', version: 'v1',
      questions: {
        'b_p_big_vs_pig_q1': (a: 'big', ipaA: '/bɪɡ/', b: 'pig', ipaB: '/pɪɡ/', target: 'big'),
        'b_p_big_vs_pig_q2': (a: 'buy', ipaA: '/baɪ/', b: 'pie', ipaB: '/paɪ/', target: 'pie'),
        'b_p_big_vs_pig_q3': (a: 'bar', ipaA: '/bɑːr/', b: 'par', ipaB: '/pɑːr/', target: 'bar'),
        'b_p_big_vs_pig_q4': (a: 'bill', ipaA: '/bɪl/', b: 'pill', ipaB: '/pɪl/', target: 'pill'),
        'b_p_big_vs_pig_q5': (a: 'bit', ipaA: '/bɪt/', b: 'pit', ipaB: '/pɪt/', target: 'bit'),
        'b_p_big_vs_pig_q6': (a: 'lib', ipaA: '/lɪb/', b: 'lip', ipaB: '/lɪp/', target: 'lip'),
        'b_p_big_vs_pig_q7': (a: 'cub', ipaA: '/kʌb/', b: 'cup', ipaB: '/kʌp/', target: 'cub'),
        'b_p_big_vs_pig_q8': (a: 'pub', ipaA: '/pʌb/', b: 'pup', ipaB: '/pʌp/', target: 'pup'),
        'b_p_big_vs_pig_q9': (a: 'robe', ipaA: '/roʊb/', b: 'rope', ipaB: '/roʊp/', target: 'robe'),
        'b_p_big_vs_pig_q10': (a: 'tab', ipaA: '/tæb/', b: 'tap', ipaB: '/tæp/', target: 'tap'),
      },
    ),
    'k-g-cold-vs-gold': (
      title: '/k/ – /g/', label: 'cold / gold', version: 'v2',
      questions: {
        'k_g_cold_vs_gold_q1': (a: 'cold', ipaA: '/koʊld/', b: 'gold', ipaB: '/ɡoʊld/', target: 'cold'),
        'k_g_cold_vs_gold_q2': (a: 'cave', ipaA: '/keɪv/', b: 'gave', ipaB: '/ɡeɪv/', target: 'gave'),
        'k_g_cold_vs_gold_q3': (a: 'cap', ipaA: '/kæp/', b: 'gap', ipaB: '/ɡæp/', target: 'cap'),
        'k_g_cold_vs_gold_q4': (a: 'crow', ipaA: '/kroʊ/', b: 'grow', ipaB: '/ɡroʊ/', target: 'grow'),
        'k_g_cold_vs_gold_q5': (a: 'crab', ipaA: '/kræb/', b: 'grab', ipaB: '/ɡræb/', target: 'crab'),
        'k_g_cold_vs_gold_q6': (a: 'back', ipaA: '/bæk/', b: 'bag', ipaB: '/bæɡ/', target: 'bag'),
        'k_g_cold_vs_gold_q7': (a: 'pick', ipaA: '/pɪk/', b: 'pig', ipaB: '/pɪɡ/', target: 'pick'),
        'k_g_cold_vs_gold_q8': (a: 'duck', ipaA: '/dʌk/', b: 'dug', ipaB: '/dʌɡ/', target: 'dug'),
        'k_g_cold_vs_gold_q9': (a: 'clock', ipaA: '/klɑːk/', b: 'clog', ipaB: '/klɑːɡ/', target: 'clock'),
        'k_g_cold_vs_gold_q10': (a: 'lack', ipaA: '/læk/', b: 'lag', ipaB: '/læɡ/', target: 'lag'),
      },
    ),
    'm-n-mine-vs-nine': (
      title: '/m/ – /n/', label: 'mine / nine', version: 'v2',
      questions: {
        'm_n_mine_vs_nine_q1': (a: 'mine', ipaA: '/maɪn/', b: 'nine', ipaB: '/naɪn/', target: 'mine'),
        'm_n_mine_vs_nine_q2': (a: 'met', ipaA: '/met/', b: 'net', ipaB: '/net/', target: 'net'),
        'm_n_mine_vs_nine_q3': (a: 'meat', ipaA: '/miːt/', b: 'neat', ipaB: '/niːt/', target: 'meat'),
        'm_n_mine_vs_nine_q4': (a: 'map', ipaA: '/mæp/', b: 'nap', ipaB: '/næp/', target: 'nap'),
        'm_n_mine_vs_nine_q5': (a: 'mock', ipaA: '/mɑːk/', b: 'knock', ipaB: '/nɑːk/', target: 'mock'),
        'm_n_mine_vs_nine_q6': (a: 'dime', ipaA: '/daɪm/', b: 'dine', ipaB: '/daɪn/', target: 'dine'),
        'm_n_mine_vs_nine_q7': (a: 'home', ipaA: '/hoʊm/', b: 'hone', ipaB: '/hoʊn/', target: 'home'),
        'm_n_mine_vs_nine_q8': (a: 'gum', ipaA: '/ɡʌm/', b: 'gun', ipaB: '/ɡʌn/', target: 'gun'),
        'm_n_mine_vs_nine_q9': (a: 'seem', ipaA: '/siːm/', b: 'seen', ipaB: '/siːn/', target: 'seem'),
        'm_n_mine_vs_nine_q10': (a: 'sum', ipaA: '/sʌm/', b: 'sun', ipaB: '/sʌn/', target: 'sun'),
      },
    ),
  };

  static _PairDefinition? _matchCategory(IpaMinimalPairCategory? pair) {
    if (pair == null || pair.soundType != IpaSoundType.consonant) return null;
    final definition = _definitions[pair.id];
    if (definition == null ||
        pair.soundPairTitle != definition.title ||
        pair.wordPairLabel != definition.label) {
      return null;
    }
    return definition;
  }

  static bool _questionMatches(_PairDefinition definition, IpaQuestion q) {
    final exact = definition.questions[q.id];
    return exact != null &&
        q.wordA == exact.a &&
        q.ipaA == exact.ipaA &&
        q.wordB == exact.b &&
        q.ipaB == exact.ipaB &&
        q.targetWord == exact.target;
  }

  static bool hasMatchingClip(IpaMinimalPairCategory? pair) {
    final definition = _matchCategory(pair);
    if (pair == null || definition == null) return false;
    return pair.questions.any((q) => _questionMatches(definition, q) &&
        pair.questions.where((item) => item.id == q.id).length == 1);
  }

  static bool coversPair(IpaMinimalPairCategory? pair) {
    final definition = _matchCategory(pair);
    if (pair == null || definition == null) return false;
    final count = definition.questions.length;
    return pair.questions.length == count &&
        pair.questions.map((q) => q.id).toSet().length == count &&
        (pair.declaredTotalQuestions ?? pair.questions.length) == count &&
        pair.questions.every((q) => _questionMatches(definition, q));
  }

  static IpaBundledClip? clipFor(
      IpaMinimalPairCategory? pair, String? questionId, String word) {
    final definition = _matchCategory(pair);
    if (pair == null || definition == null || questionId == null) return null;
    final matches = pair.questions.where((q) => q.id == questionId).toList();
    if (matches.length != 1 || !_questionMatches(definition, matches.single)) {
      return null;
    }
    final question = definition.questions[questionId]!;
    if ((word != question.a && word != question.b) ||
        !RegExp(r'^[a-z]+$').hasMatch(word)) {
      return null;
    }
    return IpaBundledClip._(pair.id, questionId, word, definition.version);
  }

  static Set<String> wordsFor(String id) {
    final definition = _definitions[id];
    if (definition == null) return const <String>{};
    return {for (final q in definition.questions.values) ...[q.a, q.b]};
  }

  static Set<String> get words => wordsFor(categoryId);
}

/// Asset verifier used before passing bytes to the audio player. The only
/// allowed path is derived from a catalog-issued category/version/word clip.
/// Cache keys also retain category and manifest version (not just spelling).
class IpaBundledAssets {
  IpaBundledAssets({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;
  final _manifests = <String, Future<Map<String, _AudioDigest>>>{};
  final _verified = <String, Uint8List>{};

  Future<Map<String, _AudioDigest>> _readManifest(String version) async {
    final definition = IpaBundledCatalog._manifests[version];
    if (definition == null) throw const FormatException('IPA source version');
    final text = await _bundle.loadString(definition.path);
    if (sha256.convert(utf8.encode(text)).toString() != definition.sha) {
      throw const FormatException('IPA bundled manifest digest mismatch');
    }
    final raw = jsonDecode(text);
    if (raw is! Map<String, dynamic> ||
        raw['schema'] != 1 ||
        raw['voice_label'] != 'Giọng tổng hợp Mỹ (StudyDeck)' ||
        raw['format'] != 'MP3 mono 16000 Hz, 32 kbps') {
      throw const FormatException('IPA bundled manifest schema');
    }
    final expectedKeys = {
      for (final id in definition.categories)
        for (final word in IpaBundledCatalog.wordsFor(id)) '$id/$word',
    };
    final rows = raw['clips'];
    if (rows is! List || rows.length != expectedKeys.length) {
      throw const FormatException('IPA bundled manifest count');
    }
    final digests = <String, _AudioDigest>{};
    final seenAudio = <String>{};
    for (final row in rows) {
      if (row is! Map<String, dynamic>) {
        throw const FormatException('IPA bundled row');
      }
      final category = row['category_id'];
      final word = row['word'], digest = row['audio_sha256'];
      final duration = row['duration_seconds'];
      final size = row['bytes'];
      if (category is! String ||
          word is! String ||
          !expectedKeys.contains('$category/$word') ||
          digests.containsKey('$category/$word') ||
          row['asset'] != 'assets/audio/ipa_sd_${version}_$word.mp3' ||
          row['text_sha256'] != sha256.convert(utf8.encode(word)).toString() ||
          row['voice'] != 'slt' ||
          row['engine'] != 'FFmpeg libflite 2.2 (CMU US English)' ||
          duration is! num ||
          !duration.isFinite ||
          duration <= 0 ||
          duration > 5 ||
          size is! int || size <= 0 || size > 256 * 1024 ||
          digest is! String ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) ||
          !seenAudio.add(digest)) {
        throw const FormatException('IPA bundled source identity');
      }
      digests['$category/$word'] = (digest: digest, bytes: size);
    }
    if (!digests.keys.toSet().containsAll(expectedKeys)) {
      throw const FormatException('IPA bundled missing source');
    }
    return Map.unmodifiable(digests);
  }

  Future<Uint8List> verifiedBytes(IpaBundledClip clip) async {
    final key = '${clip.categoryId}/${clip.word}';
    final cacheKey = '${clip.manifestVersion}/$key';
    final cached = _verified[cacheKey];
    if (cached != null) return Uint8List.fromList(cached);
    final Map<String, _AudioDigest> manifest;
    try {
      manifest = await _manifests.putIfAbsent(clip.manifestVersion,
          () => _readManifest(clip.manifestVersion));
    } catch (_) {
      _manifests.remove(clip.manifestVersion);
      rethrow;
    }
    final expected = manifest[key];
    if (expected == null) {
      throw const FormatException('IPA bundled word unavailable');
    }
    final data = await _bundle.load(clip.assetPath);
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    if (bytes.isEmpty ||
        bytes.length != expected.bytes ||
        bytes.length > 256 * 1024 ||
        sha256.convert(bytes).toString() != expected.digest) {
      throw const FormatException('IPA bundled audio digest mismatch');
    }
    _verified[cacheKey] = Uint8List.fromList(bytes);
    return Uint8List.fromList(bytes);
  }
}
