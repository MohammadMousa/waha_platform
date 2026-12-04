import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:waha_kiosk/data/catalog/offline_level.dart';
import 'package:waha_kiosk/data/sync/sync_service.dart';
import 'package:waha_kiosk/data/sync/sync_settings.dart';
import 'package:waha_kiosk/l10n/generated/app_localizations.dart';
import 'package:waha_kiosk/services/local_prefs.dart';
import 'package:waha_kiosk/widgets/custom_mode_tile.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    await LocalPrefs.saveConfig({'offline_mode': 'caching'});
  });

  test('off: the device follows the server', () {
    expect(LocalPrefs.customOfflineLevel, isNull);
    expect(LocalPrefs.offlineLevel, OfflineLevel.caching);
    expect(SyncSettings.fromConfig({'offline_mode': 'caching'}).offlineLevel, OfflineLevel.caching);
  });

  test('on: the device mode wins everywhere the mode is read', () async {
    await LocalPrefs.setCustomOfflineLevel(OfflineLevel.full);
    expect(LocalPrefs.offlineLevel, OfflineLevel.full);
    expect(LocalPrefs.offlineMode, true);
    expect(LocalPrefs.serverOfflineLevel, OfflineLevel.caching, reason: 'the server value is kept');
    expect(SyncSettings.fromConfig({'offline_mode': 'caching'}).offlineLevel, OfflineLevel.full);
  });

  test('on with Off overrides a server in full mode', () async {
    await LocalPrefs.saveConfig({'offline_mode': 'full'});
    await LocalPrefs.setCustomOfflineLevel(OfflineLevel.off);
    expect(LocalPrefs.offlineLevel, OfflineLevel.off);
    expect(SyncSettings.fromConfig({'offline_mode': 'full'}).offlineLevel, OfflineLevel.off);
  });

  test('turning it off goes back to the server value', () async {
    await LocalPrefs.setCustomOfflineLevel(OfflineLevel.full);
    await LocalPrefs.setCustomOfflineLevel(null);
    expect(LocalPrefs.customOfflineLevel, isNull);
    expect(LocalPrefs.offlineLevel, OfflineLevel.caching);
  });

  test('the choice survives a restart', () async {
    await LocalPrefs.setCustomOfflineLevel(OfflineLevel.full);
    final saved = (await SharedPreferences.getInstance()).getString('waha.custom_offline_level');
    expect(saved, 'full', reason: 'the native log header reads this key');
    SharedPreferences.setMockInitialValues({'waha.custom_offline_level': saved!});
    await LocalPrefs.init();
    expect(LocalPrefs.customOfflineLevel, OfflineLevel.full);
  });

  Widget app() => const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Scaffold(body: CustomModeTile()),
      );

  testWidgets('turning the switch on shows the list and asks nothing', (t) async {
    await t.pumpWidget(app());
    expect(find.text('Pick a mode'), findsNothing);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Pick a mode'), findsOneWidget);
    expect(LocalPrefs.customOfflineLevel, isNull, reason: 'nothing saved yet');
  });

  testWidgets('picking a mode applies it at once, with no dialog', (t) async {
    await t.pumpWidget(app());
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.text('Pick a mode'));
    await t.pumpAndSettle();
    await t.tap(find.text('Full').last);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(LocalPrefs.customOfflineLevel, OfflineLevel.full);
    expect(LocalPrefs.offlineLevel, OfflineLevel.full);
    expect(SyncService.instance.settings.offlineLevel, OfflineLevel.full,
        reason: 'the sync service uses the new mode without a restart');
    SyncService.instance.stop();
  });

  testWidgets('turning the switch off before picking just closes the list', (t) async {
    await t.pumpWidget(app());
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(find.text('Pick a mode'), findsNothing);
    expect(LocalPrefs.customOfflineLevel, isNull);
  });

  testWidgets('turning off a saved device mode goes back to the server at once', (t) async {
    await LocalPrefs.setCustomOfflineLevel(OfflineLevel.off);
    await t.pumpWidget(app());
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(LocalPrefs.customOfflineLevel, isNull);
    expect(SyncService.instance.settings.offlineLevel, OfflineLevel.caching);
  });
}
