import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:waha_kiosk/data/db/app_database.dart';
import 'package:waha_kiosk/data/orders/local_order_service.dart';
import 'package:waha_kiosk/data/orders/order_push_service.dart';
import 'package:waha_kiosk/data/sync/device_settings.dart';
import 'package:waha_kiosk/data/sync/run_result.dart';
import 'package:waha_kiosk/data/sync/sync_settings.dart';

/// A payment sends only its own order (pushOrder). Everything else waiting,
/// paid or unpaid, is left for the timer pass (pushPending).
http.Response json(int code, Map<String, dynamic> b) =>
    http.Response(jsonEncode(b), code, headers: {'content-type': 'application/json'});

void main() {
  late AppDatabase db;
  late DateTime clock;
  late List<http.Request> sent;
  late http.Response Function(http.Request) respond;
  late LocalOrderService svc;
  // Runs inside the HTTP call, after the request is recorded.
  Future<void> Function()? duringSend;
  const card = PaidPayment(provider: 'terminal', authCode: '1', providerReference: 'r');

  OrderPushService makeService() => OrderPushService.test(
        client: MockClient((req) async {
          sent.add(req);
          final d = duringSend;
          duringSend = null;
          if (d != null) await d();
          return respond(req);
        }),
        database: db,
        // Unpaid orders are sent too, so a payment that took them would show.
        settings: const SyncSettings(pushPaidOrdersOnly: false),
        token: () => 'tok',
        now: () => clock,
      );

  Future<LocalOrder> unpaid() async {
    clock = clock.add(const Duration(minutes: 1));
    return svc.createOrder(lines: const [
      NewOrderLine(productId: 11, quantity: 2, unitPrice: '5.00'),
    ]);
  }

  Future<LocalOrder> paid() async {
    final o = await unpaid();
    await svc.markPaid(o.orderId, card, paymentId: 'p-${o.orderId}');
    return o;
  }

  Future<LocalOrder> byId(String id) =>
      (db.select(db.localOrders)..where((t) => t.orderId.equals(id))).getSingle();

  List<String?> sentIds() => [
        for (final r in sent)
          r.url.path.endsWith('/payments')
              ? r.url.pathSegments[r.url.pathSegments.length - 2]
              : (jsonDecode(r.body) as Map)['orderId'] as String?
      ];

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    clock = DateTime.utc(2026, 12, 5, 6);
    sent = [];
    duringSend = null;
    svc = LocalOrderService(db, now: () => clock);
    await saveDeviceConfig(db, {
      'deviceId': 3, 'deviceNo': 1, 'storeId': 5, 'organizationId': 1,
      'currency': 'SAR', 'vatRate': 0.15, 'pricesIncludeVat': true,
      'shortCode': 'WH', 'lastReferenceSerial': null,
    });
    respond = (r) => json(200, {'result': 'CREATED', 'displayId': 96073});
  });
  tearDown(() => db.close());

  test('a payment sends only its own order: unpaid and other paid orders wait', () async {
    final u1 = await unpaid();
    final u2 = await unpaid();
    final waiting = await paid(); // paid earlier, still in the queue
    final p = await paid();
    final push = makeService();

    final r = await push.pushOrder(p.orderId);

    expect(r.kind, RunKind.done);
    expect(sentIds(), [p.orderId]);
    expect(sent.single.url.path, '/api/sync/orders');
    expect((await byId(p.orderId)).syncState, 'SYNCED');
    expect((await byId(waiting.orderId)).syncState, 'PENDING');
    expect((await byId(u1.orderId)).syncState, 'LOCAL');
    expect((await byId(u2.orderId)).syncState, 'LOCAL');

    // The timer pass then takes the rest: paid first, then unpaid.
    await push.pushPending();
    expect(sentIds().skip(1), [waiting.orderId, u1.orderId, u2.orderId]);
  });

  test('an order the server already holds sends its payment only', () async {
    final o = await unpaid();
    final push = makeService();
    await push.pushPending(); // the timer sends it unpaid
    expect((await byId(o.orderId)).syncState, 'SYNCED');
    await svc.markPaid(o.orderId, card, paymentId: 'p1');
    expect((await byId(o.orderId)).syncState, 'PAY_PENDING');
    sent.clear();
    respond = (r) => json(200, {'result': 'UPDATED', 'displayId': 96073});

    await push.pushOrder(o.orderId);

    expect(sent.single.url.path, '/api/sync/orders/${o.orderId}/payments');
    expect((await byId(o.orderId)).syncState, 'SYNCED');
    expect((await db.select(db.localPayments).getSingle()).syncedAt, isNotNull);
  });

  test('a failed send stays in the queue with a retry time, and the timer sends it',
      () async {
    final p = await paid();
    final push = makeService();
    respond = (r) => json(503, {'error': 'BUSY', 'message': 'm'});

    final r = await push.pushOrder(p.orderId);

    expect(r.kind, RunKind.failed);
    final saved = await byId(p.orderId);
    expect(saved.syncState, 'PENDING');
    expect(saved.attempts, 1);
    expect(saved.nextAttemptAt, isNotNull);

    respond = (r) => json(200, {'result': 'CREATED', 'displayId': 5});
    await push.pushPending();
    expect(sent.length, 1, reason: 'not due yet');
    clock = clock.add(const Duration(hours: 1));
    await push.pushPending();
    expect((await byId(p.orderId)).syncState, 'SYNCED');
  });

  test('a refused order is dead-lettered', () async {
    final p = await paid();
    respond = (r) => json(422, {'error': 'PRODUCT_NOT_FOUND', 'message': 'm'});
    await makeService().pushOrder(p.orderId);
    final saved = await byId(p.orderId);
    expect((saved.syncState, saved.lastErrorCode), ('DEAD', 'PRODUCT_NOT_FOUND'));
  });

  test('unpaid, dead or already sent orders send nothing', () async {
    final u = await unpaid();
    final push = makeService();
    await push.pushOrder(u.orderId);
    await push.pushOrder('no-such-order');
    final p = await paid();
    await push.pushOrder(p.orderId);
    sent.clear();
    await push.pushOrder(p.orderId); // already SYNCED
    expect(sent, isEmpty);
  });

  test('a payment during a timer pass is sent once, after that pass', () async {
    final u = await unpaid();
    late LocalOrder p;
    Future<RunResult>? onPay;
    final push = makeService();
    // While the timer sends the unpaid order, a new order is made and paid.
    // The pass read its lists before: only the payment's own send takes it,
    // and it waits until the pass has ended (no overlap).
    duringSend = () async {
      p = await paid();
      expect(push.running, isTrue);
      onPay = push.pushOrder(p.orderId); // not awaited: it waits for the pass
    };
    await push.pushPending();
    final r = await onPay!;

    expect(r.count, 1);
    expect(sentIds(), [u.orderId, p.orderId]);
    expect((await byId(p.orderId)).syncState, 'SYNCED');
    expect((await db.select(db.localPayments).getSingle()).syncedAt, isNotNull);
  });
}
