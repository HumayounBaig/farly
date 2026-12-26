import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Native App Store bits: TestFlight detection and the in-app store sheet.
class StoreChannel {
  static const _channel = MethodChannel('app.getfarly.farly/store');
  static const _storeUrl = 'https://apps.apple.com/app/id6820529147';

  static bool get _ios =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Raw sandbox receipt: TestFlight, but also App Review builds.
  static Future<bool> isSandboxInstall() async {
    if (!_ios) return false;
    try {
      return await _channel.invokeMethod<bool>('isTestFlight') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// The installed version, or null where the platform does not report one.
  static Future<String?> appVersion() async {
    try {
      return await _channel.invokeMethod<String>('appVersion');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// True when [a] is older than or equal to [b], comparing dotted numbers.
  @visibleForTesting
  static bool versionAtMost(String a, String b) {
    final x = a.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final y = b.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    for (var i = 0; i < x.length || i < y.length; i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d < 0;
    }
    return true;
  }

  /// A beta tester: sandbox receipt on a build no newer than the live one.
  /// App Review runs a newer build, so reviewers never see the beta bar.
  /// Any failure hides it.
  static Future<bool> isTestFlight() async {
    if (!await isSandboxInstall()) return false;
    try {
      final installed = await appVersion();
      final res = await http
          .get(Uri.parse('https://itunes.apple.com/lookup?id=6820529147'))
          .timeout(const Duration(seconds: 5));
      final live =
          (jsonDecode(res.body) as Map)['results'][0]['version'] as String;
      return installed != null && versionAtMost(installed, live);
    } catch (_) {
      return false;
    }
  }

  /// Counts a successful TV connection; asks for a review on the 3rd, once per
  /// app version. No-op off iOS and on sandbox installs.
  static Future<void> noteConnection() async {
    if (!_ios) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final count = (prefs.getInt('connections') ?? 0) + 1;
      await prefs.setInt('connections', count);
      if (count != 3 || await isSandboxInstall()) return;
      final version = await appVersion();
      final key = 'reviewAsked-$version';
      if (prefs.getBool(key) ?? false) return;
      await prefs.setBool(key, true);
      await _channel.invokeMethod<void>('requestReview');
    } catch (_) {} // a review prompt is never worth surfacing an error
  }

  /// Swaps the app icon. False when the phone refused or cannot.
  static Future<bool> setChristmasIcon(bool on) async {
    try {
      await _channel.invokeMethod<void>('setChristmasIcon', on);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Asks to notify, then schedules a wish for the first minute of [year].
  /// Null cancels it.
  static Future<void> wishNewYear(int? year) async {
    try {
      await _channel.invokeMethod<void>('wishNewYear', year);
    } catch (_) {} // no wish, no harm
  }

  static Future<void> openStorePage() async {
    try {
      await _channel.invokeMethod<void>('openStorePage');
    } catch (_) {
      try {
        await launchUrl(
          Uri.parse(_storeUrl),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {} // nothing left to try
    }
  }

  /// Native share sheet (iOS, Android). False when unavailable, so the caller
  /// can fall back to copying.
  static Future<bool> share(String text) async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.iOS &&
            defaultTargetPlatform != TargetPlatform.android)) {
      return false;
    }
    try {
      await _channel.invokeMethod<void>('share', text);
      return true;
    } catch (_) {
      return false;
    }
  }
}
