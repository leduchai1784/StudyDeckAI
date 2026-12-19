// @dart=3.4

import 'dart:async';
import 'dart:js_interop';

@JS('navigator.mediaDevices')
external JSObject? get _devices;
@JS('globalThis.MediaRecorder')
external JSObject? get _constructor;
@JS('navigator.mediaDevices.getUserMedia')
external JSPromise<_Stream> _capture(JSObject constraints);
@JS('URL.createObjectURL')
external String _createUrl(JSObject blob);
@JS('URL.revokeObjectURL')
external void _revokeUrl(String url);

extension type _Stream(JSObject _) implements JSObject {
  external JSArray<_Track> getTracks();
}
extension type _Track(JSObject _) implements JSObject {
  external void stop();
}
extension type _Data(JSObject _) implements JSObject {
  external _Blob get data;
}
extension type _Blob(JSObject _) implements JSObject {
  external int get size;
}
@JS('MediaRecorder')
extension type _Recorder._(JSObject _) implements JSObject {
  external _Recorder(_Stream stream);
  external set ondataavailable(JSFunction callback);
  external set onstop(JSFunction callback);
  external set onerror(JSFunction callback);
  external void start();
  external void stop();
}

/// One attempt per instance. No timeslice, so stop yields a single blob.
class CefrBrowserRecording {
  _Stream? _stream;
  _Recorder? _recorder;
  final _done = Completer<_Blob?>();
  String? _url;
  bool _disposed = false;

  Future<void> start() async {
    if (_devices == null || _constructor == null) {
      throw UnsupportedError('MediaRecorder');
    }
    _stream = await _capture({'audio': true}.jsify() as JSObject).toDart;
    if (_disposed) {
      _release();
      return;
    }
    try {
      final recorder = _Recorder(_stream!);
      _Blob? blob;
      recorder.ondataavailable = ((_Data event) {
        if (event.data.size > 0) blob = event.data;
      }).toJS;
      recorder.onstop = (() {
        if (!_done.isCompleted) _done.complete(blob);
        _release();
      }).toJS;
      recorder.onerror = (() {
        if (!_done.isCompleted) _done.complete(null);
        _release();
      }).toJS;
      recorder.start();
      _recorder = recorder;
    } catch (_) {
      _release();
      rethrow;
    }
  }

  Future<String?> stop() async {
    try {
      _recorder?.stop();
      final blob = await _done.future.timeout(const Duration(seconds: 3));
      if (_disposed || blob == null) return null;
      return _url = _createUrl(blob);
    } finally {
      _release();
    }
  }

  void _release() {
    for (final track in _stream?.getTracks().toDart ?? <_Track>[]) {
      track.stop();
    }
    _stream = null;
    _recorder = null;
  }

  void dispose() {
    _disposed = true;
    _release();
    if (_url != null) _revokeUrl(_url!);
    _url = null;
  }
}
