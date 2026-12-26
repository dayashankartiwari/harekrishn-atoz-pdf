import 'dart:io';

import 'package:flutter/services.dart';

/// Whether real AR measuring can run on this phone: Apple AR on iPhone, Google AR on Android phones that have it.
/// Other phones use the flat-sheet Area.
class ArSupport {
  ArSupport._();

  static const _channel = MethodChannel('com.scanfam.ar');
  static bool? _cached;

  static Future<bool> available() async {
    if (_cached != null) return _cached!;
    if (Platform.isIOS) return _cached = true;
    if (!Platform.isAndroid) return _cached = false;
    try {
      return _cached = (await _channel.invokeMethod<bool>('supported')) ?? false;
    } on PlatformException {
      return _cached = false;
    } on MissingPluginException {
      return _cached = false;
    }
  }
}
