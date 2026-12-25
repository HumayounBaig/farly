import 'package:flutter/material.dart';

import '../theme/farly_colors.dart';
import 'farly_press.dart';

/// Explains the location prompt before iOS shows it; true means "Continue".
Future<bool> showLocationExplainer(BuildContext context) async {
  final go = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (context) => Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF243731), FarlyColors.night],
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: FarlyColors.edge)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Remember TVs by Wi-Fi',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              "Farly uses your location permission only to read your Wi-Fi network's name, so it can remember which TVs belong to which network. Your location is never stored or sent anywhere.",
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            FarlyPress(
              label: 'Continue',
              filled: true,
              expand: true,
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 8),
            FarlyPress(
              label: 'Not now',
              expand: true,
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    ),
  );
  return go ?? false;
}
