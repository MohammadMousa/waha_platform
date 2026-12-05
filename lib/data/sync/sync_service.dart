import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../services/api_client.dart';
import '../../services/trace_log.dart';
import '../../state/auth_service.dart';
import '../db/app_database.dart';
import 'activity_gate.dart';
import '../../services/local_prefs.dart';
import '../catalog/local_catalog.dart';
import '../catalog/offline_level.dart';
import '../resources/resource_cache_holder.dart';
import '../catalog/offline_mode.dart';
import '../orders/local_order_service.dart';
import '../orders/order_cleanup.dart';
import '../orders/order_push_service.dart';
import 'device_settings.dart';
import 'removals.dart';
import '../../services/perf_stats.dart';
import 'sync_log_rules.dart';
import 'sync_schedule.dart';
import 'sync_settings.dart';
import 'feeds.dart';
import 'run_result.dart';
import 'sync_engine.dart';
import 'pull_http.dart';
import 'pull_combined.dart';
import 'table_freshness.dart';

/// Runs the pull in the background: waits for the start delay, then repeats.
/// Only works while the screen is idle, and cancels the request in flight the
/// moment a customer touches or scans.
class SyncService extends ChangeNotifier {
  SyncService._();
  static final SyncService instance = SyncService._();

  late final AppDatabase db = AppDatabase();
  ApiClient? _api;
  Timer? _timer;
  bool _running = false;
  Completer<void>? _abort;
  bool _manualRun = false;
  StreamSubscription<void>? _activitySub;
  SyncSettings _settings = const SyncSettings();
  // True once settings came from a real answer or from the saved copy.
  bool _settingsLoaded = false;
  OfflineLevel? _lastLevel;
  bool _pullSoon = false;
  PullHttp? _http;
  TableFreshness? _freshness;
  TableFreshness get _fresh => _freshness ??= TableFreshness.fromPrefs();
  // Set when the server has no combined call (404): the per-table way for the
  // rest of this app run.
  bool _combinedBroken = false;

  bool get _useCombined =>
      _settings.combinedPull && _settings.apiLevel >= 7 && !_combinedBroken;

  /// The one connection holder of the running pull (created on first use,
  /// closed when the pull ends).
  PullHttp _pullHttp() => _http ??= PullHttp(
        requestTimeout: _settings.requestTimeout,
        attempts: _settings.connectAttempts,
        connectTimeout: _settings.connectTimeout,
        onRetry: (label, attempt, attempts, error) {
          PerfStats.instance.recordPullRetry();
          if (LocalPrefs.detailedLogging) {
            TraceLog.log('Sync: retry $attempt/$attempts $label (${_short(error)})');
          }
        },
      );

  bool get running => _running;

  /// Where a running pull is (steps done out of all steps and the table being
  /// pulled), for the progress bar of the sync-pull scan command. Null when
  /// no pull is running.
  final ValueNotifier<SyncProgress?> progress = ValueNotifier(null);

  /// The latest timings from /api/config (contract defaults until it loads).
  SyncSettings get settings => _settings;

  void start(ApiClient api) {
    _api = api;
    _activitySub ??= ActivityGate.instance.onActivity.listen((_) {
      if (_manualRun) return; // the person pressing Pull now is on the screen
      final a = _abort;
      if (a != null && !a.isCompleted) a.complete();
    });
    unawaited(ResourceCacheHolder.start(db, canReach: () => serverReachable));
    OfflineMode.catalog = LocalCatalog(db);
    unawaited(OfflineMode.refreshReady());
    OfflineMode.orders = LocalOrderService(db);
    OfflineMode.username = () => authService.username;
    // Until the server answers, the last saved config is used (the built-in
    // defaults only when none was ever saved), so the push timer starts with
    // the known sync_push_interval_minutes, also when the app opens offline.
    if (!_settingsLoaded) {
      final saved = LocalPrefs.savedConfig;
      if (saved.isNotEmpty) {
        _settings = SyncSettings.fromConfig(saved);
        _lastLevel = _settings.offlineLevel;
        _settingsLoaded = true;
      }
    }
    OrderPushService.instance.start(
      db,
      settings: () => _settings,
      onAttempt: reportStatus,
      onNetwork: noteNetwork,
    );
    unawaited(_begin());
  }

  final Random _random = Random();
  // Computed once per app start and kept until the next restart.
  double _intervalJitter = 0;
  Duration? _retryAfterOverride;
  bool _offline = false;

  /// False after the server stopped answering, until it answers again.
  bool get serverReachable => !_offline;
  Timer? _probeTimer;

  Future<void> _begin() async {
    // sync_stagger_seconds is read once, here; a change applies at the next
    // restart. If the server is unreachable the defaults apply.
    await refreshSettings();
    _intervalJitter = _random.nextDouble() * 0.10; // about 10%
    var id = authService.deviceId;
    id ??= (await readDeviceSettings(db))?.deviceId;
    id ??= _random.nextInt(1 << 30); // not signed in yet: spread randomly
    final delay = SyncSchedule.startDelay(
      base: _settings.startDelay,
      deviceId: id,
      staggerSeconds: _settings.staggerSeconds,
      random: _random,
    );
    if (LocalPrefs.detailedLogging) {
      TraceLog.log('Sync: first pull in ${delay.inSeconds}s (stagger ${_settings.staggerSeconds}s)');
    }
    _schedule(delay);
  }

  /// The push service and the pull report here whether the server answered.
  /// When it answers again after being unreachable, one pull is scheduled
  /// after a random 0 to 60 s, so a whole store coming back does not hit the
  /// server together.
  void noteNetwork(bool reachable) {
    if (!reachable) {
      if (!_offline) {
        _offline = true;
        _probeTimer ??= Timer.periodic(_settings.pushInterval, (_) async {
          try {
            final c = await _api?.getConfig(orgId: authService.organizationId);
            if (c != null && c.isNotEmpty) noteNetwork(true);
          } catch (_) {}
        });
      }
      return;
    }
    if (_offline) {
      _offline = false;
      _probeTimer?.cancel();
      _probeTimer = null;
      final d = SyncSchedule.reconnectDelay(_random);
      TraceLog.log('Sync: server reachable again, one pull in ${d.inSeconds}s');
      _schedule(d);
    }
  }

  void stop() {
    _timer?.cancel();
    _probeTimer?.cancel();
    _activitySub?.cancel();
    _activitySub = null;
    OrderPushService.instance.stop();
    final a = _abort;
    if (a != null && !a.isCompleted) a.complete();
  }

  /// Stops like [stop] and waits (at most [limit]) until a pull that was
  /// running has ended, so it cannot write rows after the local data is
  /// deleted for a server change. The app restarts after that change.
  Future<void> stopAndWait({Duration limit = const Duration(seconds: 15)}) async {
    stop();
    final end = DateTime.now().add(limit);
    while (_running && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  /// Loads /api/config, keeps the timings, and remembers `offline_mode` and
  /// `scan_disabled_products` on the device so they apply after a restart
  /// even when the server cannot be reached.
  Future<void> refreshSettings() async {
    final api = _api;
    if (api == null) return;
    try {
      final c = await api.getConfig(orgId: authService.organizationId);
      // getConfig answers {} when the server cannot be reached. Never let
      // that switch offline mode off or reset the timings: keep the last ones.
      if (c.isEmpty) {
        noteNetwork(false);
        // First look after a start with no server: use the saved copy of the
        // last config instead of the built-in defaults.
        if (!_settingsLoaded) {
          final saved = LocalPrefs.savedConfig;
          if (saved.isNotEmpty) {
            _settings = SyncSettings.fromConfig(saved);
            _lastLevel = _settings.offlineLevel;
            OrderPushService.instance.settingsChanged();
          }
          _settingsLoaded = true;
        }
        return;
      }
      noteNetwork(true);
      _settings = SyncSettings.fromConfig(c);
      OrderPushService.instance.settingsChanged();
      // The whole answer is already saved by getConfig; the mode, the VAT
      // label and scan_disabled_products are read back from that copy.
      _settingsLoaded = true;
      final was = _lastLevel;
      _lastLevel = _settings.offlineLevel;
      // caching -> full starts the pull (after the usual random wait).
      if (was != null && was != OfflineLevel.full && _lastLevel == OfflineLevel.full) {
        _pullSoon = true;
      }
    } catch (_) {/* keep the last settings */}
  }

  /// Custom Mode was changed in Settings: use the new mode now, the same way
  /// a new server `offline_mode` is taken up (the device's choice wins inside
  /// [SyncSettings.fromConfig]). Screens read the mode live; a switch to
  /// `full` starts the pull soon.
  void applyModeChange() {
    final was = _settings.offlineLevel;
    _settings = SyncSettings.fromConfig(LocalPrefs.savedConfig);
    _lastLevel = _settings.offlineLevel;
    OrderPushService.instance.settingsChanged();
    TraceLog.log('Sync: offline mode ${was.name} -> ${_lastLevel!.name} (Custom Mode)');
    if (was != OfflineLevel.full && _lastLevel == OfflineLevel.full) {
      if (_running) {
        _pullSoon = true;
      } else {
        _schedule(SyncSchedule.reconnectDelay(_random));
      }
    }
    notifyListeners();
  }

  void _schedule(Duration d) {
    _timer?.cancel();
    _timer = Timer(d, () => unawaited(runOnce()));
  }

  /// The Settings button "Reset store payment methods". False when a pull is
  /// running (nothing is changed then).
  Future<bool> resetStorePaymentMethods() async {
    if (_running) return false;
    await SyncEngine.clearStorePaymentMethods(db);
    _fresh.forget('store-payment-methods');
    notifyListeners();
    return true;
  }

  /// One full cycle over every feed. Safe to call from Settings too.
  ///
  /// [manual] is the Settings button: the person pressing it is the one using
  /// the screen, so the "wait until idle" rule does not apply to that run.
  Future<RunResult> runOnce({bool manual = false}) async {
    if (_running) return const RunResult(RunKind.busy);
    _running = true;
    _manualRun = manual;
    notifyListeners();
    var rows = 0;
    final took = Stopwatch()..start();
    var isPull = false; // false for the early returns that pulled nothing
    try {
      await refreshSettings();
      // Pulling runs only in `full`. In `caching` and `off` there is no
      // scheduled pull and no first download (in `caching`, reads fill the
      // local copy as they happen). The settings were refreshed above (so a
      // switch to `full` is noticed); only the Pull now button still pulls.
      if (!manual && _settings.offlineLevel != OfflineLevel.full) {
        TraceLog.log(
            'Sync: ${_settings.offlineLevel.name} mode, no scheduled pull');
        // `caching` still keeps the device settings (store, device number, VAT,
        // order numbering): an order made locally while the server is down
        // needs them.
        if (_settings.offlineLevel == OfflineLevel.caching) {
          final t = authService.token;
          if (t != null) await _refreshDeviceConfig(t);
        }
        return lastResult = const RunResult(RunKind.modeSkipped);
      }
      final token = authService.token;
      if (token == null) {
        TraceLog.log('Sync: no session, skipping this cycle');
        return lastResult = const RunResult(RunKind.noSession);
      }
      isPull = true;
      if (_useCombined) {
        final (result, n) = await _runCombined(token, manual);
        if (result != null) {
          rows += n;
          return lastResult = result;
        }
      }
      await _refreshDeviceConfig(token);
      final engine = SyncEngine(
        db: db,
        pageSize: _settings.pageSize,
        fetch: (feed, {since, required afterId, required size, required abort}) =>
            _fetch(token, feed,
                since: since, afterId: afterId, size: size, abort: abort),
      );
      // Rows the server deleted for good, before the tables are pulled (the
      // very first time this also takes the starting position, which must be
      // before the first full pull).
      final totalSteps = kSyncFeeds.length + 1;
      progress.value = SyncProgress(0, totalSteps, 'removals');
      final stop = await _applyRemovals(token, manual);
      if (stop != null) return lastResult = stop;
      var stepNo = 0;
      for (final feed in kSyncFeeds) {
        progress.value = SyncProgress(++stepNo, totalSteps, feed);
        // Wait for the screen to be idle; a customer present means we stop
        // this cycle and try again at the next interval.
        if (!manual && ActivityGate.instance.idleFor < _settings.idleNeeded) {
          if (LocalPrefs.detailedLogging) TraceLog.log('Sync: customer active, pausing before $feed');
          return lastResult = const RunResult(RunKind.customerActive);
        }
        _abort = Completer<void>();
        try {
          final n = await engine.pullFeed(
            feed,
            abort: _abort!.future,
            beforeEachPage: () async {
              if (!manual &&
                  ActivityGate.instance.idleFor < _settings.idleNeeded) {
                throw const PullCancelled();
              }
            },
          );
          rows += n;
          if (SyncLogRules.logFeed(detailed: LocalPrefs.detailedLogging, rows: n)) {
            TraceLog.log('Sync: $feed up to date ($n rows)');
          }
        } on PullCancelled {
          if (LocalPrefs.detailedLogging) TraceLog.log('Sync: $feed pull cancelled (customer active)');
          return lastResult = const RunResult(RunKind.customerActive);
        } on PullRetryAfter catch (r) {
          TraceLog.log('Sync: $feed server asked to wait ${r.delay.inSeconds}s');
          _retryAfterOverride = r.delay;
          return lastResult =
              RunResult(RunKind.serverBusy, waitSeconds: r.delay.inSeconds);
        } on PullUnauthorized {
          // Step 1 only stops. Signing out on a real 401 is wired later,
          // together with the cached-session start.
          TraceLog.log('Sync: 401 on $feed, stopping the pull');
          await engine.recordError(feed, 'unauthorized');
          return lastResult = const RunResult(RunKind.authStopped);
        } catch (e) {
          TraceLog.log('Sync: $feed failed: $e');
          if (e is! PullHttpError) noteNetwork(false); // no answer at all
          await engine.recordError(feed, e.toString());
          return lastResult = RunResult(RunKind.failed, detail: _short(e));
        } finally {
          _abort = null;
        }
      }
      return lastResult = RunResult(RunKind.done, count: rows);
    } finally {
      final h = _http;
      _http = null;
      if (h != null) {
        if (h.retries > 0) TraceLog.log('Sync: ${h.retries} connection retries in this pull');
        h.close();
      }
      if (isPull) _noteFinished(took.elapsed, rows);
      _running = false;
      _manualRun = false;
      progress.value = null;
      await OfflineMode.refreshReady();
      lastResultAt = DateTime.now();
      unawaited(LocalPrefs.setPullAttemptAt(lastResultAt!));
      notifyListeners();
      unawaited(reportStatus());
      unawaited(_cleanup());
      final wait = _retryAfterOverride;
      _retryAfterOverride = null;
      final soon = _pullSoon;
      _pullSoon = false;
      // The first download must not wait a whole interval after a customer
      // stopped it: try again at the next quiet moment. Once the local copy
      // is complete the normal interval applies again.
      final firstDownloadStopped = !OfflineMode.catalogReady &&
          lastResult?.kind == RunKind.customerActive;
      _schedule(wait ??
          (firstDownloadStopped ? _firstDownloadRetry : null) ??
          (soon ? SyncSchedule.reconnectDelay(_random) : null) ??
          _settings.interval + Duration(milliseconds: (_settings.interval.inMilliseconds * _intervalJitter).round()));
    }
  }

  static const _firstDownloadRetry = Duration(seconds: 60);

  bool _firstOkLogged = false;

  /// Counters and the summary line for one finished pull (see [SyncLogRules]).
  void _noteFinished(Duration took, int rows) {
    final kind = lastResult?.kind;
    final paused = kind == RunKind.customerActive;
    final failed = kind == RunKind.failed ||
        kind == RunKind.authStopped ||
        kind == RunKind.serverBusy;
    PerfStats.instance.recordPull(took: took, rows: rows, paused: paused, failed: failed);
    final done = kind == RunKind.done;
    final first = done && !_firstOkLogged;
    if (first) _firstOkLogged = true;
    if (SyncLogRules.logPullSummary(
        detailed: LocalPrefs.detailedLogging, rows: rows, failed: failed, firstOkSinceStart: first)) {
      TraceLog.log('Sync: pull ${paused ? "stopped (customer active)" : failed ? "failed" : "finished"}: '
          '$rows rows in ${(took.inMilliseconds / 1000).toStringAsFixed(1)}s'
          '${first ? " (first successful pull since start)" : ""}');
    }
    unawaited(PerfStats.instance.push());
  }

  /// The latest outcome of a pull, for the Settings panel.
  RunResult? lastResult;
  DateTime? lastResultAt;

  static String _short(Object e) {
    final t = e.toString().replaceAll(RegExp(r'\s+'), ' ');
    return t.length > 140 ? '${t.substring(0, 140)}…' : t;
  }

  Future<void> _applyDeviceConfig(Map<String, dynamic> cfg) async {
    await saveDeviceConfig(db, cfg);
    // The device settings carry the VAT choice with its default applied;
    // it is the opposite of the online `prices_exclude_vat`.
    await LocalPrefs.setPricesExcludeVat(!(cfg['pricesIncludeVat'] as bool? ?? true));
  }

  /// Keeps the cached device settings fresh. A failure never matters here:
  /// the last saved copy stays in use.
  Future<void> _refreshDeviceConfig(String token) async {
    try {
      final resp = await _pullHttp().get(
          Uri.parse('${AppConfig.apiBaseUrl}/api/sync/device-config'),
          headers: {'Authorization': 'Bearer $token'},
          abort: Completer<void>().future,
          label: 'device-config');
      if (resp.statusCode == 200) {
        await _applyDeviceConfig(jsonDecode(resp.body) as Map<String, dynamic>);
      } else {
        TraceLog.log('Sync: device-config answered ${resp.statusCode}');
      }
    } catch (e) {
      TraceLog.log('Sync: device-config failed: $e');
    }
  }

  Future<CombinedAnswer> _fetchCombined(
      String token, Map<String, dynamic> body, Future<void> abort) async {
    try {
      final resp = await _pullHttp().post(
        Uri.parse('${AppConfig.apiBaseUrl}/api/sync/pull'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
        abort: abort,
        label: 'pull',
      );
      if (resp.statusCode == 401) throw const PullUnauthorized();
      if (resp.statusCode == 404) throw const CombinedNotSupported();
      if (resp.statusCode == 429 || resp.statusCode == 503) {
        final wait = SyncSchedule.parseRetryAfter(resp.headers['retry-after']);
        if (wait != null) throw PullRetryAfter(wait);
      }
      if (resp.statusCode != 200) throw PullHttpError(resp.statusCode);
      return CombinedAnswer.parse(jsonDecode(resp.body) as Map<String, dynamic>);
    } on http.RequestAbortedException {
      throw const PullCancelled();
    }
  }

  /// The whole pull as one request (more only while a table has more to
  /// send). Returns null when the server has no such call, so the caller
  /// falls back to the per-table way.
  Future<(RunResult?, int)> _runCombined(String token, bool manual) async {
    _abort = Completer<void>();
    final puller = CombinedPuller(
      db: db,
      freshness: _fresh,
      pageSize: _settings.pageSize,
      fetch: (body, abort) => _fetchCombined(token, body, abort),
      onDeviceConfig: _applyDeviceConfig,
      onProgress: (done, total, step) => progress.value = SyncProgress(done, total, step),
      onCall: (n, asked, skipped, rows) {
        PerfStats.instance.recordPullCall();
        if (LocalPrefs.detailedLogging) {
          TraceLog.log('Sync: call $n asked [${asked.join(', ')}]'
              '${skipped.isEmpty ? '' : ' left out [${skipped.join(', ')}]'}, $rows rows');
        }
      },
    );
    progress.value = SyncProgress(0, kSyncFeeds.length + 1, 'removals');
    try {
      final r = await puller.run(
        manual: manual,
        abort: _abort!.future,
        beforeEachCall: () async {
          if (!manual && ActivityGate.instance.idleFor < _settings.idleNeeded) {
            throw const PullCancelled();
          }
        },
      );
      // Only a real removals check moves the "last check" time and total; an
      // answer of fresh or off leaves them as they were.
      if (r.removalsChecked) await LocalPrefs.recordRemovals(r.removed);
      return (RunResult(RunKind.done, count: r.rows), r.rows);
    } on CombinedNotSupported {
      _combinedBroken = true;
      TraceLog.log('Sync: the server has no combined pull (404), using the per-table pull');
      return (null, 0);
    } on PullCancelled {
      if (LocalPrefs.detailedLogging) TraceLog.log('Sync: pull cancelled (customer active)');
      return (const RunResult(RunKind.customerActive), 0);
    } on PullRetryAfter catch (r) {
      TraceLog.log('Sync: server asked to wait ${r.delay.inSeconds}s');
      _retryAfterOverride = r.delay;
      return (RunResult(RunKind.serverBusy, waitSeconds: r.delay.inSeconds), 0);
    } on PullUnauthorized {
      TraceLog.log('Sync: 401 on the pull, stopping');
      return (const RunResult(RunKind.authStopped), 0);
    } catch (e) {
      TraceLog.log('Sync: pull failed: $e');
      if (e is! PullHttpError) noteNetwork(false); // no answer at all
      final engine = SyncEngine(db: db, fetch: (f, {since, required afterId, required size, required abort}) =>
          throw UnimplementedError());
      for (final f in puller.unfinished) {
        if (f != 'removals') await engine.recordError(f, e.toString());
      }
      return (RunResult(RunKind.failed, detail: _short(e)), 0);
    } finally {
      _abort = null;
    }
  }

  Future<void> _cleanup() async {
    if (!_settings.unpaidCleanup && !_settings.auditCleanup) return;
    try {
      final r = await runOrderCleanup(db, _settings);
      if (r.unpaidDeleted + r.sentDeleted > 0) {
        TraceLog.log('Cleanup: removed ${r.unpaidDeleted} unpaid and ${r.sentDeleted} sent local orders');
      }
    } catch (e) {
      TraceLog.log('Cleanup failed: $e');
    }
  }

  DateTime? _lastStatusAt;
  String? _lastStatusBody;

  /// POST /api/sync/status after a pull or push attempt. Sent when the
  /// numbers changed (at most once a minute), otherwise about every ten
  /// minutes. Carries the last pull time, the last accepted push time and the
  /// counts of orders waiting and failed.
  Future<void> reportStatus() async {
    final token = authService.token;
    if (token == null) return;
    final now = DateTime.now();
    final pulled = await latestPullAt(db);
    final counts = await orderCounts(db);
    final body = jsonEncode({
      if (pulled != null) 'lastPullAt': pulled,
      if (counts.lastPushAt != null) 'lastPushAt': counts.lastPushAt,
      'pendingOrders': counts.pending,
      'failedOrders': counts.dead,
    });
    final last = _lastStatusAt;
    if (last != null &&
        !SyncSchedule.shouldSendStatus(
            changed: body != _lastStatusBody, sinceLastSend: now.difference(last))) {
      return;
    }
    _lastStatusAt = now;
    final client = http.Client();
    try {
      final resp = await client
          .post(Uri.parse('${AppConfig.apiBaseUrl}/api/sync/status'),
              headers: {
                'Authorization': 'Bearer $token',
                'Content-Type': 'application/json',
              },
              body: body)
          .timeout(_settings.requestTimeout);
      if (resp.statusCode == 204) {
        _lastStatusBody = body;
      } else {
        TraceLog.log('Sync: status report answered ${resp.statusCode}');
      }
    } catch (e) {
      TraceLog.log('Sync: status report failed: $e');
    } finally {
      client.close();
    }
  }

  /// Runs the removals step. Returns a result only when the cycle must stop
  /// (not signed in, asked to wait, customer came back); an old server that
  /// does not have the call is simply skipped, and any other failure is
  /// logged without blocking the pull (which would fail the same way if the
  /// server were really down).
  Future<RunResult?> _applyRemovals(String token, bool manual) async {
    _abort = Completer<void>();
    try {
      final removed = await Removals.apply(
        db,
        ({afterId, required size, required abort}) =>
            _fetchRemovals(token, afterId: afterId, size: size, abort: abort),
        abort: _abort!.future,
        pageSize: _settings.pageSize,
        beforeEachPage: () async {
          if (!manual && ActivityGate.instance.idleFor < _settings.idleNeeded) {
            throw const PullCancelled();
          }
        },
      );
      await LocalPrefs.recordRemovals(removed);
    } on PullCancelled {
      if (LocalPrefs.detailedLogging) TraceLog.log('Sync: removals cancelled (customer active)');
      return const RunResult(RunKind.customerActive);
    } on PullRetryAfter catch (r) {
      _retryAfterOverride = r.delay;
      return RunResult(RunKind.serverBusy, waitSeconds: r.delay.inSeconds);
    } on PullUnauthorized {
      TraceLog.log('Sync: 401 on removals, stopping the pull');
      return const RunResult(RunKind.authStopped);
    } on PullHttpError catch (e) {
      TraceLog.log('Sync: removals answered ${e.status}, skipped');
      await LocalPrefs.recordRemovalsProblem(
          (e.status == 404 || e.status == 501) ? 'unsupported' : 'HTTP ${e.status}');
    } catch (e) {
      TraceLog.log('Sync: removals failed: $e');
      await LocalPrefs.recordRemovalsProblem('$e');
    } finally {
      _abort = null;
    }
    return null;
  }

  Future<RemovalsPage> _fetchRemovals(
    String token, {
    int? afterId,
    required int size,
    required Future<void> abort,
  }) async {
    final uri = Uri.parse('${AppConfig.apiBaseUrl}/api/sync/removals').replace(
      queryParameters: {
        if (afterId != null) 'afterId': '$afterId',
        'size': '$size',
      },
    );
    try {
      final resp = await _pullHttp().get(uri,
          headers: {'Authorization': 'Bearer $token'},
          abort: abort,
          label: 'removals');
      if (resp.statusCode == 401) throw const PullUnauthorized();
      if (resp.statusCode == 429 || resp.statusCode == 503) {
        final wait = SyncSchedule.parseRetryAfter(resp.headers['retry-after']);
        if (wait != null) throw PullRetryAfter(wait);
      }
      if (resp.statusCode != 200) throw PullHttpError(resp.statusCode);
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final next = body['next'] as Map<String, dynamic>?;
      return RemovalsPage(
        items: [
          for (final i in (body['items'] as List<dynamic>? ?? []))
            ((i as Map<String, dynamic>)['table'] as String,
                (i['rowId'] as num).toInt()),
        ],
        last: body['last'] as bool? ?? true,
        nextAfterId: (next?['afterId'] as num?)?.toInt() ?? afterId ?? 0,
        resetRequired: body['resetRequired'] as bool? ?? false,
      );
    } on http.RequestAbortedException {
      throw const PullCancelled();
    }
  }

  Future<PullPage> _fetch(
    String token,
    String feed, {
    String? since,
    required int afterId,
    required int size,
    required Future<void> abort,
  }) async {
    final uri = Uri.parse('${AppConfig.apiBaseUrl}/api/sync/$feed').replace(
      queryParameters: {
        if (since != null) 'since': since,
        if (since != null) 'afterId': '$afterId',
        'size': '$size',
      },
    );
    try {
      final resp = await _pullHttp().get(uri,
          headers: {'Authorization': 'Bearer $token'},
          abort: abort,
          label: feed);
      if (resp.statusCode == 401) throw const PullUnauthorized();
      if (resp.statusCode == 429 || resp.statusCode == 503) {
        final wait = SyncSchedule.parseRetryAfter(resp.headers['retry-after']);
        if (wait != null) throw PullRetryAfter(wait);
      }
      if (resp.statusCode != 200) {
        throw PullHttpError(resp.statusCode);
      }
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final next = body['next'] as Map<String, dynamic>?;
      return PullPage(
        items: (body['items'] as List<dynamic>).cast<Map<String, dynamic>>(),
        last: body['last'] as bool,
        nextSince: next?['since'] as String?,
        nextAfterId: (next?['afterId'] as num?)?.toInt() ?? 0,
      );
    } on http.RequestAbortedException {
      throw const PullCancelled();
    }
  }
}

/// Progress of a running pull: [done] steps of [total], now on [step].
class SyncProgress {
  final int done;
  final int total;
  final String step;
  const SyncProgress(this.done, this.total, this.step);
}
