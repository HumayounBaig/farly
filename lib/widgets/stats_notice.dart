import 'package:flutter/material.dart';

import '../state/app_stats.dart';
import '../theme/farly_colors.dart';
import 'farly_press.dart';

/// First-open notice about anonymous stats; nothing is sent before a choice.
/// Returns false when it was not due, or another page or sheet is in front.
/// Leaving with the system back button is no choice: it returns next time.
Future<bool> maybeShowStatsNotice(BuildContext context) async {
  final route = ModalRoute.of(context);
  if (!appStats.needsNotice || route == null || !route.isCurrent) return false;
  final share = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: FarlyColors.night,
    isDismissible: false,
    enableDrag: false,
    isScrollControlled: true, // large text needs more than half the screen
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Farly shares anonymous stats',
              style: Theme.of(sheet).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'They show what to fix, like slow screens or TVs that fail to connect. Nothing identifies you, and what you type is never included. You can change this any time in Settings, in the sidebar.',
              style: Theme.of(sheet).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            FarlyPress(
              label: 'OK',
              filled: true,
              expand: true,
              onPressed: () => Navigator.pop(sheet, true),
            ),
            const SizedBox(height: 8),
            FarlyPress(
              label: 'Turn off',
              expand: true,
              onPressed: () => Navigator.pop(sheet, false),
            ),
          ],
        ),
      ),
    ),
  );
  if (share != null) await appStats.setSharing(share);
  return true;
}
