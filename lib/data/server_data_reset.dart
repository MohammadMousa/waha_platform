import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

import '../services/local_prefs.dart';
import 'db/app_database.dart';

/// Everything the kiosk holds for ONE server, and the way to drop it when the
/// app moves to another server (Settings → Server Connection).
///
/// Ids from one server mean nothing on another: a product, an image id, a
/// store or a payment method with the same number is a different thing there.
/// So a server change empties the whole local database (catalog, images,
/// payment methods, device settings, the pull's progress and the local
/// orders), the saved files (images and the landing page) and the saved
/// server values (see [LocalPrefs.clearServerData]). The device's own
/// settings are kept.
class ServerDataReset {
  ServerDataReset._();

  /// Order states of a paid sale the current server has not received: waiting
  /// to be sent (whole order or payment only) or refused for good.
  static const unsentStates = ['PENDING', 'PAY_PENDING', 'DEAD'];

  /// Sales a server change would delete for good: paid orders not on the
  /// server yet, card approvals not reported yet, and an unfinished terminal
  /// payment. Unpaid carts are not counted (nothing was charged).
  static Future<int> unsentSales(AppDatabase db) async {
    final count = db.localOrders.orderId.count();
    final orders = await (db.selectOnly(db.localOrders)
          ..addColumns([count])
          ..where(db.localOrders.syncState.isIn(unsentStates)))
        .map((r) => r.read(count) ?? 0)
        .getSingle();
    final pendingTerminal = LocalPrefs.pendingTerminalAttempt == null ? 0 : 1;
    return orders + LocalPrefs.lateApprovals.length + pendingTerminal;
  }

  /// Deletes everything listed in the class comment. [supportDir] is the
  /// app's support folder (tests pass their own).
  static Future<void> wipe(AppDatabase db, {Directory? supportDir}) async {
    await db.transaction(() async {
      // The lines and payments point at the orders: they go first.
      await db.delete(db.localOrderItems).go();
      await db.delete(db.localPayments).go();
      for (final table in db.allTables) {
        await db.delete(table).go();
      }
    });
    await LocalPrefs.clearServerData();
    if (kIsWeb) return;
    final base = supportDir ?? await getApplicationSupportDirectory();
    for (final name in ['resources', 'landing']) {
      final dir = Directory('${base.path}/$name');
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
      } catch (_) {/* a file in use is replaced on its next download */}
    }
  }
}
