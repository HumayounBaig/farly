import 'dart:io';

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'mac/companion_app.dart';
import 'state/support_prompt.dart';

Widget createFarlyRoot() {
  if (Platform.isMacOS) return const FarlyCompanionApp();
  return FarlyApp(supportPrompt: SupportPrompt());
}
