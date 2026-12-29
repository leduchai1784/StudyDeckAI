// CI-only synthetic retrieval benchmark. Runs the same file picker, parser
// and ranked search as the unified Tutor; never installed as product target.
import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:flutter/material.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';

@JS('window')
external JSObject get _window;
@JS('document')
external JSObject get _document;

PrivateDocument? _selected;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: Scaffold(body: Text('Synthetic source evaluation'))));
  final body = _document.getProperty<JSObject>('body'.toJS);
  final pick = _document.callMethod<JSObject>('createElement'.toJS, 'button'.toJS);
  pick.setProperty('id'.toJS, 'eval-pick'.toJS);
  pick.setProperty('textContent'.toJS, 'Choose benchmark document'.toJS);
  pick.callMethod('setAttribute'.toJS, 'style'.toJS,
      'position:fixed;left:20px;top:50px;z-index:2147483647;background:white;color:black;padding:16px'.toJS);
  pick.callMethod('addEventListener'.toJS, 'click'.toJS,
      ((JSAny? _) { unawaited(_pick()); }).toJS);
  body.callMethod('appendChild'.toJS, pick);
  final query = _document.callMethod<JSObject>('createElement'.toJS, 'input'.toJS);
  query.callMethod('setAttribute'.toJS, 'aria-label'.toJS, 'Benchmark question'.toJS);
  query.callMethod('setAttribute'.toJS, 'style'.toJS,
      'position:fixed;left:20px;top:120px;z-index:2147483647;background:white;color:black;padding:16px'.toJS);
  body.callMethod('appendChild'.toJS, query);
  final search = _document.callMethod<JSObject>('createElement'.toJS, 'button'.toJS);
  search.setProperty('textContent'.toJS, 'Search benchmark document'.toJS);
  search.callMethod('setAttribute'.toJS, 'style'.toJS,
      'position:fixed;left:20px;top:190px;z-index:2147483647;background:white;color:black;padding:16px'.toJS);
  search.callMethod('addEventListener'.toJS, 'click'.toJS,
      ((JSAny? _) { _search(query.getProperty<JSString>('value'.toJS).toDart); }).toJS);
  body.callMethod('appendChild'.toJS, search);
  _report({'phase': 'ready'});
}
void _report(Map<String, Object?> status) =>
    _window.setProperty('privateDocumentEval'.toJS, jsonEncode(status).toJS);

Future<void> _pick() async {
  _selected = null;
  _report({'phase': 'picking'});
  try {
    final input = await pickPrivateDocument();
    if (input == null) {
      _report({'phase': 'cancelled'});
      return;
    }
    final doc = await PrivateDocument.parseAsync(input);
    _selected = doc;
    _report({'phase': 'selected', 'filename': doc.filename});
  } catch (_) {
    _report({'phase': 'rejected'});
  }
}

void _search(String query) {
  final document = _selected;
  if (document == null) {
    _report({'phase': 'no_document'});
    return;
  }
  final clock = Stopwatch()..start();
  final matches = document.search(query);
  final elapsed = clock.elapsedMicroseconds;
  _report({
    'phase':'searched',
    'filename':document.filename,
    'query':query,
    'elapsed_us':elapsed,
    'matches':matches.map((hit) => [hit.locator,hit.excerpt]).toList(),
  });
}
