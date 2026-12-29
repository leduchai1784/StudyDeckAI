// CI-only separately built fixture. Uses the actual browser file picker and
// application parser/search, never the production application entrypoint.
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

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: Scaffold(body: Text('Private document fixture'))));
  _report({'phase': 'ready'});
  final button = _document.callMethod<JSObject>('createElement'.toJS, 'button'.toJS);
  button.setProperty('id'.toJS, 'pick-fixture'.toJS);
  button.setProperty('textContent'.toJS, 'Choose fixture'.toJS);
  button.callMethod('setAttribute'.toJS, 'style'.toJS,
      'position:fixed;left:20px;top:50px;z-index:2147483647;background:white;color:black;padding:16px'.toJS);
  button.callMethod('addEventListener'.toJS, 'click'.toJS,
      ((JSAny? _) { unawaited(_pick()); }).toJS);
  _document.getProperty<JSObject>('body'.toJS).callMethod('appendChild'.toJS, button);
}

void _report(Map<String, Object?> value) =>
    _window.setProperty('privateDocumentFixture'.toJS, jsonEncode(value).toJS);

Future<void> _pick() async {
  _report({'phase': 'picking'});
  try {
    final input = await pickPrivateDocument();
    if (input == null) {
      _report({'phase': 'cancelled'});
      return;
    }
    final document = await PrivateDocument.parseAsync(input);
    final match = document.search('ecology');
    _report({
      'phase': 'passed',
      'filename': document.filename,
      'matches': match.map((hit) => {
        'locator': hit.locator,
        'excerpt': hit.excerpt,
      }).toList(),
      'crossPageMatches': document.search('algebra ecology').length,
    });
  } on PrivateDocumentException catch (error) {
    _report({'phase': 'rejected', 'kind': error.kind.name});
  } catch (_) {
    _report({'phase': 'failed'});
  }
}
