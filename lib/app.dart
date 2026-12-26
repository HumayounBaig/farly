import 'package:flutter/material.dart';

import 'discovery/network_context.dart';
import 'state/store_channel.dart';
import 'theme/farly_colors.dart';

import 'screens/room_page.dart';
import 'state/remote_controller.dart';
import 'state/room_model.dart';
import 'state/support_prompt.dart';
import 'storage/device_store.dart';
import 'storage/layout_store.dart';
import 'storage/shortcut_store.dart';
import 'theme/farly_theme.dart';
import 'widgets/keys.dart';
import 'widgets/new_year_sparkles.dart';
import 'models/farly_device.dart';

class FarlyApp extends StatefulWidget {
  const FarlyApp({
    super.key,
    this.store,
    this.scanDevices,
    this.readNetwork,
    this.sessions,
    this.shortcuts,
    this.layout,
    this.supportPrompt,
    this.isTestFlight,
    this.openStore,
    this.needsLocationExplainer = locationNeedsExplainer,
    this.requestLocation = requestLocationPermission,
  });

  final DeviceStore? store;
  final Future<List<FarlyDevice>> Function()? scanDevices;
  final NetworkReader? readNetwork;
  final SessionBuilder? sessions;
  final ShortcutStore? shortcuts;
  final LayoutStore? layout;
  final SupportPrompt? supportPrompt;
  final Future<bool> Function()? isTestFlight;
  final Future<void> Function()? openStore;
  final Future<bool> Function() needsLocationExplainer;
  final Future<void> Function() requestLocation;

  @override
  State<FarlyApp> createState() => _FarlyAppState();
}

class _FarlyAppState extends State<FarlyApp> {
  late final RoomModel room = RoomModel(
    store: widget.store ?? PreferencesDeviceStore(),
    scanDevices: widget.scanDevices,
    readNetwork: widget.readNetwork,
    needsLocationExplainer: widget.needsLocationExplainer,
    requestLocation: widget.requestLocation,
  )..supportPrompt = widget.supportPrompt;

  @override
  void initState() {
    super.initState();
    room.load();
  }

  @override
  void dispose() {
    room.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Farly',
      debugShowCheckedModeBanner: false,
      theme: farlyTheme(),
      builder: (context, child) => NewYearSparkles(
        child: _TestFlightBanner(
          isTestFlight: widget.isTestFlight ?? StoreChannel.isTestFlight,
          openStore: widget.openStore ?? StoreChannel.openStorePage,
          child: child!,
        ),
      ),
      home: RoomPage(
        room: room,
        sessions: widget.sessions,
        shortcuts: widget.shortcuts,
        layout: widget.layout,
      ),
    );
  }
}

/// Persistent nudge for TestFlight users; routes sit above it, not under it.
class _TestFlightBanner extends StatefulWidget {
  const _TestFlightBanner({
    required this.isTestFlight,
    required this.openStore,
    required this.child,
  });

  final Future<bool> Function() isTestFlight;
  final Future<void> Function() openStore;
  final Widget child;

  @override
  State<_TestFlightBanner> createState() => _TestFlightBannerState();
}

class _TestFlightBannerState extends State<_TestFlightBanner> {
  late final Future<bool> _beta = widget.isTestFlight();
  // Session only: the nudge returns on the next launch.
  var _dismissed = false;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return FutureBuilder<bool>(
      future: _beta,
      builder: (context, snap) {
        // Hidden while the keyboard is up: routes already resize for it.
        final show =
            snap.data == true && !_dismissed && media.viewInsets.bottom == 0;
        return Column(
          children: [
            Expanded(
              child: show
                  ? MediaQuery.removePadding(
                      context: context,
                      removeBottom: true,
                      child: widget.child,
                    )
                  : widget.child,
            ),
            if (show)
              Material(
                color: FarlyColors.field,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    media.padding.left,
                    0,
                    media.padding.right,
                    media.padding.bottom,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          button: true,
                          label: 'You are on the TestFlight beta. Get Farly on the App Store.',
                          excludeSemantics: true,
                          child: InkWell(
                            onTap: widget.openStore,
                            overlayColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.pressed)
                                  ? const Color(0x0FFFFFFF)
                                  : Colors.transparent,
                            ),
                            // The pill is only a visual cue; the bar is the tap target.
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 44),
                              child: const Padding(
                                padding: EdgeInsets.fromLTRB(16, 6, 0, 6),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        "You're on the TestFlight beta",
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: FarlyColors.mist,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Flexible(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: FarlyColors.horizon,
                                          borderRadius: BorderRadius.all(
                                            Radius.circular(14),
                                          ),
                                        ),
                                        child: Padding(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 6,
                                          ),
                                          child: Text(
                                            'Get it on the App Store',
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: FarlyColors.night,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Pressable(
                        label: 'Dismiss',
                        onPressed: () => setState(() => _dismissed = true),
                        child: const SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: FarlyColors.mist,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
