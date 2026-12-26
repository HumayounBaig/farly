import 'dart:async';

import 'package:flutter/material.dart';

import '../state/app_stats.dart';
import '../state/holidays.dart';
import '../theme/farly_colors.dart';
import '../widgets/adaptive_dialog.dart';
import '../widgets/farly_list.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  /// False when every setting is hidden, as in debug builds outside December.
  static bool get hasSettings => appStats.available || holidays.christmas.value;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  var _festive = false;

  @override
  void initState() {
    super.initState();
    unawaited(
      holidays.festive().then((on) {
        if (mounted) setState(() => _festive = on);
      }),
    );
  }

  Future<void> _setStats(bool on) async {
    if (!on && !await _confirmStatsOff()) return;
    final saved = appStats.setSharing(on);
    if (mounted) setState(() {});
    await saved;
  }

  Future<bool> _confirmStatsOff() async {
    final off = await showAdaptiveDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: const Text('Leaving us on mute?'),
        content: const Text(
          'Anonymous stats are how Farly spots slow screens and TVs that won’t connect. Without them, we’re channel surfing in the dark. They never say who you are or what you type.',
        ),
        actions: [
          adaptiveDialogAction(
            context,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Turn off'),
          ),
          adaptiveDialogAction(
            context,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay tuned'),
          ),
        ],
      ),
    );
    return off ?? false;
  }

  void _setFestive(bool on) {
    setState(() => _festive = on);
    unawaited(holidays.setFestive(on));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Settings'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            FarlyListGroup(
              children: [
                if (appStats.available)
                  FarlyListRow(
                    leading: const Icon(
                      Icons.insights_rounded,
                      color: FarlyColors.mist,
                    ),
                    title: 'Share anonymous stats',
                    trailing: Switch(
                      value: appStats.sharing,
                      onChanged: _setStats,
                    ),
                    onTap: () => _setStats(!appStats.sharing),
                  ),
                if (holidays.christmas.value)
                  FarlyListRow(
                    leading: const Icon(
                      Icons.ac_unit_rounded,
                      color: FarlyColors.mist,
                    ),
                    title: 'Holiday cheer',
                    detail: 'Santa icon, New Year wish',
                    trailing: Switch(value: _festive, onChanged: _setFestive),
                    onTap: () => _setFestive(!_festive),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
