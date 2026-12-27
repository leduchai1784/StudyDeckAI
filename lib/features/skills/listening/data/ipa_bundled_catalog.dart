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
typedef _V4BankDefinition = ({String path, String sha});
typedef _V4BankClip = ({String digest, int bytes, String encoded});

class IpaBundledCatalog {
  // V1 identities retained for the original independently reviewed b/p batch.
  static const categoryId = 'b-p-big-vs-pig';
  static const sourceLabel = 'Giọng Mỹ tổng hợp · lưu sẵn';
  static const partialSourceLabel = 'Giọng Mỹ lưu sẵn · chỉ câu này';
  static const manifestPath = 'assets/audio/ipa_sd_v1_manifest.json';
  static const manifestSha256 =
      'bb310b49b0ad0b9095de5dbfb2c05cb3f3511e240a22d509efcac0c68bb05ecc';
  static const manifestV2Path = 'assets/audio/ipa_sd_v2_manifest.json';
  static const manifestV2Sha256 =
      '8ee7ed3988e698cf070845585c0e7814baa4f27e1cd3264d701bf7d18d42d7cc';
  static const manifestV3Path = 'assets/audio/ipa_sd_v3_manifest.json';
  static const manifestV3Sha256 = 'f753ff920b463273f70b4195d2db94cc6fdc692f34c18c7fe6e256f6eedec7e3';

  // V4 bank *format* is also used by later exact source versions.
  static const Map<String, _V4BankDefinition> _v4Banks = {
    'cat-vs-cut': (path: 'assets/audio/ipa_sd_partial_v1_cat-vs-cut.json', sha: '0d94da0b6f1ba2df73772b86a97c81badd872a4a242858cede53cb4c5297862e'),
    'h-r-hat-vs-rat': (path: 'assets/audio/ipa_sd_partial_v1_h-r-hat-vs-rat.json', sha: '01f9df2a428e1b68a1b9b3cd4a74b6210e068231d16b3a71881e720d9e0a9037'),
    'want-vs-wont': (path: 'assets/audio/ipa_sd_v6_want-vs-wont.json', sha: '3eb251591263c301487683cfac3011803c487b545a4581e586684b50312603e2'),
    'i-vs-ee-it-vs-eat': (path: 'assets/audio/ipa_sd_v5_i-vs-ee-it-vs-eat.json', sha: 'bfa09be7550b9f65ed3233b007e269db5c5dd1d883e63556249fa69ab9281022'),
    'wet-vs-wait': (path: 'assets/audio/ipa_sd_v4_wet-vs-wait.json', sha: 'e8d939540bc14a71b3b518ee75e541339dd7707a524919216cacecd48252b010'),
    'f-h-fat-vs-hat': (path: 'assets/audio/ipa_sd_v4_f-h-fat-vs-hat.json', sha: 'a87c9622376c8aab78428f0d0ffea2631d7fb874dccdbbb12b446e032cc66096'),
    'f-p-fan-vs-pan': (path: 'assets/audio/ipa_sd_v4_f-p-fan-vs-pan.json', sha: 'bf2f866918a1854411b9c4b8585370062988ed21724b139061e61fde3f8b3fb5'),
    'so-vs-show': (path: 'assets/audio/ipa_sd_v4_so-vs-show.json', sha: 'd569ebb0b589eb8cc4c545d95b74c9c8d50644095ff6d2375ae448518d7d6682'),
    'tank-vs-thank': (path: 'assets/audio/ipa_sd_v4_tank-vs-thank.json', sha: 'f3bc25947c47ee5f45e5845697c39b74ea57de53064711d13cca800b9bdd9dac'),
  };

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
    'wet-vs-wait': (
      title: '/e/ – /eɪ/', label: 'wet / wait', version: 'v4',
      questions: {
        'wet_vs_wait_q1': (a: 'wet', ipaA: '/wet/', b: 'wait', ipaB: '/weɪt/', target: 'wet'),
        'wet_vs_wait_q2': (a: 'pen', ipaA: '/pen/', b: 'pain', ipaB: '/peɪn/', target: 'pain'),
        'wet_vs_wait_q3': (a: 'fell', ipaA: '/fel/', b: 'fail', ipaB: '/feɪl/', target: 'fell'),
        'wet_vs_wait_q4': (a: 'test', ipaA: '/test/', b: 'taste', ipaB: '/teɪst/', target: 'taste'),
        'wet_vs_wait_q5': (a: 'well', ipaA: '/wel/', b: 'whale', ipaB: '/weɪl/', target: 'well'),
        'wet_vs_wait_q6': (a: 'chess', ipaA: '/tʃes/', b: 'chase', ipaB: '/tʃeɪs/', target: 'chase'),
        'wet_vs_wait_q7': (a: 'gel', ipaA: '/dʒel/', b: 'jail', ipaB: '/dʒeɪl/', target: 'gel'),
        'wet_vs_wait_q8': (a: 'led', ipaA: '/led/', b: 'laid', ipaB: '/leɪd/', target: 'laid'),
        'wet_vs_wait_q9': (a: 'men', ipaA: '/men/', b: 'main', ipaB: '/meɪn/', target: 'men'),
        'wet_vs_wait_q10': (a: 'bell', ipaA: '/bel/', b: 'bail', ipaB: '/beɪl/', target: 'bail'),
      },
    ),
    'f-h-fat-vs-hat': (
      title: '/f/ – /h/', label: 'fat / hat', version: 'v4',
      questions: {
        'f_h_fat_vs_hat_q1': (a: 'fat', ipaA: '/fæt/', b: 'hat', ipaB: '/hæt/', target: 'fat'),
        'f_h_fat_vs_hat_q2': (a: 'fair', ipaA: '/fer/', b: 'hair', ipaB: '/her/', target: 'hair'),
        'f_h_fat_vs_hat_q3': (a: 'farm', ipaA: '/fɑːrm/', b: 'harm', ipaB: '/hɑːrm/', target: 'farm'),
        'f_h_fat_vs_hat_q4': (a: 'phone', ipaA: '/foʊn/', b: 'hone', ipaB: '/hoʊn/', target: 'hone'),
        'f_h_fat_vs_hat_q5': (a: 'fill', ipaA: '/fɪl/', b: 'hill', ipaB: '/hɪl/', target: 'fill'),
        'f_h_fat_vs_hat_q6': (a: 'fate', ipaA: '/feɪt/', b: 'hate', ipaB: '/heɪt/', target: 'hate'),
        'f_h_fat_vs_hat_q7': (a: 'fart', ipaA: '/fɑːrt/', b: 'heart', ipaB: '/hɑːrt/', target: 'fart'),
        'f_h_fat_vs_hat_q8': (a: 'fog', ipaA: '/fɑːɡ/', b: 'hog', ipaB: '/hɑːɡ/', target: 'hog'),
        'f_h_fat_vs_hat_q9': (a: 'fear', ipaA: '/fɪr/', b: 'hear', ipaB: '/hɪr/', target: 'fear'),
        'f_h_fat_vs_hat_q10': (a: 'five', ipaA: '/faɪv/', b: 'hive', ipaB: '/haɪv/', target: 'hive'),
      },
    ),
    'f-p-fan-vs-pan': (
      title: '/f/ – /p/', label: 'fan / pan', version: 'v4',
      questions: {
        'f_p_fan_vs_pan_q1': (a: 'fan', ipaA: '/fæn/', b: 'pan', ipaB: '/pæn/', target: 'fan'),
        'f_p_fan_vs_pan_q2': (a: 'foot', ipaA: '/fʊt/', b: 'put', ipaB: '/pʊt/', target: 'put'),
        'f_p_fan_vs_pan_q3': (a: 'feel', ipaA: '/fiːl/', b: 'peel', ipaB: '/piːl/', target: 'feel'),
        'f_p_fan_vs_pan_q4': (a: 'fool', ipaA: '/fuːl/', b: 'pool', ipaB: '/puːl/', target: 'pool'),
        'f_p_fan_vs_pan_q5': (a: 'face', ipaA: '/feɪs/', b: 'pace', ipaB: '/peɪs/', target: 'face'),
        'f_p_fan_vs_pan_q6': (a: 'beef', ipaA: '/biːf/', b: 'beep', ipaB: '/biːp/', target: 'beep'),
        'f_p_fan_vs_pan_q7': (a: 'coffee', ipaA: '/kɑːfi/', b: 'copy', ipaB: '/kɑːpi/', target: 'coffee'),
        'f_p_fan_vs_pan_q8': (a: 'cuff', ipaA: '/kʌf/', b: 'cup', ipaB: '/kʌp/', target: 'cup'),
        'f_p_fan_vs_pan_q9': (a: 'cough', ipaA: '/kɑːf/', b: 'cop', ipaB: '/kɑːp/', target: 'cough'),
        'f_p_fan_vs_pan_q10': (a: 'leaf', ipaA: '/liːf/', b: 'leap', ipaB: '/liːp/', target: 'leap'),
      },
    ),
    'so-vs-show': (
      title: '/s/ – /ʃ/', label: 'so / show', version: 'v4',
      questions: {
        'so_vs_show_q1': (a: 'so', ipaA: '/soʊ/', b: 'show', ipaB: '/ʃoʊ/', target: 'so'),
        'so_vs_show_q2': (a: 'save', ipaA: '/seɪv/', b: 'shave', ipaB: '/ʃeɪv/', target: 'shave'),
        'so_vs_show_q3': (a: 'same', ipaA: '/seɪm/', b: 'shame', ipaB: '/ʃeɪm/', target: 'same'),
        'so_vs_show_q4': (a: 'self', ipaA: '/self/', b: 'shelf', ipaB: '/ʃelf/', target: 'shelf'),
        'so_vs_show_q5': (a: 'sip', ipaA: '/sɪp/', b: 'ship', ipaB: '/ʃɪp/', target: 'sip'),
        'so_vs_show_q6': (a: 'sock', ipaA: '/sɑːk/', b: 'shock', ipaB: '/ʃɑːk/', target: 'shock'),
        'so_vs_show_q7': (a: 'mess', ipaA: '/mes/', b: 'mesh', ipaB: '/meʃ/', target: 'mess'),
        'so_vs_show_q8': (a: 'parcel', ipaA: '/pɑːrsəl/', b: 'partial', ipaB: '/pɑːrʃəl/', target: 'partial'),
        'so_vs_show_q9': (a: 'crust', ipaA: '/krʌst/', b: 'crushed', ipaB: '/krʌʃt/', target: 'crust'),
        'so_vs_show_q10': (a: 'fist', ipaA: '/fɪst/', b: 'fished', ipaB: '/fɪʃt/', target: 'fished'),
      },
    ),
    'tank-vs-thank': (
      title: '/t/ – /θ/', label: 'tank / thank', version: 'v4',
      questions: {
        'tank_vs_thank_q1': (a: 'tank', ipaA: '/tæŋk/', b: 'thank', ipaB: '/θæŋk/', target: 'tank'),
        'tank_vs_thank_q2': (a: 'team', ipaA: '/tiːm/', b: 'theme', ipaB: '/θiːm/', target: 'theme'),
        'tank_vs_thank_q3': (a: 'tick', ipaA: '/tɪk/', b: 'thick', ipaB: '/θɪk/', target: 'tick'),
        'tank_vs_thank_q4': (a: 'tin', ipaA: '/tɪn/', b: 'thin', ipaB: '/θɪn/', target: 'thin'),
        'tank_vs_thank_q5': (a: 'tree', ipaA: '/triː/', b: 'three', ipaB: '/θriː/', target: 'tree'),
        'tank_vs_thank_q6': (a: 'true', ipaA: '/truː/', b: 'threw', ipaB: '/θruː/', target: 'threw'),
        'tank_vs_thank_q7': (a: 'trust', ipaA: '/trʌst/', b: 'thrust', ipaB: '/θrʌst/', target: 'trust'),
        'tank_vs_thank_q8': (a: 'mat', ipaA: '/mæt/', b: 'math', ipaB: '/mæθ/', target: 'math'),
        'tank_vs_thank_q9': (a: 'fate', ipaA: '/feɪt/', b: 'faith', ipaB: '/feɪθ/', target: 'fate'),
        'tank_vs_thank_q10': (a: 'oat', ipaA: '/oʊt/', b: 'oath', ipaB: '/oʊθ/', target: 'oath'),
      },
    ),
    'i-vs-ee-it-vs-eat': (
      title: '/ɪ/ – /iː/', label: 'it / eat', version: 'v5',
      questions: {
        'i_vs_ee_it_vs_eat_q1': (a: 'it', ipaA: '/ɪt/', b: 'eat', ipaB: '/iːt/', target: 'it'),
        'i_vs_ee_it_vs_eat_q2': (a: 'bin', ipaA: '/bɪn/', b: 'bean', ipaB: '/biːn/', target: 'bean'),
        'i_vs_ee_it_vs_eat_q3': (a: 'his', ipaA: '/hɪz/', b: 'he\'s', ipaB: '/hiːz/', target: 'his'),
        'i_vs_ee_it_vs_eat_q4': (a: 'sit', ipaA: '/sɪt/', b: 'seat', ipaB: '/siːt/', target: 'seat'),
        'i_vs_ee_it_vs_eat_q5': (a: 'fill', ipaA: '/fɪl/', b: 'feel', ipaB: '/fiːl/', target: 'fill'),
        'i_vs_ee_it_vs_eat_q6': (a: 'sick', ipaA: '/sɪk/', b: 'seek', ipaB: '/siːk/', target: 'seek'),
        'i_vs_ee_it_vs_eat_q7': (a: 'sin', ipaA: '/sɪn/', b: 'seen', ipaB: '/siːn/', target: 'sin'),
        'i_vs_ee_it_vs_eat_q8': (a: 'tin', ipaA: '/tɪn/', b: 'teen', ipaB: '/tiːn/', target: 'teen'),
        'i_vs_ee_it_vs_eat_q9': (a: 'hip', ipaA: '/hɪp/', b: 'heap', ipaB: '/hiːp/', target: 'hip'),
        'i_vs_ee_it_vs_eat_q10': (a: 'dip', ipaA: '/dɪp/', b: 'deep', ipaB: '/diːp/', target: 'deep'),
      },
    ),
    'want-vs-wont': (
      title: '/ɒ/ – /ɑː/ – /əʊ/', label: 'want / won\'t', version: 'v6',
      questions: {
        'want_vs_wont_q1': (a: 'want', ipaA: '/wɑːnt/', b: 'won\'t', ipaB: '/woʊnt/', target: 'want'),
        'want_vs_wont_q2': (a: 'not', ipaA: '/nɑːt/', b: 'note', ipaB: '/noʊt/', target: 'note'),
        'want_vs_wont_q3': (a: 'on', ipaA: '/ɑːn/', b: 'own', ipaB: '/oʊn/', target: 'on'),
        'want_vs_wont_q4': (a: 'rod', ipaA: '/rɑːd/', b: 'road', ipaB: '/roʊd/', target: 'road'),
        'want_vs_wont_q5': (a: 'bond', ipaA: '/bɑːnd/', b: 'boned', ipaB: '/boʊnd/', target: 'bond'),
        'want_vs_wont_q6': (a: 'cop', ipaA: '/kɑːp/', b: 'cope', ipaB: '/koʊp/', target: 'cope'),
        'want_vs_wont_q7': (a: 'pop', ipaA: '/pɑːp/', b: 'pope', ipaB: '/poʊp/', target: 'pop'),
        'want_vs_wont_q8': (a: 'sock', ipaA: '/sɑːk/', b: 'soak', ipaB: '/soʊk/', target: 'soak'),
        'want_vs_wont_q9': (a: 'mod', ipaA: '/mɑːd/', b: 'mode', ipaB: '/moʊd/', target: 'mod'),
        'want_vs_wont_q10': (a: 'con', ipaA: '/kɑːn/', b: 'cone', ipaB: '/koʊn/', target: 'cone'),
      },
    ),
    'cat-vs-cut': (
      title: '/æ/ – /ʌ/', label: 'cat / cut', version: 'partial-v1',
      questions: {
        'cat_vs_cut_q1': (a: 'cat', ipaA: '/kæt/', b: 'cut', ipaB: '/kʌt/', target: 'cat'),
        'cat_vs_cut_q2': (a: 'bad', ipaA: '/bæd/', b: 'bud', ipaB: '/bʌd/', target: 'bud'),
        'cat_vs_cut_q3': (a: 'fan', ipaA: '/fæn/', b: 'fun', ipaB: '/fʌn/', target: 'fan'),
        'cat_vs_cut_q4': (a: 'hat', ipaA: '/hæt/', b: 'hut', ipaB: '/hʌt/', target: 'hut'),
        'cat_vs_cut_q6': (a: 'ran', ipaA: '/ræn/', b: 'run', ipaB: '/rʌn/', target: 'run'),
        'cat_vs_cut_q7': (a: 'sang', ipaA: '/sæŋ/', b: 'sung', ipaB: '/sʌŋ/', target: 'sang'),
        'cat_vs_cut_q8': (a: 'back', ipaA: '/bæk/', b: 'buck', ipaB: '/bʌk/', target: 'buck'),
        'cat_vs_cut_q9': (a: 'hang', ipaA: '/hæŋ/', b: 'hung', ipaB: '/hʌŋ/', target: 'hang'),
        'cat_vs_cut_q10': (a: 'mad', ipaA: '/mæd/', b: 'mud', ipaB: '/mʌd/', target: 'mud'),
      },
    ),
    'h-r-hat-vs-rat': (
      title: '/h/ – /r/', label: 'hat / rat', version: 'partial-v1',
      questions: {
        'h_r_hat_vs_rat_q1': (a: 'hat', ipaA: '/hæt/', b: 'rat', ipaB: '/ræt/', target: 'hat'),
        'h_r_hat_vs_rat_q2': (a: 'head', ipaA: '/hed/', b: 'red', ipaB: '/red/', target: 'red'),
        'h_r_hat_vs_rat_q4': (a: 'hang', ipaA: '/hæŋ/', b: 'rang', ipaB: '/ræŋ/', target: 'rang'),
        'h_r_hat_vs_rat_q5': (a: 'hate', ipaA: '/heɪt/', b: 'rate', ipaB: '/reɪt/', target: 'hate'),
        'h_r_hat_vs_rat_q6': (a: 'hot', ipaA: '/hɑːt/', b: 'rot', ipaB: '/rɑːt/', target: 'rot'),
        'h_r_hat_vs_rat_q7': (a: 'hair', ipaA: '/her/', b: 'rare', ipaB: '/rer/', target: 'hair'),
        'h_r_hat_vs_rat_q8': (a: 'hip', ipaA: '/hɪp/', b: 'rip', ipaB: '/rɪp/', target: 'rip'),
        'h_r_hat_vs_rat_q9': (a: 'hail', ipaA: '/heɪl/', b: 'rail', ipaB: '/reɪl/', target: 'hail'),
        'h_r_hat_vs_rat_q10': (a: 'hose', ipaA: '/hoʊz/', b: 'rose', ipaB: '/roʊz/', target: 'rose'),
      },
    ),
  };

  static String _assetPath(String version, String category, String word) {
    if (version == 'v4' || version == 'v5' || version == 'v6' || version == 'partial-v1') {
      return _v4Banks[category]?.path ?? (throw const FormatException('IPA bank category'));
    }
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
    if (pair == null) return null;
    final expectedType = const {'wet-vs-wait', 'i-vs-ee-it-vs-eat', 'want-vs-wont', 'cat-vs-cut'}.contains(pair.id)
        ? IpaSoundType.vowel : IpaSoundType.consonant;
    if (pair.soundType != expectedType) return null;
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
    if (pair == null || definition == null || definition.version == 'partial-v1') return false;
    return pair.questions.any((q) => _questionMatches(definition, q) &&
        pair.questions.where((item) => item.id == q.id).length == 1);
  }

  static bool coversPair(IpaMinimalPairCategory? pair) {
    final definition = _matchCategory(pair);
    if (pair == null || definition == null || definition.version == 'partial-v1') return false;
    final count = definition.questions.length;
    return pair.questions.length == count &&
        pair.questions.map((q) => q.id).toSet().length == count &&
        (pair.declaredTotalQuestions ?? pair.questions.length) == count &&
        pair.questions.every((q) => _questionMatches(definition, q));
  }

  /// Partial sources never enable the category-wide default. Only a complete
  /// current ten-question snapshot with unique IDs, including the known
  /// unbundled question ID, is eligible for an explicit per-question choice.
  static bool hasPartialSource(IpaMinimalPairCategory? pair) {
    final definition = _matchCategory(pair);
    if (pair == null || definition == null || definition.version != 'partial-v1') return false;
    final excluded = switch (pair.id) {
      'cat-vs-cut' => 'cat_vs_cut_q5',
      'h-r-hat-vs-rat' => 'h_r_hat_vs_rat_q3',
      _ => '',
    };
    final expectedIds = {...definition.questions.keys, excluded};
    final actual = pair.questions.map((q) => q.id).toSet();
    return excluded.isNotEmpty && pair.questions.length == 10 &&
        actual.length == 10 && actual.containsAll(expectedIds) &&
        (pair.declaredTotalQuestions ?? pair.questions.length) == 10;
  }

  static bool coversPartialQuestion(IpaMinimalPairCategory? pair, String? questionId) {
    if (pair == null || questionId == null || !hasPartialSource(pair)) return false;
    final definition = _definitions[pair.id]!;
    final matching = pair.questions.where((q) => q.id == questionId).toList();
    return matching.length == 1 && _questionMatches(definition, matching.single);
  }

  static IpaBundledClip? clipFor(
      IpaMinimalPairCategory? pair, String? questionId, String word) {
    final definition = _matchCategory(pair);
    if (pair == null || definition == null || questionId == null) return null;
    if (definition.version == 'partial-v1' && !coversPartialQuestion(pair, questionId)) return null;
    final matches = pair.questions.where((q) => q.id == questionId).toList();
    if (matches.length != 1 || !_questionMatches(definition, matches.single)) {
      return null;
    }
    final question = definition.questions[questionId]!;
    final exactContraction = (definition.version == 'v5' &&
        pair.id == 'i-vs-ee-it-vs-eat' &&
        questionId == 'i_vs_ee_it_vs_eat_q3' && word == "he's") ||
        (definition.version == 'v6' && pair.id == 'want-vs-wont' &&
        questionId == 'want_vs_wont_q1' && word == "won't");
    if ((word != question.a && word != question.b) ||
        (!exactContraction && !RegExp(r'^[a-z]+$').hasMatch(word))) {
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
  final _v4Banks = <String, Map<String, _V4BankClip>>{};

  Future<Map<String, _V4BankClip>> _readV4Bank(String category) async {
    final definition = IpaBundledCatalog._v4Banks[category];
    if (definition == null) throw const FormatException('IPA V4 unknown category');
    final bytes = await _bundle.load(definition.path);
    if (bytes.lengthInBytes <= 0 || bytes.lengthInBytes > 400000) {
      throw const FormatException('IPA V4 bank size');
    }
    final rawBytes = bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    if (sha256.convert(rawBytes).toString() != definition.sha) {
      throw const FormatException('IPA V4 bank digest');
    }
    final raw = jsonDecode(utf8.decode(rawBytes));
    if (raw is! Map<String, dynamic> || raw['schema'] != 1 ||
        raw['category_id'] != category ||
        raw['voice_label'] != 'Giọng tổng hợp Mỹ (StudyDeck)' ||
        raw['engine'] != 'FFmpeg libflite 2.2 (CMU US English)' ||
        raw['format'] != 'MP3 mono 16000 Hz, 32 kbps') {
      throw const FormatException('IPA V4 bank schema');
    }
    final expectedWords = IpaBundledCatalog.wordsFor(category);
    final clips = raw['clips'];
    if (clips is! List || clips.length != expectedWords.length) {
      throw const FormatException('IPA V4 bank word count');
    }
    final result = <String, _V4BankClip>{};
    final seen = <String>{};
    for (final row in clips) {
      if (row is! Map<String, dynamic>) throw const FormatException('IPA V4 row');
      final word = row['word'], digest = row['audio_sha256'];
      final size = row['bytes'], duration = row['duration_seconds'];
      final encoded = row['audio_base64'];
      if (row['category_id'] != category || word is! String ||
          !expectedWords.contains(word) || result.containsKey(word) ||
          row['text_sha256'] != sha256.convert(utf8.encode(word)).toString() ||
          row['voice'] != 'slt' ||
          row['engine'] != 'FFmpeg libflite 2.2 (CMU US English)' ||
          duration is! num || !duration.isFinite || duration <= 0 || duration > 5 ||
          size is! int || size <= 0 || size > 256 * 1024 ||
          digest is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) ||
          !seen.add(digest) ||
          IpaBundledCatalog._ipaFor(category, word) == null ||
          encoded is! String || encoded.isEmpty || encoded.length > 350000 ||
          encoded.length != ((size + 2) ~/ 3) * 4 ||
          !RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(encoded)) {
        throw const FormatException('IPA V4 row identity');
      }
      result[word] = (digest: digest, bytes: size, encoded: encoded);
    }
    if (!result.keys.toSet().containsAll(expectedWords)) {
      throw const FormatException('IPA V4 bank incomplete');
    }
    return Map.unmodifiable(result);
  }

  Future<Uint8List> _verifiedV4Bytes(IpaBundledClip clip) async {
    // Cache only successful, verified banks. Avoid storing a failed in-flight
    // Future; consecutive retries and cancellation remain independent.
    var clips = _v4Banks[clip.categoryId];
    if (clips == null) {
      clips = await _readV4Bank(clip.categoryId);
      _v4Banks[clip.categoryId] = clips;
    }
    final expected = clips[clip.word];
    if (expected == null) throw const FormatException('IPA V4 missing word');
    final bytes = base64Decode(expected.encoded);
    if (bytes.isEmpty || bytes.length != expected.bytes ||
        sha256.convert(bytes).toString() != expected.digest) {
      throw const FormatException('IPA V4 audio digest');
    }
    return bytes;
  }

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
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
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
    if (clip.manifestVersion == 'v4' || clip.manifestVersion == 'v5' || clip.manifestVersion == 'v6' || clip.manifestVersion == 'partial-v1') {
      final bytes = await _verifiedV4Bytes(clip);
      _verified[cacheKey] = Uint8List.fromList(bytes);
      return Uint8List.fromList(bytes);
    }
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
