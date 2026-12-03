import 'auto_restart_service.dart';
import 'heartbeat_service.dart';
import 'local_prefs.dart';
import 'trace_log.dart';

/// The organization properties the kiosk reads from the server's public
/// config (`GET /api/config?orgId=`), applied in one place:
///  - `enable_logging`                       (see TraceLog.applyRemoteConfig)
///  - `device_auto_restart_enabled` / `_hours` / `_wait_minutes`
///                                           (see AutoRestartService.applyConfig)
///  - `terminal_timeout_seconds`      (below)
///  - `heartbeat_minutes`                    (see HeartbeatService.applyConfig)
///  - `prices_exclude_vat`                   (below)
///  - `terminal_abort_detection_enabled`     (below)
///
/// An empty config means the request failed: nothing changes, so the last
/// known values stay in force.
class DeviceConfig {
  DeviceConfig._();

  // Same limits as the Settings field: the backend's terminal session lasts
  // 90 s, so an answer later than that could not be confirmed anyway.
  static const minTerminalTimeoutSeconds = 10;
  static const maxTerminalTimeoutSeconds = 80;

  /// `terminal_timeout_seconds`: whole seconds, kept between 10 and 80.
  /// Missing or unusable returns null = no override (the Settings value counts).
  static int? parseTerminalTimeout(String? raw) {
    final v = int.tryParse((raw ?? '').trim());
    if (v == null || v <= 0) return null;
    return v.clamp(minTerminalTimeoutSeconds, maxTerminalTimeoutSeconds);
  }

  static Future<void> applyTerminalTimeout(Map<String, String> config) async {
    if (config.isEmpty) return;
    final v = parseTerminalTimeout(config['terminal_timeout_seconds']);
    if (LocalPrefs.remoteTerminalTimeoutSeconds != v) {
      await LocalPrefs.setRemoteTerminalTimeoutSeconds(v);
    }
  }

  /// `prices_exclude_vat`: `true` means shown prices are without VAT; a missing
  /// key is the default, `false` (VAT included). Empty config = request failed.
  static Future<void> applyPricesExcludeVat(Map<String, String> config) async {
    if (config.isEmpty) return;
    final v = (config['prices_exclude_vat'] ?? 'false').trim().toLowerCase() == 'true';
    if (LocalPrefs.pricesExcludeVat != v) await LocalPrefs.setPricesExcludeVat(v);
  }

  /// `terminal_abort_detection_enabled`: `true` ends a card payment 3 s after
  /// the terminal reports it finished without a result; anything else, or a
  /// missing key, is off (wait the full timeout, as before). Empty config =
  /// request failed: nothing changes.
  static Future<void> applyTerminalAbortDetection(Map<String, String> config) async {
    if (config.isEmpty) return;
    final v = (config['terminal_abort_detection_enabled'] ?? 'false').trim().toLowerCase() == 'true';
    if (LocalPrefs.terminalAbortDetection != v) await LocalPrefs.setTerminalAbortDetection(v);
  }

  /// Applies every property from a config the server actually returned.
  static Future<void> apply(Map<String, String> config) async {
    await TraceLog.applyRemoteConfig(config);
    await AutoRestartService.applyConfig(config);
    await applyTerminalTimeout(config);
    await HeartbeatService.applyConfig(config);
    await applyPricesExcludeVat(config);
    await applyTerminalAbortDetection(config);
  }
}
