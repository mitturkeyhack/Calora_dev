import 'dart:async';

import 'package:calora/main.dart';
import 'package:calora/screens/run_lock_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DelayedGps extends GeolocatorPlatform {
  final enabled = Completer<bool>();
  @override
  Future<bool> isLocationServiceEnabled() => enabled.future;
}

void main() {
  testWidgets('Lock opens once across asynchronous GPS startup and rotation',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    final gps = _DelayedGps();
    final previous = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = gps;
    addTearDown(() {
      GeolocatorPlatform.instance = previous;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    SharedPreferences.setMockInitialValues(
        {'onboardingDone': true, 'region': 'tr'});
    await tester.pumpWidget(const CaloraApp());
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Koşu'));
    await tester.pump();
    final lock = find.byIcon(Icons.lock_outline_rounded);
    await tester.tap(lock);
    await tester.tap(lock);
    gps.enabled.complete(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    tester.view.physicalSize = const Size(852, 393);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.byType(RunLockScreen, skipOffstage: false), findsOneWidget);
    await tester.tap(find.text('Canlı Kart'));
    await tester.pump();
    tester.view.physicalSize = const Size(393, 852);
    await tester.pump();
    await tester.tap(find.text('Geri dön'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.byType(RunLockScreen, skipOffstage: false), findsNothing);
    expect(lock, findsOneWidget);

    await tester.tap(lock);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    final slider = find.byKey(const ValueKey('pocket-unlock-thumb'));
    await tester.dragFrom(
        tester.getTopLeft(slider) + const Offset(24, 24), const Offset(304, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pump(const Duration(milliseconds: 550));
    expect(lock, findsOneWidget);
    expect(find.byType(RunLockScreen), findsNothing);
  });
}
