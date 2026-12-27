import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory simulation of the MethodChannel contract, never an actual alarm.
class FakeStudyReminderPlatform {
  static const channel = MethodChannel('studydeck/learning_reminder');
  final calls = <MethodCall>[];
  String? owner;
  bool permission = false;
  bool grantOnRequest = false;
  int? minuteOfDay;
  int? lastEnabledMinute;
  Completer<bool>? pendingPermission;
  bool failNextStatus = false;
  bool corruptStatus = false;

  int count(String method) => calls.where((call) => call.method == method).length;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, _handle);
  }

  void uninstall() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  }

  Map<String, Object?> _status() => {
        'enabled': minuteOfDay != null && permission,
        'permissionGranted': permission,
        'minuteOfDay': permission ? minuteOfDay : null,
      };

  Future<Object?> _handle(MethodCall call) async {
    calls.add(call);
    final args = call.arguments as Map;
    final nextOwner = args['owner'] as String?;
    if (call.method == 'reconcileOwner') {
      if (nextOwner == null || owner != nextOwner || args['reset'] == true) {
        minuteOfDay = null;
      }
      owner = nextOwner;
      return true;
    }
    if (owner == null || owner != nextOwner) {
      throw PlatformException(code: 'WRONG_OWNER');
    }
    switch (call.method) {
      case 'status':
        if (failNextStatus) {
          failNextStatus = false;
          throw PlatformException(code: 'TEMPORARY_ERROR');
        }
        if (corruptStatus) return {'enabled': true, 'permissionGranted': false};
        if (!permission) minuteOfDay = null;
        return _status();
      case 'requestPermission':
        final pending = pendingPermission;
        permission = pending == null ? grantOnRequest : await pending.future;
        return permission;
      case 'enable':
        if (permission) {
          minuteOfDay = (args['hour'] as int) * 60 + (args['minute'] as int);
          lastEnabledMinute = minuteOfDay;
        }
        return _status();
      case 'disable':
        minuteOfDay = null;
        return _status();
      default:
        throw MissingPluginException(call.method);
    }
  }
}
