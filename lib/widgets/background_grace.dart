import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// iOS gives the app a short background grace period (about 30 s, started in
/// AppDelegate) so a quick app switch keeps the TV socket open.
class BackgroundGrace {
  static const _channel = MethodChannel('app.getfarly.farly/background');

  /// Only iOS suspends us right away; elsewhere there is no grace.
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Whether iOS ended the grace (and likely suspended us) while we were away.
  static Future<bool> takeExpired() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('takeExpired') ?? false;
    } catch (_) {
      return true; // unknown: assume the socket may be dead
    }
  }
}
