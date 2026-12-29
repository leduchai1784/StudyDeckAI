// TEST-ONLY entry point for an isolated Android emulator fixture APK.
// Exercises the same native MainActivity SAF channel and production local
// parser/ranker; never used in the product APK entry point.
import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';

const queries = <String, List<String>>{
  'studydeck-eval-science.txt': ['photosynthesis chemical', 'mitochondria energy', 'roots water soil', 'energy', 'photosynthesis roots', 'mitochondria chloroplast', 'algebra symbols', 'what is the'],
  'studydeck-eval-grammar.docx': ['completed events', 'present perfect earlier', 'modal possibility', 'past simple', 'past modal', 'perfect future', 'roots soil', 'what is the'],
};
void main() => runApp(const MaterialApp(home: _Fixture()));
class _Fixture extends StatefulWidget {
  const _Fixture();
  @override
  State<_Fixture> createState() => _FixtureState();
}
class _FixtureState extends State<_Fixture> {
  bool _busy = false;
  String _status = 'Benchmark ready';
  String? _evidence;
  void _report(Map<String,Object?> value) =>
      debugPrint('ANDROID_PRIVATE_DOC_EVAL ${jsonEncode(value)}', wrapWidth: 4000);
  Future<void> _pick() async {
    if (_busy) {
      return;
    }
    setState(() { _busy = true; _status = 'Choosing file'; _evidence = null; });
    try {
      final input = await pickPrivateDocument();
      if (!mounted) {
        return;
      }
      if (input == null) {
        _report({'phase':'cancelled'});
        setState(() => _status = 'Cancelled');
        return;
      }
      final list = queries[input.filename];
      if (list == null) {
        _report({'phase':'unexpected_fixture'});
        setState(() => _status = 'Unexpected fixture');
        return;
      }
      final doc = await PrivateDocument.parseAsync(input);
      if (!mounted) {
        return;
      }
      for (final query in list) {
        final clock = Stopwatch()..start();
        final matches = doc.search(query);
        final elapsed = clock.elapsedMicroseconds;
        _report({
          'phase':'case',
          'file':doc.filename,
          'query':query,
          'elapsed_us':elapsed,
          'actual':matches.map((hit) => [hit.locator,hit.excerpt]).toList(),
        });
      }
      final hit = doc.search(list.first).firstOrNull;
      _report({'phase':'completed','file':doc.filename,'count':list.length});
      setState(() {
        _status = 'Completed ${doc.filename}';
        _evidence = hit == null ? null : '${hit.locator}: ${hit.excerpt}';
      });
    } catch (_) {
      _report({'phase':'failed'});
      if (mounted) {
        setState(() => _status = 'Fixture failed');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Android document evaluation')),
    body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(_status),
      if (_evidence != null) Text(_evidence!),
      ElevatedButton(onPressed: _busy ? null : () => unawaited(_pick()),
          child: const Text('Choose synthetic document')),
    ])),
  );
}
