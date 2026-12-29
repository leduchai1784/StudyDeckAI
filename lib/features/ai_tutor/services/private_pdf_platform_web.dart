import 'dart:js_interop';
import 'dart:typed_data';

@JS('studyDeckParsePrivatePdf')
external JSPromise<JSString> _parsePrivatePdf(JSUint8Array bytes);

Future<String> parsePrivatePdf(Uint8List bytes) async =>
    (await _parsePrivatePdf(bytes.toJS).toDart).toDart;
