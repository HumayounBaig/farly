import 'package:flutter/material.dart';

import '../models/farly_device.dart';
import '../state/remote_controller.dart';
import '../state/room_model.dart';
import '../storage/layout_store.dart';
import '../storage/shortcut_store.dart';
import '../widgets/festive_sheet.dart';
import '../widgets/stats_notice.dart';
import '../widgets/support_sheet.dart';
import 'climate_page.dart';
import 'remote_page.dart';

Future<void> openDevice(
  BuildContext context,
  FarlyDevice device, {
  required RoomModel room,
  SessionBuilder? sessions,
  ShortcutStore? shortcuts,
  LayoutStore? layout,
}) async {
  final page = device.kind == DeviceKind.climate
      ? ClimatePage(device: device)
      : RemotePage(
          device: device,
          room: room,
          sessions: sessions,
          shortcuts: shortcuts,
          layout: layout,
        );
  final prompt = room.supportPrompt;
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  // Farly may have opened straight into the remote, before the notice.
  if (context.mounted && await maybeShowStatsNotice(context)) return;
  if (context.mounted && await maybeShowFestiveSheet(context)) return;
  if (prompt == null || !room.connectedRealTv) return;
  await Future<void>.delayed(prompt.delay);
  if (!context.mounted) return;
  // Not while a sheet, dialog, drawer or another page is open.
  final route = ModalRoute.of(context);
  if (route == null || !route.isCurrent || route.willHandlePopInternally) return;
  if (await prompt.claim() && context.mounted) await showSupportSheet(context);
}
