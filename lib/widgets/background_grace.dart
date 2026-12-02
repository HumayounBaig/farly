import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Asks iOS for its short background grace period (about 30 s, then iOS
/// suspends us anyway) so a quick app switch keeps the TV socket open.
class BackgroundGrace {
  static const _channel = MethodChannel('app.getfarly.farly/background');

  static Future<void> begin() => _call('begin');

  static Future<void> end() => _call('end');

  static Future<void> _call(String method) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await _channel.invokeMethod<void>(method);
    } catch (_) {}
  }
}
