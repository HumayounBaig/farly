import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/remote_action.dart';
import '../theme/farly_colors.dart';
import 'farly_press.dart';

/// Picks a point in the video and sends the Left/Right presses to get there.
Future<void> showSeekTimelineSheet({
  required BuildContext context,
  required Future<({Duration position, Duration duration})?> Function()
  playback,
  required Future<void> Function(RemoteAction dir, int presses) onSeek,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) =>
        _SeekTimelineSheet(playback: playback, onSeek: onSeek),
  );
}

class _SeekTimelineSheet extends StatefulWidget {
  const _SeekTimelineSheet({required this.playback, required this.onSeek});

  final Future<({Duration position, Duration duration})?> Function() playback;
  final Future<void> Function(RemoteAction dir, int presses) onSeek;

  @override
  State<_SeekTimelineSheet> createState() => _SeekTimelineSheetState();
}

class _SeekTimelineSheetState extends State<_SeekTimelineSheet> {
  static const _prefKey = 'seek_step_seconds';
  static const _steps = [5, 10, 15, 30];
  static const _relativeMax = 1800.0; // +/- 30:00

  var _step = 10;
  var _loading = true;
  ({Duration position, Duration duration})? _info;
  double _value = 0; // seconds: target (known length) or offset (relative)

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getInt(_prefKey);
      if (saved != null && _steps.contains(saved)) _step = saved;
    } catch (_) {}
    final info = await widget.playback();
    if (!mounted) return;
    setState(() {
      _info = info;
      _value = info == null ? 0 : info.position.inSeconds.toDouble();
      _loading = false;
    });
  }

  Future<void> _setStep(int seconds) async {
    setState(() => _step = seconds);
    try {
      await (await SharedPreferences.getInstance()).setInt(_prefKey, seconds);
    } catch (_) {}
  }

  int get _deltaSeconds => _info == null
      ? _value.round()
      : _value.round() - _info!.position.inSeconds;

  int get _presses => (_deltaSeconds.abs() / _step).round();

  static String _clock(int seconds) {
    final s = seconds.abs();
    final h = s ~/ 3600;
    final ss = (s % 60).toString().padLeft(2, '0');
    return h > 0
        ? '$h:${((s % 3600) ~/ 60).toString().padLeft(2, '0')}:$ss'
        : '${s ~/ 60}:$ss';
  }

  Future<void> _jump() async {
    final presses = _presses;
    if (presses == 0) return;
    final dir = _deltaSeconds > 0 ? RemoteAction.right : RemoteAction.left;
    Navigator.of(context).pop();
    await widget.onSeek(dir, presses);
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final text = Theme.of(context).textTheme;
    final label = info == null
        ? '${_deltaSeconds < 0 ? '-' : '+'}${_clock(_deltaSeconds)}'
        : 'Now ${_clock(info.position.inSeconds)}  →  ${_clock(_value.round())} of ${_clock(info.duration.inSeconds)}';
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF243731), FarlyColors.night],
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        border: Border(top: BorderSide(color: FarlyColors.edge)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: FarlyColors.mist.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('Jump to a point', style: text.titleLarge),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              Semantics(
                label: 'Jump target',
                child: Text(label, style: text.titleMedium),
              ),
              Slider(
                value: _value,
                min: info == null ? -_relativeMax : 0,
                max: info == null
                    ? _relativeMax
                    : info.duration.inSeconds.toDouble(),
                activeColor: FarlyColors.horizon,
                onChanged: (v) => setState(() => _value = v),
              ),
              Text('≈ $_presses presses', style: text.bodySmall),
              if (info == null) ...[
                const SizedBox(height: 4),
                Text(
                  'Your TV doesn’t report where the video is, so this jumps from the current point.',
                  style: text.bodySmall,
                ),
              ],
              const SizedBox(height: 14),
              Text('Each press skips', style: text.bodySmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final s in _steps)
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: 44,
                        minWidth: 44,
                      ),
                      child: ChoiceChip(
                        label: Text('${s}s'),
                        selected: _step == s,
                        onSelected: (_) => _setStep(s),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              FarlyPress(
                label: 'Jump',
                filled: true,
                expand: true,
                onPressed: _presses == 0 ? null : _jump,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
