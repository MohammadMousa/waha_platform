import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:waha_kiosk/data/db/app_database.dart';
import 'package:waha_kiosk/data/server_data_reset.dart';
import 'package:waha_kiosk/services/local_prefs.dart';

void main() {
  late AppDatabase db;
  late Directory support;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    support = await Directory.systemTemp.createTemp('reset_test');
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
  });
  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  Future<void> order(String id, String sync, {bool paid = true}) async {
    await db.into(db.localOrders).insert(LocalOrdersCompanion.insert(
          orderId: id, orderReference: 'R-$id', storeId: 5,
          status: paid ? 'PAID' : 'CREATED', currency: 'SAR', taxRate: '0.15',
          subtotalAmount: '1.00', taxAmount: '0.15', totalAmount: '1.15',
          createdAt: '2026-12-01T08:00:00Z', syncState: Value(sync),
        ));
    await db.into(db.localOrderItems).insert(LocalOrderItemsCompanion.insert(
        orderId: id, lineNo: 1, productId: 1, quantity: 1, unitPrice: '1.00',
        lineNet: '1.00', lineTax: '0.15'));
    if (paid) {
      await db.into(db.localPayments).insert(LocalPaymentsCompanion.insert(
          paymentId: 'p-$id', orderId: id, provider: 'terminal', outcome: 'PAID',
          createdAt: '2026-12-01T08:00:00Z'));
    }
  }

  test('unsent sales: paid orders not on the server, late approvals and a terminal payment',
      () async {
    await order('a', 'PENDING');
    await order('b', 'PAY_PENDING');
    await order('c', 'DEAD');
    await order('d', 'SYNCED');
    await order('e', 'LOCAL', paid: false); // an unpaid cart: nothing charged
    expect(await ServerDataReset.unsentSales(db), 3);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('waha.late_approvals', ['{"x":1}']);
    await prefs.setString('waha.pending_terminal_attempt', '{"y":2}');
    expect(await ServerDataReset.unsentSales(db), 5);
  });

  test('the wipe empties every table, the saved files and the server values only',
      () async {
    await order('a', 'PENDING');
    await order('d', 'SYNCED');
    await db.into(db.syncState).insert(SyncStateCompanion.insert(feed: 'products'));
    await db.into(db.deviceSettings).insert(DeviceSettingsCompanion.insert(
        deviceId: 7, deviceNo: 1, storeId: 5, organizationId: 1, currency: 'SAR',
        vatRate: '0.15', pricesIncludeVat: true, fetchedAt: '2026-12-01T08:00:00Z'));
    await db.into(db.cachedResources).insert(CachedResourcesCompanion.insert(
        address: '/api/resources/125', mimeType: 'image/png', fileHash: 'h',
        sizeBytes: 3, createdAt: 'x', lastCheckedAt: 'x', lastUsedAt: 'x'));
    for (final name in ['resources', 'landing']) {
      await File('${support.path}/$name/f.bin').create(recursive: true);
    }
    final kept = File('${support.path}/other/keep.txt');
    await kept.create(recursive: true);

    final prefs = await SharedPreferences.getInstance();
    // From the server.
    await prefs.setString('waha.config_cache', '{"a":"b"}');
    await prefs.setInt('waha.store_id', 5);
    await prefs.setString('waha.landing_res_url.KIOSK_LANDING', '/resource/x');
    await prefs.setStringList('waha.late_approvals', ['{"x":1}']);
    await prefs.setBool('waha.prices_exclude_vat', true);
    // The device's own.
    await prefs.setString('waha.locale', 'ar');
    await prefs.setBool('waha.custom_conn_enabled', true);
    await prefs.setString('waha.custom_offline_level', 'full');
    await prefs.setBool('waha.show_session_footer', true);

    await ServerDataReset.wipe(db, supportDir: support);

    for (final table in db.allTables) {
      expect(await db.select(table).get(), isEmpty, reason: table.actualTableName);
    }
    expect(await Directory('${support.path}/resources').exists(), isFalse);
    expect(await Directory('${support.path}/landing').exists(), isFalse);
    expect(await kept.exists(), isTrue);

    for (final k in [
      'waha.config_cache', 'waha.store_id', 'waha.landing_res_url.KIOSK_LANDING',
      'waha.late_approvals', 'waha.prices_exclude_vat',
    ]) {
      expect(prefs.containsKey(k), isFalse, reason: k);
    }
    expect(prefs.getString('waha.locale'), 'ar');
    expect(prefs.getBool('waha.custom_conn_enabled'), isTrue);
    expect(prefs.getString('waha.custom_offline_level'), 'full');
    expect(prefs.getBool('waha.show_session_footer'), isTrue);
  });
}
