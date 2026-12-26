import 'dart:io';

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'mac/companion_app.dart';
import 'state/app_stats.dart';
import 'state/holidays.dart';
import 'state/support_prompt.dart';

Widget createFarlyRoot() {
  if (Platform.isMacOS) return const FarlyCompanionApp();
  appStats.start();
  holidays.start();
  return FarlyApp(supportPrompt: SupportPrompt());
}
