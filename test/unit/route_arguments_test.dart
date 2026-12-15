import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/routes/route_arguments.dart';

void main() {
  test('absent, restored and wrong-type extras never cast into route data', () {
    for (final extra in [
      null,
      'stale',
      42,
      ['not a map'],
      {'id': 3}
    ]) {
      final args = RouteArguments(extra);
      expect(args.text('id'), isNull);
      expect(args.value<List<String>>('words'), isNull);
      expect(args.index('startIndex'), 0);
    }
  });

  test(
      'blank IDs rejected, optional indices non-negative, typed models retained',
      () {
    final words = ['kept'];
    final args = RouteArguments(<Object, Object>{
      'id': 'deck-uuid',
      'blank': '  ',
      'negative': -1,
      'fraction': 2.5,
      'index': 4,
      'words': words,
    });
    expect(args.text('id'), 'deck-uuid');
    expect(args.text('blank'), isNull);
    expect(args.index('negative'), 0);
    expect(args.index('fraction'), 0);
    expect(args.index('index'), 4);
    expect(identical(args.value<List<String>>('words'), words), isTrue);
  });
}
