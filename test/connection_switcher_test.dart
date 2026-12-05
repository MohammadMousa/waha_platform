import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:waha_kiosk/config/app_config.dart';
import 'package:waha_kiosk/config/connection_settings.dart';
import 'package:waha_kiosk/services/api_client.dart';
import 'package:waha_kiosk/services/connection_switcher.dart';
import 'package:waha_kiosk/services/local_prefs.dart';
import 'package:waha_kiosk/state/auth_service.dart';
import 'package:waha_kiosk/state/order_flow_controller.dart';

/// Minimal stand-in for a Waha backend: /api/config, kiosk login, stores.
Future<HttpServer> fakeServer({required String pin}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    final body = await utf8.decoder.bind(req).join();
    req.response.headers.contentType = ContentType.json;
    switch ('${req.method} ${req.uri.path}') {
      case 'GET /api/config':
        req.response.write('{"appName":"{\\"en\\":\\"Fake\\"}"}');
      case 'POST /api/kiosk/auth/login':
        if ((jsonDecode(body) as Map)['pinCode'] == pin) {
          req.response.write(
              '{"token":"NEW-TOKEN","deviceId":7,"storeId":3,"mode":"KIOSK","permissions":[]}');
        } else {
          req.response.statusCode = 401;
          req.response.write('{"message":"Invalid credentials"}');
        }
      case 'GET /api/stores':
        req.response.write('[]');
      default:
        req.response.statusCode = 404;
        req.response.write('{"message":"nope"}');
    }
    await req.response.close();
  });
  return server;
}

void main() {
  late OrderFlowController order;
  late ApiClient api;
  // Counts the server-data wipes (the real one needs the app's database).
  var wipes = 0;
  Future<void> wipe() async => wipes++;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'waha.kiosk_username': 'old-dev',
      'waha.kiosk_pin': '000000',
    });
    await LocalPrefs.init();
    await AppConfig.connection
        .save(enabled: false, custom: CustomConnection.empty);
    authService.token = 'OLD-TOKEN';
    authService.deviceId = 1;
    api = ApiClient();
    order = OrderFlowController(api);
    wipes = 0;
  });

  test('unreachable server: nothing changes', () async {
    final before = AppConfig.apiBaseUrl;
    final r = await ConnectionSwitcher.apply(
      customEnabled: true,
      custom: const CustomConnection(host: '127.0.0.1', port: 1),
      activeApi: api,
      order: order,
      credentials: const SwitchCredentials('dev', '123456'),
      clearServerData: wipe,
    );
    expect(r.ok, isFalse);
    expect(r.failedStep, 'server');
    expect(wipes, 0);
    expect(AppConfig.apiBaseUrl, before);
    expect(authService.token, 'OLD-TOKEN');
    expect(AppConfig.connection.customEnabled, isFalse);
  });

  test('wrong PIN: server reached but nothing changes', () async {
    final server = await fakeServer(pin: '123456');
    addTearDown(() => server.close(force: true));
    final before = AppConfig.apiBaseUrl;
    final r = await ConnectionSwitcher.apply(
      customEnabled: true,
      custom: CustomConnection(host: '127.0.0.1', port: server.port),
      activeApi: api,
      order: order,
      credentials: const SwitchCredentials('dev', '999999'),
      clearServerData: wipe,
    );
    expect(r.ok, isFalse);
    expect(r.failedStep, 'login');
    expect(wipes, 0);
    expect(AppConfig.apiBaseUrl, before);
    expect(authService.token, 'OLD-TOKEN');
    // Old leftover PIN cache untouched on failure — read via the raw prefs
    // key since LocalPrefs no longer exposes a PIN getter (never cached
    // going forward; this checks a pre-existing value survives, not that a
    // new one gets read/used anywhere).
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('waha.kiosk_pin'), '000000');
  });

  test('success: switches, new token, no credentials stored, fields kept',
      () async {
    final server = await fakeServer(pin: '123456');
    addTearDown(() => server.close(force: true));
    final custom = CustomConnection(host: '127.0.0.1', port: server.port);
    final r = await ConnectionSwitcher.apply(
      customEnabled: true,
      custom: custom,
      activeApi: api,
      order: order,
      credentials: const SwitchCredentials('dev', '123456'),
      clearServerData: wipe,
    );
    expect(r.ok, isTrue, reason: r.message);
    expect(AppConfig.apiBaseUrl, custom.url);
    expect(AppConfig.apiBaseUrlLabel, endsWith('(custom)'));
    expect(r.serverChanged, isTrue);
    expect(wipes, 1);
    expect(authService.token, 'NEW-TOKEN');
    expect(LocalPrefs.authToken, 'NEW-TOKEN');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('waha.kiosk_pin'), isNull);
    expect(prefs.getString('waha.kiosk_username'), isNull);

    // Turning OFF returns to the default and keeps the saved custom fields.
    final saved = AppConfig.connection.custom;
    expect(saved, custom);
    await AppConfig.connection.setEnabled(false);
    expect(AppConfig.connection.custom, custom);
  });

  test('success: the app can open offline right after (saved session)',
      () async {
    final server = await fakeServer(pin: '123456');
    addTearDown(() => server.close(force: true));
    final r = await ConnectionSwitcher.apply(
      customEnabled: true,
      custom: CustomConnection(host: '127.0.0.1', port: server.port),
      activeApi: api,
      order: order,
      credentials: const SwitchCredentials('dev', '123456'),
      clearServerData: wipe,
    );
    expect(r.ok, isTrue, reason: r.message);
    // A restart with the server unreachable: memory is gone, only what was
    // saved on disk is left.
    authService.token = null;
    authService.deviceId = null;
    expect(LocalPrefs.sessionSnapshot, isNotNull);
    expect(await authService.restoreSavedSession(), isTrue);
    expect(authService.token, 'NEW-TOKEN');
    expect(authService.deviceId, 7);
  });

  test('same server: no wipe, no restart', () async {
    final r = await ConnectionSwitcher.apply(
      customEnabled: false,
      custom: CustomConnection.empty,
      activeApi: api,
      order: order,
      clearServerData: wipe,
    );
    expect(r.ok, isTrue);
    expect(r.serverChanged, isFalse);
    expect(wipes, 0);
  });
}
