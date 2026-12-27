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
  String get assetPath => IpaBundledCatalog._assetPath(manifestVersion, categoryId, word);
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
  static const manifestV3Path = 'assets/audio/ipa_sd_v3_manifest.json';
  static const manifestV3Sha256 = 'f753ff920b463273f70b4195d2db94cc6fdc692f34c18c7fe6e256f6eedec7e3';

  static const Map<String, _ManifestDefinition> _manifests = {
    'v1': (path: manifestPath, sha: manifestSha256, categories: [categoryId]),
    'v2': (path: manifestV2Path, sha: manifestV2Sha256,
        categories: ['k-g-cold-vs-gold', 'm-n-mine-vs-nine']),
    'v3': (path: manifestV3Path, sha: manifestV3Sha256,
        categories: ['cheap-vs-sheep', 's-z-bus-vs-buzz', 'sing-vs-thing']),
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
    'cheap-vs-sheep': (
      title: '/tʃ/ – /ʃ/', label: 'cheap / sheep', version: 'v3',
      questions: {
        'cheap_vs_sheep_q1': (a: 'cheap', ipaA: '/tʃiːp/', b: 'sheep', ipaB: '/ʃiːp/', target: 'cheap'),
        'cheap_vs_sheep_q2': (a: 'chew', ipaA: '/tʃuː/', b: 'shoe', ipaB: '/ʃuː/', target: 'shoe'),
        'cheap_vs_sheep_q3': (a: 'chair', ipaA: '/tʃer/', b: 'share', ipaB: '/ʃer/', target: 'chair'),
        'cheap_vs_sheep_q4': (a: 'chop', ipaA: '/tʃɑːp/', b: 'shop', ipaB: '/ʃɑːp/', target: 'shop'),
        'cheap_vs_sheep_q5': (a: 'chip', ipaA: '/tʃɪp/', b: 'ship', ipaB: '/ʃɪp/', target: 'chip'),
        'cheap_vs_sheep_q6': (a: 'witch', ipaA: '/wɪtʃ/', b: 'wish', ipaB: '/wɪʃ/', target: 'wish'),
        'cheap_vs_sheep_q7': (a: 'batch', ipaA: '/bætʃ/', b: 'bash', ipaB: '/bæʃ/', target: 'batch'),
        'cheap_vs_sheep_q8': (a: 'catch', ipaA: '/kætʃ/', b: 'cash', ipaB: '/kæʃ/', target: 'cash'),
        'cheap_vs_sheep_q9': (a: 'which', ipaA: '/wɪtʃ/', b: 'wish', ipaB: '/wɪʃ/', target: 'which'),
        'cheap_vs_sheep_q10': (a: 'latch', ipaA: '/lætʃ/', b: 'lash', ipaB: '/læʃ/', target: 'lash'),
      },
    ),
    's-z-bus-vs-buzz': (
      title: '/s/ – /z/', label: 'bus / buzz', version: 'v3',
      questions: {
        's_z_bus_vs_buzz_q1': (a: 'bus', ipaA: '/bʌs/', b: 'buzz', ipaB: '/bʌz/', target: 'bus'),
        's_z_bus_vs_buzz_q2': (a: 'ice', ipaA: '/aɪs/', b: 'eyes', ipaB: '/aɪz/', target: 'eyes'),
        's_z_bus_vs_buzz_q3': (a: 'once', ipaA: '/wʌns/', b: 'ones', ipaB: '/wʌnz/', target: 'once'),
        's_z_bus_vs_buzz_q4': (a: 'pence', ipaA: '/pens/', b: 'pens', ipaB: '/penz/', target: 'pens'),
        's_z_bus_vs_buzz_q5': (a: 'place', ipaA: '/pleɪs/', b: 'plays', ipaB: '/pleɪz/', target: 'place'),
        's_z_bus_vs_buzz_q6': (a: 'price', ipaA: '/praɪs/', b: 'prize', ipaB: '/praɪz/', target: 'prize'),
        's_z_bus_vs_buzz_q7': (a: 'hiss', ipaA: '/hɪs/', b: 'his', ipaB: '/hɪz/', target: 'hiss'),
        's_z_bus_vs_buzz_q8': (a: 'rice', ipaA: '/raɪs/', b: 'rise', ipaB: '/raɪz/', target: 'rise'),
        's_z_bus_vs_buzz_q9': (a: 'loose', ipaA: '/luːs/', b: 'lose', ipaB: '/luːz/', target: 'loose'),
        's_z_bus_vs_buzz_q10': (a: 'gross', ipaA: '/ɡroʊs/', b: 'grows', ipaB: '/ɡroʊz/', target: 'grows'),
      },
    ),
    'sing-vs-thing': (
      title: '/s/ – /θ/', label: 'sing / thing', version: 'v3',
      questions: {
        'sing_vs_thing_q1': (a: 'sing', ipaA: '/sɪŋ/', b: 'thing', ipaB: '/θɪŋ/', target: 'sing'),
        'sing_vs_thing_q2': (a: 'sick', ipaA: '/sɪk/', b: 'thick', ipaB: '/θɪk/', target: 'thick'),
        'sing_vs_thing_q3': (a: 'seem', ipaA: '/siːm/', b: 'theme', ipaB: '/θiːm/', target: 'seem'),
        'sing_vs_thing_q4': (a: 'miss', ipaA: '/mɪs/', b: 'myth', ipaB: '/mɪθ/', target: 'myth'),
        'sing_vs_thing_q5': (a: 'sin', ipaA: '/sɪn/', b: 'thin', ipaB: '/θɪn/', target: 'sin'),
        'sing_vs_thing_q6': (a: 'tense', ipaA: '/tens/', b: 'tenth', ipaB: '/tenθ/', target: 'tenth'),
        'sing_vs_thing_q7': (a: 'mass', ipaA: '/mæs/', b: 'math', ipaB: '/mæθ/', target: 'mass'),
        'sing_vs_thing_q8': (a: 'force', ipaA: '/fɔːrs/', b: 'fourth', ipaB: '/fɔːrθ/', target: 'fourth'),
        'sing_vs_thing_q9': (a: 'mouse', ipaA: '/maʊs/', b: 'mouth', ipaB: '/maʊθ/', target: 'mouse'),
        'sing_vs_thing_q10': (a: 'gross', ipaA: '/ɡroʊs/', b: 'growth', ipaB: '/ɡroʊθ/', target: 'growth'),
      },
    ),
  };

  static String _assetPath(String version, String category, String word) {
    if (version == 'v3') {
      final prefix = switch (category) {
        'cheap-vs-sheep' => 'ch_sh',
        's-z-bus-vs-buzz' => 's_z',
        'sing-vs-thing' => 's_th',
        _ => throw const FormatException('IPA bundled category path'),
      };
      return 'assets/audio/ipa_sd_v3_${prefix}_$word.mp3';
    }
    return 'assets/audio/ipa_sd_${version}_$word.mp3';
  }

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

  static String? _ipaFor(String id, String word) {
    final definition = _definitions[id];
    if (definition == null) return null;
    final values = {
      for (final q in definition.questions.values) ...[
        if (q.a == word) q.ipaA,
        if (q.b == word) q.ipaB,
      ],
    };
    return values.length == 1 ? values.single : null;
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
    final seenAudio = <String, ({String category, String word, String ipa, int bytes})>{};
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
          row['asset'] != IpaBundledCatalog._assetPath(version, category, word) ||
          row['text_sha256'] != sha256.convert(utf8.encode(word)).toString() ||
          row['voice'] != 'slt' ||
          row['engine'] != 'FFmpeg libflite 2.2 (CMU US English)' ||
          duration is! num ||
          !duration.isFinite ||
          duration <= 0 ||
          duration > 5 ||
          size is! int || size <= 0 || size > 256 * 1024 ||
          digest is! String ||
          !RegExp(r'^[0-9a-f]{64}
        throw const FormatException('IPA bundled source identity');
      }
      final ipa = IpaBundledCatalog._ipaFor(category, word);
      final prior = seenAudio[digest];
      // Explicit same-word/source-IPA reuse (gross across two V3 categories)
      // or the reviewed US homophones witch/which may share identical
      // synthetic bytes. Every row still has its own category+word asset path.
      final sameWordOrApprovedHomophone = prior == null ||
          prior.word == word ||
          (version == 'v3' && category == 'cheap-vs-sheep' &&
              prior.category == category &&
              const {'witch', 'which'}.contains(prior.word) &&
              const {'witch', 'which'}.contains(word));
      if (ipa == null || (prior != null &&
          (!sameWordOrApprovedHomophone || prior.ipa != ipa || prior.bytes != size))) {
        throw const FormatException('IPA bundled conflicting audio identity');
      }
      seenAudio[digest] = (category: category, word: word, ipa: ipa, bytes: size);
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
).hasMatch(digest)) {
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
