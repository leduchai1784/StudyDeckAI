import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/models/vocabulary_completeness.dart';

Map<String, dynamic> completeWord() => {
      'id': 123,
      'title': 'opportunity',
      'viword': 'cơ hội',
      'description': 'A chance to do something.',
      'part_of_speech': 'n.',
      'transcription': '/ˌɒpəˈtjuːnəti/',
      'example': 'This is an opportunity to learn.',
      'join_status': 'enriched_word_atlas',
    };

void main() {
  test(
      'combined levels deduplicate complete matches and retain different senses',
      () {
    final original = completeWord();
    final duplicate = completeWord()..['id'] = 999;
    final otherSense = completeWord()
      ..addAll({'id': 777, 'description': 'A different sense.'});
    final sources = [
      {
        'id': 'A1',
        'words': [original],
        'catalog_preview': false
      },
      {
        'id': 'CEFR_A1',
        'words': [duplicate, otherSense],
        'catalog_preview': true
      },
    ];
    final result = mergeCompleteCefrTopics('A1', sources);
    expect((result['words'] as List).map((w) => w['id']), [123, 777]);
    expect(result['word_count'], 2);
    expect(result['catalog_preview'], true);
    expect(sources[1]['words'], hasLength(2));
    expect(() => mergeCompleteCefrTopics('C1', [sources.first]),
        throwsFormatException);
    expect(
        mergeCompleteCefrTopics('C1', [
          {...sources.first, 'id': 'C1'}
        ])['catalog_preview'],
        false);
  });
  test('merged catalog rejects conflicting IDs and invalid level bindings', () {
    final other = completeWord()..['description'] = 'Different meaning';
    expect(
        () => mergeCompleteCefrTopics('A1', [
              {
                'id': 'A1',
                'words': [completeWord(), other]
              }
            ]),
        throwsFormatException);
    expect(
        () => mergeCompleteCefrTopics('D1', [
              {
                'words': [completeWord()]
              }
            ]),
        throwsFormatException);
  });
  test('requires every real field before model fallback can hide missing data',
      () {
    for (final field in cefrRequiredFields) {
      for (final value in [null, '', ' \n ', '\u200B', 'N/A', '—', 123]) {
        final word = completeWord()..[field] = value;
        expect(isCompleteCefrWord(word), isFalse, reason: '$field=$value');
        expect(missingCefrFields(word), contains(field));
      }
    }
  });
  test('optional fields and source review state do not imply missing content',
      () {
    final word = completeWord()..['review_status'] = 'pending';
    expect(isCompleteCefrWord(word), isTrue);
    word['title'] = 'unknown';
    expect(isCompleteCefrWord(word), isTrue);
  });
  test('filters without overwriting source, IDs, order or approval state', () {
    final first = completeWord()..['review_status'] = 'pending';
    final incomplete = completeWord()..remove('viword');
    final last = completeWord()..['id'] = 999;
    final source = {
      'id': 'CEFR_A1',
      'words': [first, incomplete, last],
      'word_count': 3,
      'enriched_count': 3,
      'metadata_only_count': 0,
      'review_status': 'pending',
    };
    final result = completeCefrTopic(source);
    expect((result['words'] as List).map((w) => w['id']), [123, 999]);
    expect(result['word_count'], 2);
    expect(result['enriched_count'], 2);
    expect(result['metadata_only_count'], 0);
    expect(result['review_status'], 'pending');
    expect(source['word_count'], 3);
    expect(source['words'], hasLength(3));
    expect(completeCefrTopic(result), result);
  });
  test('all incomplete is an honest empty payload; malformed shapes fail', () {
    expect(
        completeCefrTopic({
          'words': [
            {'title': 'x'}
          ]
        })['words'],
        isEmpty);
    expect(() => completeCefrTopic({'words': null}), throwsFormatException);
    expect(
        () => completeCefrTopic({
              'words': [123]
            }),
        throwsFormatException);
  });
}
