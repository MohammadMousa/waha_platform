import '../../services/local_prefs.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../services/trace_log.dart';
import '../../state/auth_service.dart';
import '../db/app_database.dart';
import '../sync/sync_schedule.dart';
import '../sync/sync_settings.dart';
import 'local_order_service.dart';
import '../sync/run_result.dart';

/// What happened to one push attempt.
sealed class PushOutcome {
  const PushOutcome();
}

class PushAccepted extends PushOutcome {
  final String result; // CREATED | UPDATED | ALREADY_SYNCED
  final int? displayId;
  const PushAccepted(this.result, this.displayId);
}

/// The server will never accept this order as it is: dead-letter list.
class PushRejected extends PushOutcome {
  final String code;
  final String message;
  const PushRejected(this.code, this.message);
}

/// Worth trying again later (server busy or unreachable).
class PushRetry extends PushOutcome {
  final String message;
  /// The server's `Retry-After`, if it sent one.
  final Duration? retryAfter;
  const PushRetry(this.message, {this.retryAfter});
}

/// 401/403: stop sending, keep every order, show a warning.
class PushAuthStop extends PushOutcome {
  final int status;
  const PushAuthStop(this.status);
}

/// Turns the server's answer into an outcome (offline.md section 6).
PushOutcome classifyPushResponse(int status, String body, {Duration? retryAfter}) {
  Map<String, dynamic> json = const {};
  try {
    final d = jsonDecode(body);
    if (d is Map<String, dynamic>) json = d;
  } catch (_) {}
  if (status == 200) {
    return PushAccepted(
        (json['result'] as String?) ?? 'CREATED', (json['displayId'] as num?)?.toInt());
  }
  if (status == 401 || status == 403) return PushAuthStop(status);
  final code = (json['error'] as String?) ?? 'HTTP_$status';
  final message = (json['message'] as String?) ?? 'Request failed ($status)';
  if (status >= 500 || status == 408 || status == 429) {
    return PushRetry('$code: $message', retryAfter: retryAfter);
  }
  // Any other 4xx: permanent unless the server says it may be retried.
  if (json['retryable'] == true) return PushRetry('$code: $message');
  return PushRejected(code, message);
}

/// Delay before the next try: the push interval doubled per failed attempt,
/// capped at [max].
Duration pushBackoff(int attempts, Duration base, Duration max) {
  final factor = math.pow(2, math.min(attempts, 20)).toInt();
  final ms = base.inMilliseconds * factor;
  return ms >= max.inMilliseconds ? max : Duration(milliseconds: ms);
}

class OrderCounts {
  final int pending;
  final int dead;
  final String? lastPushAt;
  const OrderCounts(this.pending, this.dead, this.lastPushAt);
}

Future<OrderCounts> orderCounts(AppDatabase db) async {
  Future<int> count(String state) async {
    final c = countAll();
    final q = db.selectOnly(db.localOrders)
      ..addColumns([c])
      ..where(db.localOrders.syncState.equals(state));
    return (await q.getSingle()).read(c) ?? 0;
  }

  final m = db.localOrders.syncedAt.max();
  final last = await (db.selectOnly(db.localOrders)..addColumns([m])).getSingle();
  return OrderCounts(await count('PENDING') + await count('PAY_PENDING'),
      await count('DEAD'), last.read(m));
}

/// How [OrderPushService.sendUnpaidNow] ended.
enum UnpaidSendResult {
  /// The server holds the order now (sent just now, or it already did).
  onServer,

  /// The server could not be reached, or is busy: nothing changed.
  noConnection,

  /// The server refused the order, or the device is not signed in.
  refused,
}

/// Sends local orders to the server. A payment sends only its own order, at
/// once ([pushOrder]). The timer pass ([pushPending]) sends every paid order
/// still waiting, and unpaid ones too when push_paid_orders_only is false.
/// Never paused by customer activity. A rejected order goes to the
/// dead-letter list (kept in the database) and the others keep going.
class OrderPushService extends ChangeNotifier {
  OrderPushService._({http.Client? client}) : _client = client;
  static final OrderPushService instance = OrderPushService._();

  /// For tests: a service with its own HTTP client, database and clock.
  @visibleForTesting
  OrderPushService.test({
    required http.Client client,
    required AppDatabase database,
    SyncSettings? settings,
    String? Function()? token,
    DateTime Function()? now,
    String baseUrl = 'http://test',
    math.Random? random,
  })  : _client = client,
        _random = random ?? math.Random(),
        _db = database,
        _settings = (() => settings ?? const SyncSettings()),
        _tokenOverride = token,
        _nowOverride = now,
        _baseUrlOverride = baseUrl;

  final http.Client? _client;
  math.Random _random = math.Random();
  AppDatabase? _db;
  SyncSettings Function() _settings = () => const SyncSettings();
  Future<void> Function()? _onAttempt;
  void Function(bool reachable)? _onNetwork;
  String? Function()? _tokenOverride;
  DateTime Function()? _nowOverride;
  String? _baseUrlOverride;
  Timer? _timer;
  bool _running = false;
  // Completed when the send that is running ends; see [_waitIdle].
  Completer<void>? _idle;

  /// Waits until no send is running. The caller must set [_running] right
  /// after, with no await in between, so two sends never overlap.
  Future<void> _waitIdle() async {
    while (_running) {
      await (_idle ??= Completer<void>()).future;
    }
  }

  void _endRun() {
    _running = false;
    final c = _idle;
    _idle = null;
    c?.complete();
  }

  /// True after a 401/403: sending is stopped until the next successful
  /// authenticated try. Shown as a warning in Settings.
  bool authBlocked = false;
  bool get running => _running;

  /// The latest outcome of a send pass, for the Settings panel.
  RunResult? lastResult;
  DateTime? lastResultAt;

  static String _short(String t) {
    final c = t.replaceAll(RegExp(r'\s+'), ' ');
    return c.length > 140 ? '${c.substring(0, 140)}…' : c;
  }

  DateTime _now() => (_nowOverride ?? DateTime.now)().toUtc();
  String? _token() => _tokenOverride != null ? _tokenOverride!() : authService.token;
  String get _base => _baseUrlOverride ?? AppConfig.apiBaseUrl;

  void start(
    AppDatabase db, {
    required SyncSettings Function() settings,
    Future<void> Function()? onAttempt,
    void Function(bool reachable)? onNetwork,
  }) {
    _db = db;
    _settings = settings;
    _onAttempt = onAttempt;
    _onNetwork = onNetwork;
    _timer?.cancel();
    _schedule();
  }

  void stop() => _timer?.cancel();

  // When the waiting round began, and the interval it was armed with.
  DateTime? _roundStart;
  Duration? _roundInterval;

  void _schedule() {
    _roundStart = _now();
    _roundInterval = _settings().pushInterval;
    _arm(_roundInterval!);
  }

  void _arm(Duration wait) {
    _timer?.cancel();
    _timer = Timer(wait, () async {
      await pushPending();
      _schedule();
    });
  }

  /// New settings were taken up (`sync_push_interval_minutes` may differ):
  /// the waiting round is re-armed to end one new interval after it began,
  /// counting the time already passed; a round already due runs now.
  /// Nothing happens while stopped or while a round is sending (the next
  /// round is armed with the new interval when it ends).
  void settingsChanged() {
    final t = _timer;
    final start = _roundStart;
    final old = _roundInterval;
    if (t == null || !t.isActive || start == null || old == null) return;
    final interval = _settings().pushInterval;
    if (interval == old) return;
    var left = interval - _now().difference(start);
    if (left < Duration.zero) left = Duration.zero;
    if (left > interval) left = interval; // device clock set backwards
    _roundInterval = interval;
    _arm(left);
    TraceLog.log('Push: interval ${old.inMinutes} -> ${interval.inMinutes} min, '
        'next round in ${left.inSeconds}s');
  }

  /// Sends ONE unpaid local order to the server right now, before a payment
  /// that the server itself takes (a QR link): the server must know the order
  /// to make the link. Not part of the scheduled pass: a failure changes
  /// nothing here (no retry time, no failed list); the caller tells the
  /// customer and nothing is charged. On success the order is marked as
  /// sent, so a later card payment sends its payment only.
  Future<UnpaidSendResult> sendUnpaidNow(String orderId) async {
    final db = _db;
    if (db == null) return UnpaidSendResult.refused;
    final svc = LocalOrderService(db);
    final o = await svc.findOrder(orderId);
    if (o == null) return UnpaidSendResult.onServer; // made on the server
    switch (o.syncState) {
      case 'SYNCED' || 'PAY_PENDING':
        return UnpaidSendResult.onServer; // the server holds it already
      case 'LOCAL':
        break;
      default:
        return UnpaidSendResult.refused; // paid or failed: not for this path
    }
    final token = _token();
    if (token == null) return UnpaidSendResult.refused;
    final outcome = await _send(token, await svc.buildPushBody(orderId));
    switch (outcome) {
      case PushAccepted():
        authBlocked = false;
        await _markSynced(db, orderId, outcome.displayId);
        TraceLog.log('Push: ${o.orderReference} sent before the QR payment (${outcome.result})');
        notifyListeners();
        return UnpaidSendResult.onServer;
      case PushRetry():
        TraceLog.log('Push: ${o.orderReference} could not be sent before the QR payment: ${outcome.message}');
        return UnpaidSendResult.noConnection;
      case PushRejected():
        TraceLog.log('Push: ${o.orderReference} refused before the QR payment: ${outcome.code}');
        return UnpaidSendResult.refused;
      case PushAuthStop():
        authBlocked = true;
        notifyListeners();
        return UnpaidSendResult.refused;
    }
  }

  /// Sends ONE order right after it was paid: the whole order when the server
  /// does not have it yet (PENDING), only its payment when it does
  /// (PAY_PENDING). Any other state sends nothing. Nothing else in the queue
  /// goes: other paid orders and unpaid ones wait for the timer.
  ///
  /// A failure leaves the order in the queue with a retry time, so the timer
  /// takes it from there. A refusal dead-letters it, as in the timer pass.
  /// If a send is running, this waits for it first: that pass may have read
  /// its list before this order was paid.
  Future<RunResult> pushOrder(String orderId) async {
    final db = _db;
    if (db == null) return const RunResult(RunKind.busy);
    if (_token() == null) return lastResult = const RunResult(RunKind.noSession);
    await _waitIdle();
    _running = true;
    notifyListeners();
    var attempted = false;
    try {
      final token = _token();
      if (token == null) return lastResult = const RunResult(RunKind.noSession);
      final o = await (db.select(db.localOrders)
            ..where((t) => t.orderId.equals(orderId)))
          .getSingleOrNull();
      final paymentOnly = o?.syncState == 'PAY_PENDING';
      // Gone, already sent (by the pass we waited for), unpaid or dead.
      if (o == null || (o.syncState != 'PENDING' && !paymentOnly)) {
        return const RunResult(RunKind.done);
      }
      attempted = true;
      final svc = LocalOrderService(db);
      final outcome = paymentOnly
          ? await _sendPayments(token, orderId, await svc.buildPaymentPushBody(orderId))
          : await _send(token, await svc.buildPushBody(orderId));
      final what = paymentOnly ? 'payment of ${o.orderReference}' : o.orderReference;
      switch (outcome) {
        case PushAccepted():
          authBlocked = false;
          await _markSynced(db, orderId, outcome.displayId);
          TraceLog.log('Push: $what ${outcome.result} (on payment)');
          return lastResult = const RunResult(RunKind.done, count: 1);
        case PushRejected():
          await _markDead(db, orderId, outcome.code, outcome.message);
          TraceLog.log('Push: $what rejected ${outcome.code} (on payment)');
          return lastResult = const RunResult(RunKind.done, rejected: 1);
        case PushRetry():
          await _markRetry(db, o, outcome.message, outcome.retryAfter);
          TraceLog.log('Push: $what will retry on the timer: ${outcome.message}');
          return lastResult =
              RunResult(RunKind.failed, detail: _short(outcome.message));
        case PushAuthStop():
          authBlocked = true;
          TraceLog.log('Push: ${outcome.status}, stopping; orders kept');
          return lastResult = const RunResult(RunKind.authStopped);
      }
    } finally {
      _endRun();
      if (attempted) {
        lastResultAt = DateTime.now();
        unawaited(LocalPrefs.setPushAttemptAt(lastResultAt!));
      }
      notifyListeners();
      if (attempted) {
        final cb = _onAttempt;
        if (cb != null) unawaited(cb());
      }
    }
  }

  /// The timer pass: every paid order that is waiting and due, then the
  /// payments the server is waiting for, then (push_paid_orders_only false)
  /// the unpaid orders. Not for a payment: that sends only its own order,
  /// see [pushOrder].
  Future<RunResult> pushPending() async {
    final db = _db;
    if (db == null || _running) return const RunResult(RunKind.busy);
    final token = _token();
    if (token == null) return lastResult = const RunResult(RunKind.noSession);
    _running = true;
    notifyListeners();
    var attempted = false;
    var sent = 0;
    var rejected = 0;
    // Orders paid while they were being sent unpaid: their payment goes next.
    final paidMeanwhile = <String>[];
    try {
      final nowIso = _now().toIso8601String();
      // A retry time further away than the longest back-off (plus its jitter)
      // can only come from a device clock that was set backwards: send now.
      final s = _settings();
      final farIso = _now()
          .add(Duration(milliseconds: (s.pushRetryMaxDelay.inMilliseconds * 1.5).round()))
          .toIso8601String();
      final due = await (db.select(db.localOrders)
            ..where((t) =>
                t.syncState.equals('PENDING') &
                (t.nextAttemptAt.isNull() |
                    t.nextAttemptAt.isSmallerOrEqualValue(nowIso) |
                    t.nextAttemptAt.isBiggerThanValue(farIso)))
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      final svc = LocalOrderService(db);
      for (final o in due) {
        attempted = true;
        final outcome = await _send(token, await svc.buildPushBody(o.orderId));
        switch (outcome) {
          case PushAccepted():
            authBlocked = false;
            await _markSynced(db, o.orderId, outcome.displayId);
            sent++;
            TraceLog.log('Push: ${o.orderReference} ${outcome.result}');
          case PushRejected():
            await _markDead(db, o.orderId, outcome.code, outcome.message);
            rejected++;
            TraceLog.log('Push: ${o.orderReference} rejected ${outcome.code}');
          case PushRetry():
            await _markRetry(db, o, outcome.message, outcome.retryAfter);
            TraceLog.log('Push: ${o.orderReference} will retry: ${outcome.message}');
            // The server is busy or unreachable: don't hammer it with the rest.
            notifyListeners();
            return lastResult = RunResult(RunKind.failed,
                count: sent,
                rejected: rejected,
                detail: _short(outcome.message));
          case PushAuthStop():
            authBlocked = true;
            TraceLog.log('Push: ${outcome.status}, stopping; orders kept');
            notifyListeners();
            return lastResult = RunResult(RunKind.authStopped,
                count: sent, rejected: rejected);
        }
        notifyListeners();
      }
      // Orders the server already holds whose payment it has not heard of:
      // send the payment only (the lines are not compared).
      final payDue = await (db.select(db.localOrders)
            ..where((t) =>
                t.syncState.equals('PAY_PENDING') &
                (t.nextAttemptAt.isNull() |
                    t.nextAttemptAt.isSmallerOrEqualValue(nowIso) |
                    t.nextAttemptAt.isBiggerThanValue(farIso)))
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      for (final o in payDue) {
        attempted = true;
        final outcome = await _sendPayments(
            token, o.orderId, await svc.buildPaymentPushBody(o.orderId));
        switch (outcome) {
          case PushAccepted():
            authBlocked = false;
            await _markSynced(db, o.orderId, outcome.displayId);
            sent++;
            TraceLog.log('Push: payment of ${o.orderReference} ${outcome.result}');
          case PushRejected():
            // ORDER_NOT_FOUND included: there are no lines here to send the
            // whole order with, so it waits in the failed list for a person.
            await _markDead(db, o.orderId, outcome.code, outcome.message);
            rejected++;
            TraceLog.log('Push: payment of ${o.orderReference} rejected ${outcome.code}');
          case PushRetry():
            await _markRetry(db, o, outcome.message, outcome.retryAfter);
            TraceLog.log('Push: payment of ${o.orderReference} will retry: ${outcome.message}');
            notifyListeners();
            return lastResult = RunResult(RunKind.failed,
                count: sent, rejected: rejected, detail: _short(outcome.message));
          case PushAuthStop():
            authBlocked = true;
            notifyListeners();
            return lastResult = RunResult(RunKind.authStopped,
                count: sent, rejected: rejected);
        }
        notifyListeners();
      }
      // Unpaid orders, only when push_paid_orders_only is false. Last, so they
      // never hold up a paid order. Handled apart from the paid ones: see
      // [_markUnpaidSent] and [_markUnpaidRefused].
      if (!s.pushPaidOrdersOnly) {
        final unpaidDue = await (db.select(db.localOrders)
              ..where((t) =>
                  t.syncState.equals('LOCAL') &
                  t.status.equals('CREATED') &
                  t.lastErrorCode.isNull() &
                  (t.nextAttemptAt.isNull() |
                      t.nextAttemptAt.isSmallerOrEqualValue(nowIso) |
                      t.nextAttemptAt.isBiggerThanValue(farIso)))
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
        for (final o in unpaidDue) {
          attempted = true;
          final outcome = await _send(token, await svc.buildPushBody(o.orderId));
          switch (outcome) {
            case PushAccepted():
              authBlocked = false;
              if (await _markUnpaidSent(db, o.orderId, outcome.displayId)) {
                paidMeanwhile.add(o.orderId);
                TraceLog.log('Push: unpaid ${o.orderReference} ${outcome.result}; '
                    'it was paid meanwhile, its payment is sent next');
              } else {
                TraceLog.log('Push: unpaid ${o.orderReference} ${outcome.result}');
              }
              sent++;
            case PushRejected():
              await _markUnpaidRefused(db, o.orderId, outcome.code, outcome.message);
              TraceLog.log('Push: unpaid ${o.orderReference} refused ${outcome.code}; '
                  'not sent again unless it is paid');
            case PushRetry():
              // Only while still unpaid; markPaid clears it if paid later.
              await _markRetry(db, o, outcome.message, outcome.retryAfter, onlyIfState: 'LOCAL');
              TraceLog.log('Push: unpaid ${o.orderReference} will retry: ${outcome.message}');
              notifyListeners();
              return lastResult = RunResult(RunKind.failed,
                  count: sent, rejected: rejected, detail: _short(outcome.message));
            case PushAuthStop():
              authBlocked = true;
              TraceLog.log('Push: ${outcome.status}, stopping; orders kept');
              notifyListeners();
              return lastResult = RunResult(RunKind.authStopped,
                  count: sent, rejected: rejected);
          }
          notifyListeners();
        }
      }
      return lastResult =
          RunResult(RunKind.done, count: sent, rejected: rejected);
    } finally {
      _endRun();
      lastResultAt = DateTime.now();
      if (attempted) unawaited(LocalPrefs.setPushAttemptAt(lastResultAt!));
      notifyListeners();
      if (attempted) {
        final cb = _onAttempt;
        if (cb != null) unawaited(cb());
      }
      // An order paid while it was being sent unpaid: send its payment now,
      // not at the next timer. Only that order, like any payment.
      for (final id in paidMeanwhile) {
        unawaited(pushOrder(id));
      }
    }
  }

  Future<PushOutcome> _send(String token, Map<String, dynamic> body) async {
    try {
      final resp = await (_client ?? http.Client())
          .post(
            Uri.parse('$_base/api/sync/orders'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(_settings().pushTimeout);
      _onNetwork?.call(true);
      return classifyPushResponse(resp.statusCode, resp.body,
          retryAfter: SyncSchedule.parseRetryAfter(resp.headers['retry-after'], now: _now()));
    } catch (e) {
      _onNetwork?.call(false);
      return PushRetry('network: $e');
    }
  }

  Future<PushOutcome> _sendPayments(
      String token, String orderId, Map<String, dynamic> body) async {
    try {
      final resp = await (_client ?? http.Client())
          .post(
            Uri.parse('$_base/api/sync/orders/$orderId/payments'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(_settings().pushTimeout);
      _onNetwork?.call(true);
      return classifyPushResponse(resp.statusCode, resp.body,
          retryAfter: SyncSchedule.parseRetryAfter(resp.headers['retry-after'], now: _now()));
    } catch (e) {
      _onNetwork?.call(false);
      return PushRetry('network: $e');
    }
  }

  /// The server has the order (and, with it, every payment sent): the order
  /// and each of its payments are marked as sent.
  Future<void> _markSynced(AppDatabase db, String id, int? displayId) async {
    final at = _now().toIso8601String();
    await (db.update(db.localPayments)
          ..where((t) => t.orderId.equals(id) & t.syncedAt.isNull()))
        .write(LocalPaymentsCompanion(syncedAt: Value(at)));
    await (db.update(db.localOrders)..where((t) => t.orderId.equals(id))).write(
      LocalOrdersCompanion(
        syncState: const Value('SYNCED'),
        // A payment-only answer carries the server's number too; keep ours
        // when it sends none.
        displayId: displayId == null ? const Value.absent() : Value(displayId),
        syncedAt: Value(at),
        nextAttemptAt: const Value(null),
        lastErrorCode: const Value(null),
        lastError: const Value(null),
      ),
    );
  }

  /// An unpaid order the server accepted. The order was sent with no
  /// payment, so the payments are never marked here. If it is still unpaid it
  /// becomes SYNCED. If the customer paid while it was being sent, markPaid
  /// has already moved it to PENDING: it becomes PAY_PENDING, so only the
  /// payment is sent next. True in that second case.
  Future<bool> _markUnpaidSent(AppDatabase db, String id, int? displayId) async {
    final at = _now().toIso8601String();
    final number = displayId == null ? const Value<int?>.absent() : Value(displayId);
    return db.transaction(() async {
      final stillUnpaid = await (db.update(db.localOrders)
            ..where((t) => t.orderId.equals(id) & t.syncState.equals('LOCAL')))
          .write(LocalOrdersCompanion(
        syncState: const Value('SYNCED'),
        displayId: number,
        syncedAt: Value(at),
        attempts: const Value(0),
        nextAttemptAt: const Value(null),
        lastErrorCode: const Value(null),
        lastError: const Value(null),
      ));
      if (stillUnpaid > 0) return false;
      final paidMeanwhile = await (db.update(db.localOrders)
            ..where((t) => t.orderId.equals(id) & t.syncState.equals('PENDING')))
          .write(LocalOrdersCompanion(
        syncState: const Value('PAY_PENDING'),
        displayId: number,
        attempts: const Value(0),
        nextAttemptAt: const Value(null),
      ));
      return paidMeanwhile > 0;
    });
  }

  /// The server refused an unpaid order. It is NOT dead-lettered: a dead
  /// order stays dead when paid, and its payment would never be sent. It
  /// stays LOCAL with the error kept, and the unpaid pass skips it from now
  /// on. If it is paid, markPaid clears the error and it is sent as a paid
  /// order (dead-lettered then if the server refuses it again).
  Future<void> _markUnpaidRefused(AppDatabase db, String id, String code, String msg) =>
      (db.update(db.localOrders)
            ..where((t) => t.orderId.equals(id) & t.syncState.equals('LOCAL')))
          .write(LocalOrdersCompanion(
        lastErrorCode: Value(code),
        lastError: Value(msg),
        nextAttemptAt: const Value(null),
      ));

  Future<void> _markDead(AppDatabase db, String id, String code, String msg) =>
      (db.update(db.localOrders)..where((t) => t.orderId.equals(id))).write(
        LocalOrdersCompanion(
          syncState: const Value('DEAD'),
          lastErrorCode: Value(code),
          lastError: Value(msg),
          nextAttemptAt: const Value(null),
        ),
      );

  /// [onlyIfState]: write only while the order is still in that state (the
  /// unpaid pass, so an order paid meanwhile gets no retry time).
  Future<void> _markRetry(AppDatabase db, LocalOrder o, String msg, Duration? retryAfter,
      {String? onlyIfState}) {
    final s = _settings();
    final attempts = o.attempts + 1;
    // Back-off with about 20% random jitter, never shorter than a Retry-After.
    var wait = SyncSchedule.withJitter(
        pushBackoff(attempts, s.pushInterval, s.pushRetryMaxDelay), 0.20, _random);
    if (retryAfter != null && retryAfter > wait) wait = retryAfter;
    final next = _now().add(wait);
    return (db.update(db.localOrders)
          ..where((t) =>
              t.orderId.equals(o.orderId) &
              (onlyIfState == null ? const Constant(true) : t.syncState.equals(onlyIfState))))
        .write(
      LocalOrdersCompanion(
        attempts: Value(attempts),
        nextAttemptAt: Value(next.toIso8601String()),
        lastError: Value(msg),
      ),
    );
  }

  /// Unpaid orders not yet on the server (both those waiting to be sent and
  /// those the server refused), for the Settings panel.
  Future<List<LocalOrder>> unpaidOrders() {
    final db = _db!;
    return (db.select(db.localOrders)
          ..where((t) => t.syncState.equals('LOCAL') & t.status.equals('CREATED'))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  // ---- Dead-letter list ----------------------------------------------------

  Future<List<LocalOrder>> deadOrders() {
    final db = _db!;
    return (db.select(db.localOrders)
          ..where((t) => t.syncState.equals('DEAD'))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  /// Puts a dead-lettered order back in the queue (the Retry button).
  Future<void> retryDead(String orderId) async {
    final db = _db!;
    // A record without lines (a server order whose payment was kept) can only
    // be sent as a payment, never as a whole order.
    final hasLines = (await (db.select(db.localOrderItems)
                  ..where((t) => t.orderId.equals(orderId))
                  ..limit(1))
                .get())
            .isNotEmpty;
    await (db.update(db.localOrders)..where((t) => t.orderId.equals(orderId))).write(
      LocalOrdersCompanion(
        syncState: Value(hasLines ? 'PENDING' : 'PAY_PENDING'),
        attempts: const Value(0),
        nextAttemptAt: const Value(null),
        lastErrorCode: const Value(null),
        lastError: const Value(null),
      ),
    );
    notifyListeners();
  }
}
