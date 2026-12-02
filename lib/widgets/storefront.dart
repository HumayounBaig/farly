import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Apple allows outside payment links for tips only in the US storefront, so
/// the "Buy me a coffee" link shows only there (never on Android or web).
Future<bool> showCoffeeLink() async {
  if (kIsWeb) return false;
  final channel = switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'app.getfarly.farly/background',
    TargetPlatform.macOS => 'app.getfarly.farly/menu',
    _ => null,
  };
  if (channel == null) return false;
  try {
    return await MethodChannel(channel).invokeMethod<String>('storefront') ==
        'USA';
  } catch (_) {
    return false;
  }
}
