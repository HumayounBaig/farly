import 'package:flutter/material.dart';

import '../state/holidays.dart';
import '../theme/farly_colors.dart';
import 'farly_press.dart';

/// Offers the Christmas icon and New Year wish, once each December. Asking
/// first explains the system prompts that changing them brings up.
Future<bool> maybeShowFestiveSheet(BuildContext context) async {
  bool inFront() =>
      context.mounted && (ModalRoute.of(context)?.isCurrent ?? false);
  if (!inFront() || !await holidays.claimOffer()) return false;
  if (!context.mounted) return false;
  final yes = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: FarlyColors.night,
    isScrollControlled: true, // large text needs more than half the screen
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Put a Santa hat on Farly?',
              style: Theme.of(sheet).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Your app icon gets a hat until the year ends, and Farly sends you one quiet wish at midnight on New Year’s Eve. You can undo it in Settings, in the sidebar.',
              style: Theme.of(sheet).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            FarlyPress(
              label: 'Ho ho yes',
              filled: true,
              expand: true,
              onPressed: () => Navigator.pop(sheet, true),
            ),
            const SizedBox(height: 8),
            FarlyPress(
              label: 'No thanks',
              expand: true,
              onPressed: () => Navigator.pop(sheet, false),
            ),
          ],
        ),
      ),
    ),
  );
  if (yes == true) await holidays.setFestive(true);
  return true;
}
