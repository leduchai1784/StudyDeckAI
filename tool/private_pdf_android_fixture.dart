// Separate synthetic Android APK entry point. No login, learner files, store,
// provider, network, or normal production AI screen. Real native SAF and local
// Android WebView exercise the unchanged source extractor/retriever contract.
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_pdf_lookup.dart';

const _native = MethodChannel('studydeck/private_pdf_prototype');
void main() => runApp(const MaterialApp(home: _Fixture()));
class _Fixture extends StatefulWidget {
  const _Fixture();
  @override
  State<_Fixture> createState() => _FixtureState();
}
class _FixtureState extends State<_Fixture> {
  bool _busy = false;
  bool _ready = false;
  String _status = 'Checking local engine';
  String? _citation;
  void _report(Map<String,Object?> value) =>
      debugPrint('ANDROID_PRIVATE_PDF_FIXTURE ${jsonEncode(value)}', wrapWidth: 4000);

  @override
  void initState() {
    super.initState();
    unawaited(_probe());
  }
  Future<void> _probe() async {
    var ready = false;
    try {
      final result = await _native.invokeMethod<Object?>('probe');
      if (result is Map) {
        ready = result['ready'] == true;
        _report({
          'phase':'probe','ready':ready,
          'stage':result['stage'],'status':result['status'],
          'seenMask':result['seenMask'],'loadError':result['loadError'],
          'consoleErrors':result['consoleErrors'],'blockedRequests':result['blockedRequests'],
          'webViewVersion':result['webViewVersion'],'reason':result['reason'],
        });
      } else {
        _report({'phase':'probe','ready':false,'reason':'invalid_dto'});
      }
    } catch (_) {
      // No alternate parser or remote fallback.
      _report({'phase':'probe','ready':false,'reason':'channel_unavailable'});
    }
    if (mounted) {
      setState(() {
        _ready = ready;
        _status = ready ? 'Fixture ready' : 'Local engine unavailable';
      });
    }
  }

  Future<void> _select() async {
    if (!_ready || _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _status = 'Choosing synthetic PDF';
      _citation = null;
    });
    String outcome = 'unreadable';
    String? name;
    var blockedRequests = 0;
    try {
      final selected = await _native.invokeMethod<Object?>('pickPdf');
      if (selected == null) {
        outcome = 'cancelled';
      } else if (selected is Map && selected.length == 2 &&
          selected['filename'] is String && selected['bytes'] is Uint8List) {
        name = selected['filename'] as String;
        final bytes = selected['bytes'] as Uint8List;
        final doc = await PrivateDocument.parseAsync(
          PrivateDocumentInput(name, bytes),
          pdfExtractor: (data) async {
            final raw = await _native.invokeMethod<Object?>('parse', data);
            if (raw is! Map || raw.length != 2 || raw['reply'] is! String ||
                raw['blockedRequests'] is! int) {
              throw const PrivatePdfException(PrivatePdfError.invalid);
            }
            blockedRequests = raw['blockedRequests'] as int;
            if (blockedRequests != 0) {
              throw const PrivatePdfException(PrivatePdfError.unavailable);
            }
            return decodePrivatePdfReply(raw['reply'] as String);
          },
        );
        final matches = doc.search('third source');
        final absent = doc.search('uncited imaginary');
        final cross = doc.search('first third');
        outcome = 'ok';
        _report({
          'phase':'citation',
          'matches':matches.map((m)=>[m.locator,m.excerpt]).toList(),
          'absent':absent.length,
          'crossPage':cross.length,
        });
        if (matches.length == 1 && mounted) {
          _citation = '${matches.first.locator}: ${matches.first.excerpt}';
        }
      }
    } on PrivateDocumentException catch (error) {
      outcome = error.kind.name;
    } on PlatformException catch (error) {
      outcome = switch (error.code) {
        'OVERSIZED'=>'oversized',
        'UNSUPPORTED'=>'unsupported',
        'EMPTY'=>'empty',
        _=>'unreadable',
      };
    } catch (_) {
      outcome = 'unreadable';
    } finally {
      _report({'phase':'result','fixture':name,'outcome':outcome,
        'blockedRequests':blockedRequests});
      if (mounted) {
        setState(() {
          _busy = false;
          _status = 'Result $outcome';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Android local PDF fixture')),
    body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(_status),
      if (_citation != null) Text(_citation!),
      ElevatedButton(onPressed: _ready && !_busy ? () => unawaited(_select()) : null,
        child: const Text('Choose synthetic PDF')),
    ])),
  );
}
