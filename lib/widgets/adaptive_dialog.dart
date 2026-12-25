import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Dialog button that follows the platform: a Cupertino action on iOS/macOS
/// (red when [destructive]), a Material TextButton elsewhere.
Widget adaptiveDialogAction(
  BuildContext context, {
  required VoidCallback onPressed,
  required Widget child,
  bool destructive = false,
}) {
  return switch (Theme.of(context).platform) {
    TargetPlatform.iOS || TargetPlatform.macOS => CupertinoDialogAction(
      isDestructiveAction: destructive,
      onPressed: onPressed,
      child: child,
    ),
    _ => TextButton(onPressed: onPressed, child: child),
  };
}
