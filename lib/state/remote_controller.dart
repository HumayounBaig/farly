import 'dart:async';

import 'package:flutter/foundation.dart';

import '../control/remote_session.dart';
import '../control/session_factory.dart';
import '../discovery/network_context.dart';
import '../models/farly_device.dart';
import '../models/remote_action.dart';
import 'app_stats.dart';
import 'feedback_log.dart';
import 'store_channel.dart';

typedef SessionBuilder = RemoteSession Function(
  FarlyDevice device,
  CredentialSink onCredentials,
);

/// Finds the same TV again after its address changed (band or AP hop).
typedef DeviceRelocator = Future<FarlyDevice?> Function(FarlyDevice device);

class RemoteController extends ChangeNotifier {
  RemoteController({
    required FarlyDevice device,
    required CredentialSink onCredentials,
    SessionBuilder? sessions,
    this.relocate,
    this.answers = hostAnswers,
  }) : _device = device,
       _onCredentials = onCredentials {
    // The session reports new pairing tokens here; keep our copy in step so a
    // later save or rebind does not write the TV back without its token.
    session = (sessions ?? buildSession)(device, (updated) {
      _device = updated;
      onCredentials(updated);
    });
    feedbackLog.brands.add(device.brand.label);
  }

  late final RemoteSession session;
  final CredentialSink _onCredentials;
  final DeviceRelocator? relocate;
  final Future<bool> Function(String host, int port) answers;

  FarlyDevice _device;
  FarlyDevice get device => _device;

  SessionPhase phase = SessionPhase.connecting;
  String? detail;
  StreamSubscription<SessionUpdate>? _subscription;
  var _opening = false;
  var _recoveryUsed = false;
  var _wasReady = false;
  // True while a resume reopen runs: keeps the pad up instead of "Connecting".
  var _quiet = false;
  Future<void>? _refreshing;
  var _pictureIsOff = false;

  /// True after a direct Picture off (LG) until it is undone or we reconnect.
  bool get pictureIsOff => _pictureIsOff;

  // The preview pad answers instantly and would skew every number.
  bool get _counted => _device.brand != DeviceBrand.preview;

  Future<void> connect() async {
    final watch = Stopwatch()..start();
    var askedUser = false;
    _subscription = session.updates.listen((update) {
      if (_quiet && update.phase == SessionPhase.connecting) return;
      phase = update.phase;
      detail = update.detail;
      feedbackLog.add(
        '${_device.brand.label} ${update.phase.name}'
        '${update.detail == null ? '' : ': ${update.detail}'}',
      );
      // Pairing waits on a person, so its time says nothing about speed.
      askedUser |=
          update.phase == SessionPhase.pairing ||
          update.phase == SessionPhase.waitingForTv;
      if (update.phase == SessionPhase.ready) {
        if (!_wasReady && _counted) {
          unawaited(StoreChannel.noteConnection());
          final brand = _device.brand.label;
          appStats.count('Connected, $brand');
          if (!askedUser) appStats.time('Connect, $brand', watch.elapsed);
        }
        _wasReady = true;
        // Keep _pictureIsOff: the panel stays off across a reconnect.
        _recoveryUsed = false;
      }
      _notify();
      if (!_opening &&
          _wasReady &&
          !_recoveryUsed &&
          update.phase == SessionPhase.failed &&
          !_disposed) {
        unawaited(_recoverAfterDrop());
      }
    });
    await _openAcrossHosts(allowRelocate: true);
    if (_counted && !_wasReady && phase == SessionPhase.failed) {
      unawaited(_countFailure('Connect failed, ${_device.brand.label}'));
    }
  }

  /// After the app was backgrounded, reopen a socket-based session now: iOS
  /// suspends the app and the TV socket dies silently while [phase] stays
  /// ready. Tries the saved host first; the rescan only runs if that fails.
  /// HTTP sessions (Roku) have no socket to lose and are left alone.
  Future<void> refreshAfterBackground() {
    if (_disposed ||
        _opening ||
        !session.canRetry ||
        (phase != SessionPhase.ready && phase != SessionPhase.limited)) {
      return _refreshing ?? Future<void>.value();
    }
    _quiet = true;
    return _refreshing = _openAcrossHosts(allowRelocate: true)
        .catchError((Object _) {})
        .whenComplete(() {
          _quiet = false;
          _refreshing = null;
        });
  }

  Future<void> _recoverAfterDrop() async {
    if (_disposed || _recoveryUsed || _opening) return;
    _recoveryUsed = true;
    detail = 'Connection dropped. Finding this TV again…';
    _notify();
    await _openAcrossHosts(allowRelocate: true);
    if (!_counted) return;
    if (_usable(phase)) {
      appStats.count('Connection dropped');
    } else {
      unawaited(_countFailure('Connection dropped'));
    }
  }

  /// A TV that is switched off is not a fault, so it gets its own count.
  Future<void> _countFailure(String name) async {
    final host = _device.host;
    final off =
        host != null &&
        !await answers(host, _device.port ?? _device.brand.defaultPort ?? 80);
    appStats.count(off ? 'TV off or away' : name);
  }

  Future<void> _openAcrossHosts({required bool allowRelocate}) async {
    if (_opening) return;
    _opening = true;
    try {
      final tried = <String>{};
      final candidates = _device.candidateHosts;
      if (candidates.isEmpty) {
        // Preview and other host-less sessions still need a single open.
        phase = SessionPhase.connecting;
        detail ??= 'Connecting';
        _notify();
        try {
          await session.open();
        } catch (_) {
          phase = SessionPhase.failed;
          detail = 'Could not open a connection.';
          _notify();
        }
        return;
      }
      for (var i = 0; i < candidates.length; i++) {
        if (_disposed) return;
        final host = candidates[i];
        if (!tried.add(host)) continue;
        if (i > 0) {
          detail = 'Trying another address for this TV…';
          _notify();
        }
        await _bindAndOpen(host);
        if (_usable(phase)) {
          _onCredentials(_device);
          return;
        }
      }

      if (!allowRelocate || relocate == null || _disposed) return;
      detail = 'Looking for this TV on your Wi-Fi…';
      _notify();
      final found = await relocate!(_device);
      if (_disposed || found?.host == null) return;
      if (tried.contains(found!.host)) return;
      await _bindAndOpen(found.host!);
      if (_usable(phase)) {
        // Build on _device: [found] predates any token issued during this open.
        _device = _device.copyWith(
          host: found.host,
          hosts: mergeHostHistory(
            primary: found.host,
            newer: found.candidateHosts,
            older: tried.toList(),
          ),
        );
        session.rebind(_device);
        _onCredentials(_device);
      }
    } finally {
      _opening = false;
    }
  }

  Future<void> _bindAndOpen(String host) async {
    // Keep [id] stable across hops so updateDevice replaces the saved row
    // instead of appending a second paired copy when the TV has no uid.
    final next = _device.copyWith(
      host: host,
      hosts: mergeHostHistory(primary: host, newer: _device.candidateHosts),
    );
    _device = next;
    session.rebind(next);
    if (!_quiet) {
      phase = SessionPhase.connecting;
      detail ??= 'Connecting';
      _notify();
    }
    try {
      // retry() closes the stale socket first; open() alone would leak it.
      await (_quiet ? session.retry() : session.open());
    } catch (_) {
      phase = SessionPhase.failed;
      detail = 'Could not open a connection.';
      _notify();
    }
  }

  static bool _usable(SessionPhase phase) {
    return phase == SessionPhase.ready ||
        phase == SessionPhase.pairing ||
        phase == SessionPhase.waitingForTv ||
        phase == SessionPhase.limited;
  }

  /// TV menu levels the user opened and has not backed out of: Menu pushes,
  /// Back pops, Home or opening an app clears. Moving and selecting inside the
  /// menu leaves it alone.
  int _menuDepth = 0;

  /// On leaving the pad, backs out of any TV menu still open; does nothing
  /// otherwise, so a playing video is left alone.
  Future<void> sendAutoBack() async {
    // shortcut: capped at 5 so a confused count can't spam Back.
    for (var i = 0; i < 5 && _menuDepth > 0 && !_disposed; i++) {
      await send(RemoteAction.back);
    }
    if (!_disposed) _menuDepth = 0;
  }

  Future<void> send(RemoteAction action) async {
    if (_disposed) return;
    // Any other key ends a timeline jump, so its presses never land in a menu.
    if (_seeking != null && action != _seeking) cancelKeys();
    final watch = Stopwatch()..start(); // includes any reconnect wait
    // A press during a resume reopen waits (briefly), then goes out.
    await _refreshing?.timeout(const Duration(seconds: 5), onTimeout: () {});
    if (_disposed) return;
    // A TV that slept (voice command, timer) drops its socket; one quick
    // reconnect to the saved address beats refusing the press. No rescan: a
    // sleeping TV does not answer one, and Try again still does that.
    if (phase == SessionPhase.failed && !_opening && session.canRetry) {
      _recoveryUsed = true; // a failed press must not also start a rescan
      await _openAcrossHosts(allowRelocate: false);
      if (_disposed) return;
    }
    if (!_readyForKeys(
      pairingMessage: 'Enter the code shown on the TV first.',
    )) {
      return;
    }
    _menuDepth = switch (action) {
      RemoteAction.menu => _menuDepth + 1,
      RemoteAction.back => _menuDepth > 0 ? _menuDepth - 1 : 0,
      RemoteAction.home => 0,
      _ => _menuDepth,
    };
    final result = await session.send(action);
    if (_counted) {
      appStats.count(result.ok ? 'Keys sent' : 'Keys failed');
      if (result.ok) appStats.time('Key press', watch.elapsed);
    }
    _logFailure('send ${action.name}', result);
    if (result.detail != null) {
      detail = result.detail;
      _notify();
    }
  }

  var _pictureBusy = false;

  /// Toggles the TV picture (direct TVs) or opens its options menu (Roku TVs).
  Future<void> togglePictureOff() async {
    if (_disposed ||
        session.pictureOffSupport == PictureOffSupport.none ||
        !_readyForKeys(
          pairingMessage: 'Enter the code shown on the TV first.',
        )) {
      return;
    }
    if (_pictureBusy) return; // a second tap would send the same state again
    final direct = session.pictureOffSupport == PictureOffSupport.direct;
    final off = direct ? !_pictureIsOff : true;
    _pictureBusy = true;
    final CommandResult result;
    try {
      result = await session.setPictureOff(off: off);
    } finally {
      _pictureBusy = false;
    }
    _logFailure('picture off', result);
    if (result.ok && direct) _pictureIsOff = off;
    if (result.detail != null) detail = result.detail;
    _notify();
  }

  /// Tries an alternate Menu key without saving it yet.
  Future<void> sendMenuProbe(String commandId) async {
    if (!_readyForKeys(
      pairingMessage: 'Enter the code shown on the TV first.',
    )) {
      return;
    }
    _menuDepth += 1;
    final result = await session.sendMenuProbe(commandId);
    _logFailure('menu probe', result);
    if (result.detail != null) {
      detail = result.detail;
      _notify();
    }
  }

  /// Remembers which Menu key this TV should use.
  void setMenuCommand(String commandId) {
    _device = _device.copyWith(menuCommand: commandId);
    session.rebind(_device);
    _onCredentials(_device);
    detail = 'Menu key saved for this TV.';
    _notify();
  }

  bool _readyForKeys({required String pairingMessage}) {
    if (phase == SessionPhase.connecting || phase == SessionPhase.failed) {
      if (phase == SessionPhase.connecting) detail = 'Still connecting.';
      _notify();
      return false;
    }
    if (phase == SessionPhase.pairing) {
      detail = pairingMessage;
      _notify();
      return false;
    }
    return true;
  }

  bool submitting = false;

  /// Returns true once the TV accepted the code.
  Future<bool> submitCode(String code) async {
    if (submitting) return false;
    submitting = true;
    _notify();
    try {
      final result = await session.submitCode(code);
      if (result.detail != null) detail = result.detail;
      return result.ok;
    } finally {
      submitting = false;
      _notify();
    }
  }

  Future<void> retry() async {
    _recoveryUsed = false;
    await _openAcrossHosts(allowRelocate: true);
  }

  bool get canPairAgain => session.canPairAgain;

  /// Wipes the saved pairing and asks the TV for a fresh code.
  Future<void> pairAgain() async {
    if (!session.canPairAgain || _opening) return;
    _recoveryUsed = false;
    _opening = true;
    try {
      _device = _device.copyWith(clearToken: true, clearClientKey: true);
      session.rebind(_device);
      await session.pairAgain();
    } finally {
      _opening = false;
    }
  }

  Future<void> launch(AppShortcut shortcut) async {
    if (phase != SessionPhase.ready && phase != SessionPhase.limited) {
      detail = phase == SessionPhase.pairing
          ? 'Enter the code shown on the TV first.'
          : 'The TV is not connected.';
      _notify();
      return;
    }
    _menuDepth = 0; // an opened app, not a menu, is on screen
    final result = await session.launch(shortcut);
    if (_counted) appStats.count('Apps opened');
    _logFailure('launch app', result);
    if (result.detail != null) {
      detail = result.detail;
      _notify();
    }
  }

  bool get supportsYoutubeSearch => session.supportsYoutubeSearch;
  bool get youtubeInFront => session.youtubeInFront;

  /// Opens YouTube's results for [query] (user content, never logged).
  Future<bool> searchYoutube(String query) async {
    textDetail = null;
    if (_disposed || !session.supportsYoutubeSearch) return false;
    if (!_readyForKeys(
      pairingMessage: 'Enter the code shown on the TV first.',
    )) {
      textDetail = detail;
      return false;
    }
    _menuDepth = 0; // an opened app, not a menu, is on screen
    final result = await session.searchYoutube(query);
    textDetail = result.detail;
    if (!result.ok) feedbackLog.add('youtube search failed');
    return result.ok;
  }

  var _keyRun = 0;

  /// Presses [keys] in order on the text queue, ~[spacing] apart, for grid
  /// keyboards that ignore typed text. Returns false if it could not finish.
  Future<bool> sendKeysInOrder(
    List<RemoteAction> keys, {
    Duration spacing = const Duration(milliseconds: 120),
  }) async {
    textDetail = null;
    if (_disposed) return false;
    if (!_readyForKeys(
      pairingMessage: 'Enter the code shown on the TV first.',
    )) {
      textDetail = detail;
      return false;
    }
    final run = _keyRun;
    var finished = false;
    await _inOrder(() async {
      for (final key in keys) {
        if (_disposed || run != _keyRun) return const CommandResult(false);
        await send(key);
        await Future<void>.delayed(spacing);
      }
      finished = true;
      return const CommandResult(true);
    });
    return finished;
  }

  Future<({Duration position, Duration duration})?> playback() async {
    if (_disposed || phase != SessionPhase.ready) return null;
    return session.playback();
  }

  /// Presses [dir] [count] times, ~120ms apart, until done, disposed or [cancelKeys].
  Future<void> sendSeekPresses(RemoteAction dir, int count) async {
    final run = ++_keyRun; // a new jump replaces one still running
    _seeking = dir;
    for (var i = 0; i < count; i++) {
      if (_disposed || run != _keyRun) return;
      await send(dir);
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    if (run == _keyRun) _seeking = null;
  }

  RemoteAction? _seeking;

  /// Stops a [sendKeysInOrder] run after the key being sent.
  void cancelKeys() {
    _keyRun++;
    _seeking = null;
  }

  /// True only when the TV confirmed the text landed.
  /// Why the last typed text did not land; shown in the keyboard sheet only,
  /// not the pad's status bar, so the pad does not shift while swiping.
  String? textDetail;

  Future<bool> sendText(String text) async {
    textDetail = null;
    if (!_readyForText) {
      textDetail = detail;
      return false;
    }
    final result = await _inOrder(() => session.sendText(text));
    if (_counted) appStats.count('Text typed');
    textDetail = result.detail;
    // Only the text-free Android TV diagnostic; other details may echo the text.
    if (result.unconfirmed) {
      feedbackLog.add('typing unconfirmed: ${result.detail}');
    }
    return result.ok && !result.unconfirmed;
  }

  Future<void> textBackspace() async {
    if (!_readyForText) return;
    final result = await _inOrder(() => session.textBackspace());
    if (result.detail != null) {
      detail = result.detail;
      _notify();
    }
  }

  Future<void> textEnter() async {
    if (!_readyForText) return;
    final result = await _inOrder(() => session.textEnter());
    if (result.detail != null) {
      detail = result.detail;
      _notify();
    }
  }

  /// Text edits run one at a time, in order: an overlapping send could make a
  /// TV apply the same text twice or build on a stale field value.
  Future<void> _textQueue = Future<void>.value();

  Future<CommandResult> _inOrder(Future<CommandResult> Function() edit) {
    final run = _textQueue.then((_) => edit());
    _textQueue = run.then((_) {}, onError: (_) {});
    return run;
  }

  bool get _readyForText {
    if (phase != SessionPhase.ready && phase != SessionPhase.limited) {
      detail = phase == SessionPhase.pairing
          ? 'Enter the code shown on the TV first.'
          : 'The TV is not connected.';
      _notify();
      return false;
    }
    if (!session.supportsText) {
      detail = 'This TV cannot take typed text yet.';
      _notify();
      return false;
    }
    return true;
  }

  /// Typed text never reaches the log, so text commands are not logged here.
  void _logFailure(String what, CommandResult result) {
    if (!result.ok) {
      feedbackLog.add('$what failed: ${result.detail ?? 'no detail'}');
    }
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    session.close();
    super.dispose();
  }
}
