import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'store_channel.dart';

/// Where release builds report. Empty, as in debug, web and test builds,
/// turns the whole feature off.
const _statsEndpoint = kReleaseMode && !kIsWeb
    ? 'https://farly-stats.getfarly.workers.dev/v1/report'
    : '';

/// Anonymous counts and timings, sent at most once a day after the first-open
/// notice, unless the user turns it off there or in the sidebar. A report carries no identifier. Names are fixed labels:
/// never pass a TV name, address or anything the user typed. The server drops
/// names it does not know, so add new ones to server/src/stats.mjs too.
class AppStats {
  AppStats({this.endpoint = _statsEndpoint, http.Client? client})
    : _client = client ?? http.Client();

  static const _key = 'farly.stats';
  // Kept apart from the totals, so damaged totals can never undo an opt-out.
  static const _offKey = 'farly.statsOff';
  static const _maxSamples = 50;

  @visibleForTesting
  String endpoint;
  final http.Client _client;

  bool get sharing => _sharing;
  var _sharing = true;

  // Whether the user answered the notice or used the switch.
  var _chosen = false;
  bool get needsNotice => available && _loaded && !_chosen;

  /// Completes once the saved choice is read; never, if nothing loads it.
  Future<void> get ready => _loaded ? Future.value() : _ready.future;
  final _ready = Completer<void>();

  bool get available => endpoint.isNotEmpty;

  final _counts = <String, int>{};
  final _timings = <String, List<int>>{};
  String? _lastSent;
  var _loaded = false;
  var _sending = false;
  var _optOuts = 0;

  // Until the saved choice is read, keep counting; load() drops it if off.
  bool get _recording => !_loaded || _sharing;

  void count(String name, [int by = 1]) {
    if (_recording && by > 0) _counts[name] = (_counts[name] ?? 0) + by;
  }

  void time(String name, Duration elapsed) {
    if (_recording) _addSamples(name, [elapsed.inMilliseconds]);
  }

  void _addSamples(String name, List<int> samples, {bool older = false}) {
    final now = _timings[name] ?? const <int>[];
    final all = older ? [...samples, ...now] : [...now, ...samples];
    _timings[name] = all.length > _maxSamples
        ? all.sublist(all.length - _maxSamples)
        : all;
  }

  /// Puts back totals that are older than what is in memory.
  void _restore(Map<String, int> counts, Map<String, List<int>> timings) {
    counts.forEach(count);
    timings.forEach((name, samples) => _addSamples(name, samples, older: true));
  }

  /// Hooks app start, frames and uncaught errors. Call once, before runApp.
  void start() {
    final sinceMain = Stopwatch()..start();
    final binding = WidgetsBinding.instance;
    count('App starts');
    unawaited(load().then((_) => send()));
    unawaited(
      binding.waitUntilFirstFrameRasterized.then(
        (_) => time('App start', sinceMain.elapsed),
      ),
    );
    binding.addTimingsCallback((frames) {
      const budget = Duration(microseconds: 16667);
      count('Frames', frames.length);
      count(
        'Slow frames',
        frames
            .where((f) => f.buildDuration > budget || f.rasterDuration > budget)
            .length,
      );
    });
    // Only the error's type: its message could hold an address or typed text.
    final flutterError = FlutterError.onError;
    FlutterError.onError = (details) {
      count('Error ${details.exception.runtimeType}');
      flutterError?.call(details);
    };
    binding.platformDispatcher.onError = (error, _) {
      count('Error ${error.runtimeType}');
      return false; // still reported the usual way
    };
    // Written only when the app leaves the screen, never during a key press.
    AppLifecycleListener(
      onHide: () => unawaited(save()),
      onShow: () => unawaited(send()),
    );
  }

  /// Adds the saved totals to whatever was counted while they were loading.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final off = prefs.getBool(_offKey);
      _chosen = off != null;
      _sharing = off != true;
      final raw = prefs.getString(_key);
      if (raw != null) {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        _lastSent = json['lastSent'] as String?;
        _restore(Map<String, int>.from(json['counts'] as Map), {
          for (final e in (json['timings'] as Map<String, dynamic>).entries)
            e.key: List<int>.from(e.value as List),
        });
      }
    } catch (_) {} // unreadable totals: start over
    _loaded = true;
    if (!_sharing) _clear();
    if (!_ready.isCompleted) _ready.complete();
  }

  Future<void> save() async {
    if (!_loaded) return; // would overwrite totals not read yet
    try {
      await (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode({
          'lastSent': _lastSent,
          'counts': _counts,
          'timings': _timings,
        }),
      );
    } catch (_) {} // stats are never worth surfacing an error
  }

  Future<void> setSharing(bool value) async {
    _sharing = value;
    _chosen = true;
    if (!value) {
      _optOuts++;
      _clear();
    }
    try {
      await (await SharedPreferences.getInstance()).setBool(_offKey, !value);
    } catch (_) {} // still off until the app closes
    await save();
    await send();
  }

  void _clear() {
    _counts.clear();
    _timings.clear();
  }

  /// Sends the totals since the last report, once per UTC day.
  Future<void> send() async {
    final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    if (!available ||
        !_loaded ||
        _sending ||
        !_chosen ||
        !_sharing ||
        _lastSent == today) {
      return;
    }
    _sending = true;
    final counts = {..._counts};
    final timings = {..._timings};
    _clear();
    final optOuts = _optOuts;
    var sent = false;
    try {
      final response = await _client
          .post(
            Uri.parse(endpoint),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({
              'platform': defaultTargetPlatform.name,
              'version': await StoreChannel.appVersion(),
              'first': _lastSent == null,
              'counts': counts,
              'timings': timings,
            }),
          )
          .timeout(const Duration(seconds: 10));
      sent = response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {} // offline: the totals go back and wait for the next try
    if (sent) {
      _lastSent = today;
    } else if (optOuts == _optOuts) {
      // Not after an opt-out, which promised to delete these.
      _restore(counts, timings);
    }
    _sending = false;
    await save();
  }
}

final appStats = AppStats();
