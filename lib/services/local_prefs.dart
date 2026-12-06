import 'dart:convert';
import '../data/catalog/offline_level.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/connection_settings.dart' show CustomConnection;

/// Thin persistence facade — every runtime-configurable service
/// (StoreConfigService, LocaleService,
/// KioskTimerConfig, AuthService) goes through this instead of
/// talking to SharedPreferences directly, so key names live in one place.
///
/// Must be initialized (awaited) before runApp — see main.dart. This
/// exists specifically because self-service devices reboot: a kiosk that
/// loses power and comes back up needs to resume in whatever mode/store/
/// timers it was configured for, not silently revert to defaults. In
/// memory only was fine for a demo running in one sitting; it's not fine
/// for anything meant to survive unattended.
class LocalPrefs {
  LocalPrefs._();
  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static SharedPreferences get _p {
    final prefs = _prefs;
    if (prefs == null) {
      throw StateError(
          'LocalPrefs.init() must be awaited before use — see main.dart');
    }
    return prefs;
  }

  static const _kStoreId = 'waha.store_id';
  static const _kDefaultStoreId = 'waha.default_store_id';
  static const _kLocale = 'waha.locale';
  static const _kAuthToken = 'waha.auth_token';
  static const _kSessionSnapshot = 'waha.session_snapshot';
  static const _kAuthUsername = 'waha.auth_username';
  static const _kAuthPassword = 'waha.auth_password';
  static const _kBeforeWarn = 'waha.kiosk_before_warn_s';
  static const _kBeforeCountdown = 'waha.kiosk_before_countdown_s';
  static const _kAfterWarn = 'waha.kiosk_after_warn_s';
  static const _kAfterCountdown = 'waha.kiosk_after_countdown_s';


  static int? get storeId => _p.getInt(_kStoreId);
  static Future<void> setStoreId(int value) => _p.setInt(_kStoreId, value);

  static Future<void> clearStoreIds() async {
    await _p.remove(_kStoreId);
    await _p.remove(_kDefaultStoreId);
  }

  /// Forgets the cached landing pages' hashes/URLs so the next launch of any
  /// landing page downloads fresh from whichever server is now active.
  static Future<void> clearLandingCacheMeta() async {
    for (final k in _p.getKeys().toList()) {
      if (k.startsWith('waha.landing_hash.') ||
          k.startsWith('waha.landing_res_url.')) {
        await _p.remove(k);
      }
    }
  }

  /// Forgets every value that came from, or was waiting for, the current
  /// server: its config and organization properties, the pull's progress, the
  /// landing page, the store binding, card approvals not yet reported and an
  /// unfinished terminal payment. Used when the app moves to another server.
  /// The device's own choices (connection, language, timers, simulator and
  /// dev tools, Custom Mode, local switches) are kept.
  static Future<void> clearServerData() async {
    const keys = [
      _kStoreId, _kDefaultStoreId, _kSessionSnapshot,
      _kConfigCache, _kOfflineMode, _kOfflineLevel,
      _kSyncTableConfig, _kSyncCheckedAt, _kScanDisabledProducts,
      _kRemoteLoggingEnabled, _kRemoteLogLevel,
      _kAutoRestartEnabled, _kAutoRestartPeriod, _kAutoRestartWait,
      _kRemoteTerminalTimeout, _kHeartbeatMinutes, _kPricesExcludeVat,
      _kTerminalAbortDetection, _kPullAttemptAt, _kPushAttemptAt,
      _kRemovalsLast, _kRemovalsTotal, _kRemovalsAt, _kRemovalsProblem,
      _kLateApprovals, _kPendingTerminalAttempt,
    ];
    for (final k in keys) {
      await _p.remove(k);
    }
    await clearLandingCacheMeta();
  }

  static int? get defaultStoreId => _p.getInt(_kDefaultStoreId);
  static Future<void> setDefaultStoreId(int value) =>
      _p.setInt(_kDefaultStoreId, value);

  static const _kKioskUsername = 'waha.kiosk_username';

  /// Persists the device username only — NOT the PIN. "Waha Rules" (Auth)
  /// forbids storing passwords/PINs locally for any login type; a device
  /// session is now validated on startup via its token (GET
  /// /api/kiosk/auth/me, see AuthService.resolveStartupAuth), never by
  /// replaying a cached PIN.
  static Future<void> setKioskUsernameCache(String username) =>
      _p.setString(_kKioskUsername, username);

  /// Purges the plaintext PIN a device upgrading from an older build may
  /// still have on disk (no getter/setter remains for it — key kept here
  /// as a literal only for this cleanup). Safe and cheap to call on every
  /// kiosk launch, unlike clearKioskCredentials below — this leaves the
  /// harmless username cache alone.
  static Future<void> purgeLegacyKioskPin() => _p.remove('waha.kiosk_pin');

  static Future<void> clearKioskCredentials() async {
    await _p.remove(_kKioskUsername);
    await purgeLegacyKioskPin();
  }

  static String? get locale => _p.getString(_kLocale);
  static Future<void> setLocale(String value) => _p.setString(_kLocale, value);

  /// The customer auth session token — persisted so a login survives an
  /// app restart. Cleared on logout, not just overwritten, since `remove`
  /// and `setString(null)` aren't the same thing in SharedPreferences.
  static String? get authToken => _p.getString(_kAuthToken);
  static Future<void> setAuthToken(String value) =>
      _p.setString(_kAuthToken, value);
  static Future<void> clearAuthToken() async {
    await _p.remove(_kAuthToken);
    // The saved session details belong to that token — they go with it.
    await _p.remove(_kSessionSnapshot);
  }

  /// What the server last said about the signed-in device (ids, store,
  /// permissions), kept so the kiosk can open normally when the server
  /// can't be reached at startup. JSON text; removed with the token.
  static String? get sessionSnapshot => _p.getString(_kSessionSnapshot);
  static Future<void> setSessionSnapshot(String value) =>
      _p.setString(_kSessionSnapshot, value);

  /// No password is cached anymore (Waha Rules, Auth — no credentials
  /// stored locally, any login type): a rejected/expired token means
  /// signing in again by hand, not a silent replay of a saved password.
  /// setAuthCredentials/authUsername/authPassword are gone; this clear
  /// stays, purely to purge the plaintext username/password an app
  /// upgrading from an older build may still have sitting on disk from
  /// before this rule was enforced.
  static Future<void> clearAuthCredentials() async {
    await _p.remove(_kAuthUsername);
    await _p.remove(_kAuthPassword);
  }

  static int? get beforeWarnSeconds => _p.getInt(_kBeforeWarn);
  static int? get beforeCountdownSeconds => _p.getInt(_kBeforeCountdown);
  static int? get afterWarnSeconds => _p.getInt(_kAfterWarn);
  static int? get afterCountdownSeconds => _p.getInt(_kAfterCountdown);

  static Future<void> setTimers({
    required int beforeWarnSeconds,
    required int beforeCountdownSeconds,
    required int afterWarnSeconds,
    required int afterCountdownSeconds,
  }) async {
    await _p.setInt(_kBeforeWarn, beforeWarnSeconds);
    await _p.setInt(_kBeforeCountdown, beforeCountdownSeconds);
    await _p.setInt(_kAfterWarn, afterWarnSeconds);
    await _p.setInt(_kAfterCountdown, afterCountdownSeconds);
  }

  // Dev-tools cluster visibility. Until the operator explicitly shows/hides
  // it (which persists from then on and always wins over this), defaults to
  // whatever this build was compiled with: visible if ENABLE_SIMULATOR=true
  // (that's a dev/test build in the first place — no reason to also make it
  // hunt for a secret 10-tap gesture just to see its own dev tools), hidden
  // otherwise (a real release build, where dev tools should not be casually
  // stumbled into). Reads the dart-define directly rather than importing
  // AppConfig, which itself imports this file.
  static const _kSimDevToolsVisible = 'waha.sim_dev_tools_visible';
  static const _kEnableSimulatorCompileFlag =
      bool.fromEnvironment('ENABLE_SIMULATOR', defaultValue: false);
  static bool get simDevToolsVisible =>
      _p.getBool(_kSimDevToolsVisible) ?? _kEnableSimulatorCompileFlag;
  static Future<void> setSimDevToolsVisible(bool value) =>
      _p.setBool(_kSimDevToolsVisible, value);

  // Whether the Settings screen's "Developer Tools" section has been
  // unlocked (10-tap gesture). Persisted separately from
  // simDevToolsVisible (the floating overlay cluster) so it stays revealed
  // across visits to Settings until explicitly hidden via its own eye
  // button, instead of re-locking every time the screen is rebuilt.
  static const _kDevToolsUnlocked = 'waha.dev_tools_unlocked';
  static bool get devToolsUnlocked => _p.getBool(_kDevToolsUnlocked) ?? false;
  static Future<void> setDevToolsUnlocked(bool value) =>
      _p.setBool(_kDevToolsUnlocked, value);

  // Runtime override that turns on the simulator dev-tools cluster even in a
  // build compiled with ENABLE_SIMULATOR=false, once the operator has
  // already unlocked Settings' Developer Tools panel via the 10-tap gesture.
  // Kept as its own flag (not folded into AppConfig.simulatorAvailable)
  // deliberately — that flag's own doc comment warns it must stay
  // compile-time-only so it can never leak app-wide (e.g. the cart screen's
  // own 10-tap reveal gesture). This override only ever affects whether the
  // SimulatorOverlay widget itself renders, nothing else.
  static const _kSimulatorForceEnabled = 'waha.simulator_force_enabled';
  static bool get simulatorForceEnabled =>
      _p.getBool(_kSimulatorForceEnabled) ?? false;
  static Future<void> setSimulatorForceEnabled(bool value) =>
      _p.setBool(_kSimulatorForceEnabled, value);

  // Footer toast after a successful camera-scan add. Off by default — the
  // scan sound already confirms success, so the toast is opt-in extra
  // feedback rather than something shown to every customer.
  static const _kShowScanSuccessToast = 'waha.show_scan_success_toast';
  static bool get showScanSuccessToast =>
      _p.getBool(_kShowScanSuccessToast) ?? false;
  static Future<void> setShowScanSuccessToast(bool value) =>
      _p.setBool(_kShowScanSuccessToast, value);

  // Cart's bottom nav bar (Home/Cart tabs) is hidden by default in Kiosk mode
  // — the reference design has nothing below the summary card and the
  // Buy&Pay/Cancel buttons there. This is an explicit opt-in to bring it back
  // for a deployment that wants it.
  static const _kShowCartMenuInKiosk = 'waha.show_cart_menu_kiosk';
  static bool get showCartMenuInKiosk =>
      _p.getBool(_kShowCartMenuInKiosk) ?? false;
  static Future<void> setShowCartMenuInKiosk(bool value) =>
      _p.setBool(_kShowCartMenuInKiosk, value);

  // Off by default: the disconnect+reconnect InvoiceScreen runs before every
  // payment (see prepareTerminal) fixed a real stale-connection bug, but on
  // real hardware it's sometimes slow (seconds, occasionally much longer)
  // enough that the cashier cancels out of it before the terminal ever comes
  // back — a lost sale caused by the safeguard itself. Off skips that reset
  // and goes straight to payment; On restores the always-reset behavior as
  // a fallback if skipping it brings back the original stale-connection bug.
  static const _kResetTerminalBeforePayment = 'waha.reset_terminal_before_payment';
  static bool get resetTerminalBeforePayment =>
      _p.getBool(_kResetTerminalBeforePayment) ?? false;
  static Future<void> setResetTerminalBeforePayment(bool value) =>
      _p.setBool(_kResetTerminalBeforePayment, value);

  // On by default: KioskIdleGuard's inactivity-driven redirect-home was
  // suspected as an ongoing source of Navigator-corruption crashes on real
  // hardware (see git history on kiosk_idle_guard.dart), so this defaulted
  // off while that was unconfirmed. Now confirmed working fine on real
  // kiosk hardware — the checkbox stays as a manual fallback in case a
  // specific device needs it disabled again, but the default is trusted.
  static const _kKioskTimersEnabled = 'waha.kiosk_timers_enabled';
  static bool get kioskTimersEnabled =>
      _p.getBool(_kKioskTimersEnabled) ?? true;
  static Future<void> setKioskTimersEnabled(bool value) =>
      _p.setBool(_kKioskTimersEnabled, value);

  // Diagnostic-only, temporary: gates TraceLog (see lib/services/trace_log.dart)
  // and MainActivity.logTrace's native-side writes — false by default, since
  // this shouldn't write to disk forever on every kiosk in the field. Two
  // ways to turn it on: this persisted Settings toggle (works on a device
  // already installed, no rebuild needed), or a `--dart-define=LOGGING=true`
  // build (see main.dart, which seeds this same persisted value from that
  // define on first run — from then on this toggle is the durable control).
  // Remove alongside the rest of the trace-logging system once no longer needed.
  // Last values of the offline properties from /api/config, so the kiosk
  // knows how to behave on start even when the server cannot be reached.
  //
  // The whole /api/config answer is saved after every good fetch (see
  // [saveConfig]); the three properties below read from that saved copy first
  // and fall back to the older single values, so a device saved before the
  // full copy existed still behaves the same.
  static const _kOfflineMode = 'waha.offline_mode'; // legacy true/false
  static const _kOfflineLevel = 'waha.offline_level';

  // Custom Mode: this device's own offline mode, set in Settings. Absent means
  // the device follows the server. Read natively for the log header
  // (LogUploader.kt), so the key must not change.
  static const _kCustomOfflineLevel = 'waha.custom_offline_level';

  /// The mode chosen in Custom Mode, or null when the device follows the server.
  static OfflineLevel? get customOfflineLevel {
    final v = _prefs?.getString(_kCustomOfflineLevel);
    return v == null ? null : OfflineLevel.parse(v);
  }

  static Future<void> setCustomOfflineLevel(OfflineLevel? v) => v == null
      ? _p.remove(_kCustomOfflineLevel)
      : _p.setString(_kCustomOfflineLevel, v.name);

  /// The mode in use: Custom Mode's when it is on, else the server's.
  static OfflineLevel get offlineLevel => customOfflineLevel ?? serverOfflineLevel;

  /// The last known `offline_mode` from the server (off / caching / full).
  static OfflineLevel get serverOfflineLevel {
    final saved = savedConfig;
    if (saved.isNotEmpty) return OfflineLevel.parse(saved['offline_mode']);
    // Safe before the preferences are loaded (tests, early start): off.
    final v = _prefs?.getString(_kOfflineLevel);
    if (v != null) return OfflineLevel.parse(v);
    return (_prefs?.get(_kOfflineMode) == true) ? OfflineLevel.full : OfflineLevel.off;
  }

  static Future<void> setOfflineLevel(OfflineLevel v) =>
      _p.setString(_kOfflineLevel, v.name);

  /// True only for `full`.
  static bool get offlineMode => offlineLevel == OfflineLevel.full;
  static Future<void> setOfflineMode(bool value) =>
      setOfflineLevel(value ? OfflineLevel.full : OfflineLevel.off);

  // The last /api/config answer in full, as JSON. It is the ONE place every
  // property (sync timings, staggering, clean-up, offline mode, VAT label, ...)
  // can be read from when the server cannot be reached. Never overwritten by
  // an empty or failed answer.
  static const _kConfigCache = 'waha.config_cache';
  static Map<String, String> get savedConfig {
    try {
      final raw = _prefs?.getString(_kConfigCache);
      if (raw == null) return const {};
      return (jsonDecode(raw) as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return const {};
    }
  }

  /// Saves a config the server actually returned (never an empty one).
  static Future<void> saveConfig(Map<String, String> config) async {
    if (config.isEmpty) return;
    await _prefs?.setString(_kConfigCache, jsonEncode(config));
  }

  // The server's per-table pull settings and when each table was last fully
  // checked (combined pull). Small text copies, replaced on every answer.
  static const _kSyncTableConfig = 'waha.sync_table_config';
  static String? get syncTableConfig => _prefs?.getString(_kSyncTableConfig);
  static Future<void> setSyncTableConfig(String v) =>
      _p.setString(_kSyncTableConfig, v);
  static const _kSyncCheckedAt = 'waha.sync_checked_at';
  static String? get syncCheckedAt => _prefs?.getString(_kSyncCheckedAt);
  static Future<void> setSyncCheckedAt(String v) =>
      _p.setString(_kSyncCheckedAt, v);

  static const _kScanDisabledProducts = 'waha.scan_disabled_products';
  static bool get scanDisabledProducts {
    final saved = savedConfig;
    if (saved.isNotEmpty) {
      return (saved['scan_disabled_products'] ?? 'false').toLowerCase() == 'true';
    }
    return _prefs?.getBool(_kScanDisabledProducts) ?? false;
  }

  static Future<void> setScanDisabledProducts(bool value) =>
      _p.setBool(_kScanDisabledProducts, value);

  static const _kLoggingEnabled = 'waha.logging_enabled';
  static bool get loggingEnabled => _p.getBool(_kLoggingEnabled) ?? false;
  static Future<void> setLoggingEnabled(bool value) =>
      _p.setBool(_kLoggingEnabled, value);

  // The dashboard's switch: organization property `enable_logging` ("true"
  // turns it on). Only the last value the server actually returned is kept,
  // so an unreachable server never flips it. Logging is on when EITHER this
  // OR the local Settings switch above is on; with both off there are no
  // logs at all (no trace file, no SDK lines, no uploads).
  static const _kRemoteLoggingEnabled = 'waha.remote_logging_enabled';
  static bool get remoteLoggingEnabled =>
      _p.getBool(_kRemoteLoggingEnabled) ?? false;
  static Future<void> setRemoteLoggingEnabled(bool value) =>
      _p.setBool(_kRemoteLoggingEnabled, value);
  // Organization property `Log_Level` (Info / Warn / Error, any case): how
  // much detail goes into the trace log. Default and fallback: warn.
  static const _kRemoteLogLevel = 'waha.remote_log_level';
  static String get remoteLogLevel => _p.getString(_kRemoteLogLevel) ?? 'warn';
  static Future<void> setRemoteLogLevel(String value) =>
      _p.setString(_kRemoteLogLevel, value);
  static bool get detailedLogging => remoteLogLevel == 'info';
  static bool get effectiveLoggingEnabled =>
      loggingEnabled || remoteLoggingEnabled;

  // Scheduled restart of the kiosk app — organization properties
  // `device_auto_restart_enabled`, `device_auto_restart_hours` (default 2) and
  // `device_auto_restart_wait_minutes` (default 3). Only the last values the
  // server actually returned are kept.
  static const _kAutoRestartEnabled = 'waha.auto_restart_enabled';
  static const _kAutoRestartPeriod = 'waha.auto_restart_period_hours';
  static bool get autoRestartEnabled => _p.getBool(_kAutoRestartEnabled) ?? false;
  static Future<void> setAutoRestartEnabled(bool value) =>
      _p.setBool(_kAutoRestartEnabled, value);
  static double get autoRestartPeriodHours =>
      _p.getDouble(_kAutoRestartPeriod) ?? 2.0;
  static Future<void> setAutoRestartPeriodHours(double value) =>
      _p.setDouble(_kAutoRestartPeriod, value);
  static const _kAutoRestartWait = 'waha.auto_restart_wait_minutes';
  static int get autoRestartWaitMinutes => _p.getInt(_kAutoRestartWait) ?? 3;
  static Future<void> setAutoRestartWaitMinutes(int value) =>
      _p.setInt(_kAutoRestartWait, value);

  // Which shortcut buttons show in the simulator cluster — 'home', 'settings',
  // 'camera', 'productScan' (manual barcode entry/cached-code fire),
  // 'browse'. Null (never saved) means "use the default set" rather than
  // "empty" — see SimulatorService for what that default is; not baked in
  // here so the default can evolve without a stale empty list looking
  // identical to an intentional "hide everything" choice.
  static const _kSimPinnedButtons = 'waha.sim_pinned_buttons';
  static List<String>? get simPinnedButtons =>
      _p.getStringList(_kSimPinnedButtons);
  static Future<void> setSimPinnedButtons(List<String> ids) =>
      _p.setStringList(_kSimPinnedButtons, ids);

  // Whether the session-info footer (username/store slug/host/app-mode
  // strip) is showing. A real, persisted setting — toggleable from the
  // simulator cluster's own button AND from a switch in Settings, both
  // reading/writing this same value, not just an in-memory simulator flag.
  // Off by default, same as the other diagnostic-only toggles here.
  static const _kShowSessionFooter = 'waha.show_session_footer';
  static bool get showSessionFooter => _p.getBool(_kShowSessionFooter) ?? false;
  static Future<void> setShowSessionFooter(bool value) =>
      _p.setBool(_kShowSessionFooter, value);

  static const _kSimProductCodes = 'waha.sim_product_codes';
  static List<String> get simProductCodes =>
      _p.getStringList(_kSimProductCodes) ?? [];
  static Future<void> setSimProductCodes(List<String> codes) =>
      _p.setStringList(_kSimProductCodes, codes);

  // How long the Kiosk waits for a card-present terminal (Geidea) response
  // before giving up and cancelling its own session — a client-side
  // watchdog, deliberately kept well under the backend's fixed 90s
  // PENDING→TIMEOUT window (TerminalSessionService.java) so the Kiosk
  // always cancels cleanly before that window can lapse out from under it.
  // Settings screen clamps the value it accepts to enforce that margin.
  static const _kTerminalTimeout = 'waha.terminal_timeout_s';
  static const int defaultTerminalTimeoutSeconds = 60;
  /// The value saved on this device in Settings (ignored while the server
  /// property below is set).
  static int get localTerminalTimeoutSeconds =>
      _p.getInt(_kTerminalTimeout) ?? defaultTerminalTimeoutSeconds;

  // Organization property `terminal_timeout_seconds` — when the server
  // has it, it decides the timeout for every kiosk of the organization and the
  // local Settings value is ignored. Only the last value the server actually
  // returned is kept; absent or unusable means "no override".
  static const _kRemoteTerminalTimeout = 'waha.remote_terminal_timeout_s';
  static int? get remoteTerminalTimeoutSeconds => _p.getInt(_kRemoteTerminalTimeout);
  static Future<void> setRemoteTerminalTimeoutSeconds(int? value) => value == null
      ? _p.remove(_kRemoteTerminalTimeout)
      : _p.setInt(_kRemoteTerminalTimeout, value);

  /// The timeout in force: the server's, if set, else this device's.
  static int get terminalTimeoutSeconds =>
      remoteTerminalTimeoutSeconds ?? localTerminalTimeoutSeconds;
  static Future<void> setTerminalTimeoutSeconds(int value) =>
      _p.setInt(_kTerminalTimeout, value);

  // The card-terminal payment attempt that has been handed to the terminal
  // but has not yet received a final answer, stored as
  // "<time since boot ms>|<boot count>|<ref>" (never the wall clock).
  // Cancelling on screen cannot stop a payment the terminal already has, so
  // a retry started inside the terminal timeout above could put a second
  // purchase on a terminal still busy with the first (see
  // GeideaTerminalBridge.pendingAttemptRemaining). Kept on disk, not in
  // memory, so an app restart or reboot mid-attempt does not wipe it.
  static const _kPendingTerminalAttempt = 'waha.pending_terminal_attempt';
  static String? get pendingTerminalAttempt =>
      _p.getString(_kPendingTerminalAttempt);
  static Future<void> setPendingTerminalAttempt(String? value) => value == null
      ? _p.remove(_kPendingTerminalAttempt)
      : _p.setString(_kPendingTerminalAttempt, value);

  // Organization property `heartbeat_minutes` (0 = off, the default; max 1440):
  // how often an otherwise idle kiosk tells the server it is alive. Only the
  // last value the server actually returned is kept.
  static const _kHeartbeatMinutes = 'waha.heartbeat_minutes';
  static int get heartbeatMinutes => _p.getInt(_kHeartbeatMinutes) ?? 0;
  static Future<void> setHeartbeatMinutes(int value) =>
      _p.setInt(_kHeartbeatMinutes, value);

  // Organization property `prices_exclude_vat` (a missing value means false,
  // so prices include VAT, the default): which kind of unit price the cart
  // labels. In offline mode it comes from the device settings instead
  // (`pricesIncludeVat`, the opposite). Only values the server actually
  // returned are kept; reads are safe before the preferences are loaded.
  static const _kPricesExcludeVat = 'waha.prices_exclude_vat';
  static bool get pricesExcludeVat {
    final saved = savedConfig;
    // A missing key in a saved config is the default: VAT included.
    if (saved.isNotEmpty) {
      return (saved['prices_exclude_vat'] ?? 'false').toLowerCase() == 'true';
    }
    return _prefs?.getBool(_kPricesExcludeVat) ?? false;
  }
  static Future<void> setPricesExcludeVat(bool value) =>
      _p.setBool(_kPricesExcludeVat, value);

  // Server property `allow_coupons_insertion` (missing = false): off keeps the
  // original cart (Cancel + Checkout bars, no coupon button); on shows the new
  // one (round coupon and clear buttons beside a wide Checkout). Read from the
  // saved /api/config answer, so it also holds when the server is unreachable.
  static bool get allowCouponsInsertion =>
      (savedConfig['allow_coupons_insertion'] ?? 'false').toLowerCase() == 'true';

  // Organization property `terminal_abort_detection_enabled` (missing = false):
  // when the terminal reports it finished a payment without a result (code
  // 51, connection closed), end the wait after 3 s instead of the full terminal timeout. Only
  // values the server actually returned are kept.
  static const _kTerminalAbortDetection = 'waha.terminal_abort_detection';
  static bool get terminalAbortDetection => _prefs?.getBool(_kTerminalAbortDetection) ?? false;
  static Future<void> setTerminalAbortDetection(bool value) =>
      _p.setBool(_kTerminalAbortDetection, value);

  // When the last pull / send was tried (even one that found nothing new or
  // failed), as milliseconds since 1970. The offline panels show it next to
  // the "last successful" time, so a quiet pull never looks stale. Kept in
  // the small settings store on purpose (not the database): one value for
  // the whole run, no migration needed.
  static const _kPullAttemptAt = 'waha.pull_attempt_at';
  static const _kPushAttemptAt = 'waha.push_attempt_at';
  static DateTime? _ms(String k) {
    final v = _prefs?.getInt(k);
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  static DateTime? get pullAttemptAt => _ms(_kPullAttemptAt);
  static DateTime? get pushAttemptAt => _ms(_kPushAttemptAt);
  // Safe before the preferences are loaded (tests, early start): then the
  // time is simply not saved.
  static Future<void> setPullAttemptAt(DateTime t) async {
    await _prefs?.setInt(_kPullAttemptAt, t.millisecondsSinceEpoch);
  }

  // Removals step of the pull (rows the server deleted): what the last check
  // removed, the running total, when it ran, and how it ended ('' = fine,
  // 'unsupported' = the server has no such call, anything else = the error).
  static const _kRemovalsLast = 'waha.removals_last';
  static const _kRemovalsTotal = 'waha.removals_total';
  static const _kRemovalsAt = 'waha.removals_at';
  static const _kRemovalsProblem = 'waha.removals_problem';
  static int get removalsLast => _prefs?.getInt(_kRemovalsLast) ?? 0;
  static int get removalsTotal => _prefs?.getInt(_kRemovalsTotal) ?? 0;
  static DateTime? get removalsAt => _ms(_kRemovalsAt);
  static String get removalsProblem => _prefs?.getString(_kRemovalsProblem) ?? '';

  static Future<void> recordRemovals(int removed, {DateTime? at}) async {
    await _prefs?.setInt(_kRemovalsLast, removed);
    await _prefs?.setInt(_kRemovalsTotal, removalsTotal + removed);
    await _prefs?.setInt(
        _kRemovalsAt, (at ?? DateTime.now()).millisecondsSinceEpoch);
    await _prefs?.setString(_kRemovalsProblem, '');
  }

  static Future<void> recordRemovalsProblem(String problem, {DateTime? at}) async {
    await _prefs?.setInt(
        _kRemovalsAt, (at ?? DateTime.now()).millisecondsSinceEpoch);
    await _prefs?.setString(_kRemovalsProblem, problem);
  }

  static Future<void> setPushAttemptAt(DateTime t) async {
    await _prefs?.setInt(_kPushAttemptAt, t.millisecondsSinceEpoch);
  }

  // Late card approvals still to be reported to the server (a JSON list, one
  // entry per payment). Kept on disk so a restart or a lost connection does
  // not drop a charge the kiosk already knows about; see LateApprovalService.
  static const _kLateApprovals = 'waha.late_approvals';
  static List<String> get lateApprovals =>
      _p.getStringList(_kLateApprovals) ?? const [];
  static Future<void> setLateApprovals(List<String> value) => value.isEmpty
      ? _p.remove(_kLateApprovals)
      : _p.setStringList(_kLateApprovals, value);

  // Auto-cache: when on, every code the simulator fires (tap, long-press
  // manual entry, camera-via-simulator) gets appended to simProductCodes
  // automatically, up to simCacheLimit. Off by default — opt-in, since it
  // changes the saved-codes list as a side effect of just using the
  // simulator rather than requiring the explicit editor screen.
  static const _kSimAutoCache = 'waha.sim_auto_cache';
  static bool get simAutoCache => _p.getBool(_kSimAutoCache) ?? false;
  static Future<void> setSimAutoCache(bool value) =>
      _p.setBool(_kSimAutoCache, value);

  static const _kSimCacheLimit = 'waha.sim_cache_limit';
  static int get simCacheLimit => _p.getInt(_kSimCacheLimit) ?? 10;
  static Future<void> setSimCacheLimit(int value) =>
      _p.setInt(_kSimCacheLimit, value);

  // Custom Connection — an explicit override of the project/build default
  // server. The fields are kept while the switch is OFF and change only when
  // the user edits them. Persisted so kiosk devices survive reboots.
  static const _kCustomConnEnabled = 'waha.custom_conn_enabled';
  // Screen factor (UI scaling): 'auto' | 'manual', plus the manual machine.
  static const _kScreenFactorMode = 'waha.screen_factor_mode';
  static const _kScreenFactorMachine = 'waha.screen_factor_machine';
  static String get screenFactorMode =>
      _p.getString(_kScreenFactorMode) ?? 'auto';
  static Future<void> setScreenFactorMode(String v) =>
      _p.setString(_kScreenFactorMode, v);
  static String get screenFactorMachine =>
      _p.getString(_kScreenFactorMachine) ?? 'largeKiosk';
  static Future<void> setScreenFactorMachine(String v) =>
      _p.setString(_kScreenFactorMachine, v);

  static const _kCustomConnScheme = 'waha.custom_conn_scheme';
  static const _kCustomConnHost = 'waha.custom_conn_host';
  static const _kCustomConnPort = 'waha.custom_conn_port';
  static const _kCustomConnBasePath = 'waha.custom_conn_base_path';

  static bool get customConnectionEnabled =>
      _p.getBool(_kCustomConnEnabled) ?? false;
  static Future<void> setCustomConnectionEnabled(bool value) =>
      _p.setBool(_kCustomConnEnabled, value);
  static String get customConnScheme =>
      _p.getString(_kCustomConnScheme) ?? 'http';
  static String get customConnHost => _p.getString(_kCustomConnHost) ?? '';
  static int? get customConnPort => _p.getInt(_kCustomConnPort);
  static String get customConnBasePath =>
      _p.getString(_kCustomConnBasePath) ?? '';

  static Future<void> setCustomConnection(CustomConnection c) async {
    await _p.setString(_kCustomConnScheme, c.scheme);
    await _p.setString(_kCustomConnHost, c.host);
    if (c.port == null) {
      await _p.remove(_kCustomConnPort);
    } else {
      await _p.setInt(_kCustomConnPort, c.port!);
    }
    await _p.setString(_kCustomConnBasePath, c.basePath);
  }

  // Old single-URL setting, read only by the one-time migration.
  static const _kLegacyApiBaseUrl = 'waha.api_base_url';
  static String? get legacyApiBaseUrl => _p.getString(_kLegacyApiBaseUrl);
  static Future<void> clearLegacyApiBaseUrl() => _p.remove(_kLegacyApiBaseUrl);

  // Landing page cache — hash only; HTML bytes live in LandingCache files.
  // Separate key per page (the kiosk uses KIOSK_LANDING).
  static String? landingHash(String pageKey) =>
      _p.getString('waha.landing_hash.$pageKey');
  static Future<void> setLandingHash(String pageKey, String hash) =>
      _p.setString('waha.landing_hash.$pageKey', hash);

  // Resource URL for each landing page key — relative path like
  // /resource/waha/pages/KIOSK_LANDING.html — stored so the WebView can load
  // via loadRequest() on the next cold start without waiting for the API.
  static String? landingResourceUrl(String pageKey) =>
      _p.getString('waha.landing_res_url.$pageKey');
  static Future<void> setLandingResourceUrl(String pageKey, String url) =>
      _p.setString('waha.landing_res_url.$pageKey', url);
}
