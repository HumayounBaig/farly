import 'package:flutter/material.dart';

import '../screens/support_page.dart';
import '../theme/farly_colors.dart';
import 'farly_list.dart';

/// The "Enjoying Farly?" check-in, shown once from the home screen.
Future<void> showSupportSheet(BuildContext context) {
  final navigator = Navigator.of(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: FarlyColors.night,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Enjoying Farly?', style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'It is free, open source and has no ads. A rating or a kind word helps it grow.',
              style: Theme.of(sheet).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            FarlyListGroup(
              inset: 16,
              children: [
                FarlyListRow(
                  title: 'Support Farly',
                  onTap: () {
                    Navigator.pop(sheet);
                    navigator.push<void>(
                      MaterialPageRoute(builder: (_) => const SupportPage()),
                    );
                  },
                ),
                FarlyListRow(title: 'Not now', onTap: () => Navigator.pop(sheet)),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
