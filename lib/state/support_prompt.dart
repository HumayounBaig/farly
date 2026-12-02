import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// The one-time "Enjoying Farly?" check-in. Tests inject [shown], [markShown]
/// and [delay] so nothing touches preferences or waits.
class SupportPrompt {
  SupportPrompt({
    Future<bool> Function()? shown,
    Future<void> Function()? markShown,
    Duration? delay,
  }) : _shown = shown ?? _readShown,
       _markShown = markShown ?? _writeShown,
       delay = delay ?? Duration(milliseconds: 1500 + Random().nextInt(2000));

  static const _key = 'farly.supportPromptShown';

  final Future<bool> Function() _shown;
  final Future<void> Function() _markShown;

  /// Pause after coming home, so the sheet doesn't feel scripted.
  final Duration delay;

  static Future<bool> _readShown() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  static Future<void> _writeShown() async =>
      (await SharedPreferences.getInstance()).setBool(_key, true);

  /// True once ever: claims the prompt so it is never offered again.
  Future<bool> claim() async {
    if (await _shown()) return false;
    await _markShown();
    return true;
  }
}
