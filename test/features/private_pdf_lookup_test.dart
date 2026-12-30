import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_pdf_lookup.dart';

Matcher error(PrivatePdfError kind) =>
    throwsA(isA<PrivatePdfException>().having((e) => e.kind, 'kind', kind));

void main() {
  test('page index preserved, immutable, no invented page', () {
    final result = decodePrivatePdfReply('{"status":"ok","pages":["First","","Third"]}');
    expect(result, ['First','','Third']);
    expect(()=>result.add('fourth'), throwsUnsupportedError);
  });
  test('bounded finite response only', () {
    expect(()=>decodePrivatePdfReply('{"status":"encrypted"}'), error(PrivatePdfError.encrypted));
    expect(()=>decodePrivatePdfReply('{"status":"timeout"}'), error(PrivatePdfError.timeout));
    expect(()=>decodePrivatePdfReply('{"status":"ok","pages":[""]}'), error(PrivatePdfError.noText));
    expect(()=>decodePrivatePdfReply('{"status":"ok","pages":["a"],"filename":"no"}'), error(PrivatePdfError.invalid));
    expect(()=>decodePrivatePdfReply(jsonEncode({'status':'ok','pages':List.filled(25,'x')})), error(PrivatePdfError.invalid));
    expect(()=>decodePrivatePdfReply('{"status":"invalid","raw":"no"}'), error(PrivatePdfError.invalid));
    expect(()=>decodePrivatePdfReply(jsonEncode({'status':'ok','pages':List.filled(9,List.filled(32768,'x').join())})), error(PrivatePdfError.tooComplex));
  });
  test('nonweb deliberately unavailable and size checked before parser', () async {
    await expectLater(extractPrivatePdfPages(Uint8List(5*1024*1024+1)), error(PrivatePdfError.tooLarge));
    await expectLater(extractPrivatePdfPages(Uint8List(5*1024*1024)), error(PrivatePdfError.unavailable));
    await expectLater(extractPrivatePdfPages(Uint8List(4)), error(PrivatePdfError.unavailable));
  });
}
