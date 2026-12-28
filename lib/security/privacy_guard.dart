import 'package:flutter/services.dart';

/// Controls OS-level screenshot / app-switcher protection (`FLAG_SECURE` on
/// Android) for sensitive screens such as App Lock and the Safe folder.
/// Ordinary screens keep normal screenshot behaviour enabled.
class PrivacyGuard {
  PrivacyGuard._();

  static const _channel = MethodChannel('com.scanfam.privacy');
  static bool _enabled = false;

  static bool get isSecureEnabled => _enabled;

  static Future<void> setSecureScreen(bool enabled) async {
    if (_enabled == enabled) return;
    _enabled = enabled;
    try {
      await _channel.invokeMethod<void>('setSecureScreen', {'enabled': enabled});
    } on MissingPluginException {
      // Unsupported platform (e.g., iOS or unit tests).
    } on PlatformException {
      // Non-fatal: do not interrupt user flow.
    }
  }
}
