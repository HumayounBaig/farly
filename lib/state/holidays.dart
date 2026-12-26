import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store_channel.dart';

/// Christmas dress-up through December and one greeting on New Year's Day.
/// Does nothing until [start], so the Mac, web and tests stay plain.
class Holidays with WidgetsBindingObserver {
  static const _festiveKey = 'farly.festive';
  static const _askedKey = 'farly.festiveAsked';
  static const _greetedKey = 'farly.newYearGreeted';

  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  final christmas = ValueNotifier(false);

  /// The year to greet, while the sparkles are up.
  final newYear = ValueNotifier<int?>(null);

  Timer? _midnight;
  var _busy = false;

  /// Call before runApp: going first lets [didPopRoute] close the sparkles.
  void start() {
    WidgetsBinding.instance.addObserver(this);
    unawaited(refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  @override
  Future<bool> didPopRoute() async {
    if (newYear.value == null) return false;
    newYear.value = null;
    return true;
  }

  Future<void> refresh() async {
    final now = clock();
    christmas.value = now.month == DateTime.december;
    _midnight?.cancel();
    if (now.month == DateTime.december && now.day == 31) {
      // For a remote still in hand at midnight.
      _midnight = Timer(DateTime(now.year + 1).difference(now), refresh);
    }
    if (_busy) return;
    _busy = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (now.month == DateTime.january &&
          now.day == 1 &&
          prefs.getInt(_greetedKey) != now.year) {
        await prefs.setInt(_greetedKey, now.year);
        newYear.value = now.year;
      }
      // Left on if the phone refuses, so the next open tries again.
      if (!christmas.value &&
          (prefs.getBool(_festiveKey) ?? false) &&
          await StoreChannel.setChristmasIcon(false)) {
        await prefs.setBool(_festiveKey, false);
      }
    } catch (_) {} // decoration is never worth surfacing an error
    _busy = false;
  }

  /// Whether the user opted in to the icon and the New Year wish.
  Future<bool> festive() async =>
      (await SharedPreferences.getInstance()).getBool(_festiveKey) ?? false;

  Future<void> setFestive(bool on) async {
    await (await SharedPreferences.getInstance()).setBool(_festiveKey, on);
    // The wish first: its permission prompt should not sit under the icon's.
    await StoreChannel.wishNewYear(on ? clock().year + 1 : null);
    await StoreChannel.setChristmasIcon(on);
  }

  /// True once each December.
  Future<bool> claimOffer() async {
    if (!christmas.value) return false;
    final prefs = await SharedPreferences.getInstance();
    final year = clock().year;
    if (prefs.getInt(_askedKey) == year ||
        (prefs.getBool(_festiveKey) ?? false)) {
      return false;
    }
    await prefs.setInt(_askedKey, year);
    return true;
  }
}

final holidays = Holidays();
