import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:waha_kiosk/data/db/app_database.dart';
import 'package:waha_kiosk/data/orders/order_push_service.dart';
import 'package:waha_kiosk/data/sync/sync_settings.dart';

/// The push timer follows sync_push_interval_minutes: the value it starts
/// with, and any new value taken up while a round is waiting.
void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  SyncSettings every(int minutes) => SyncSettings(pushInterval: Duration(minutes: minutes));

  /// Runs [body] with a push service on a fake clock. Each round asks for the
  /// session token once (no token: the round ends there), so [rounds] counts
  /// the rounds that ran.
  void run(int startMinutes,
      void Function(FakeAsync async, OrderPushService push, void Function(int) setMinutes, int Function() rounds) body) {
    fakeAsync((async) {
      var settings = every(startMinutes);
      var rounds = 0;
      final push = OrderPushService.test(
        client: MockClient((_) async => http.Response('', 500)),
        database: db,
        token: () {
          rounds++;
          return null;
        },
        now: () => DateTime.utc(2026, 12, 5).add(async.elapsed),
      );
      push.start(db, settings: () => settings);
      body(async, push, (m) {
        settings = every(m);
        push.settingsChanged();
      }, () => rounds);
      push.stop();
    });
  }

  test('the first round waits the interval it starts with', () {
    run(10, (async, push, setMinutes, rounds) {
      async.elapse(const Duration(minutes: 9, seconds: 59));
      expect(rounds(), 0, reason: 'not the built-in 3 minutes');
      async.elapse(const Duration(seconds: 1));
      expect(rounds(), 1);
      async.elapse(const Duration(minutes: 10));
      expect(rounds(), 2);
    });
  });

  test('a longer interval taken up mid-round counts the time already passed', () {
    run(3, (async, push, setMinutes, rounds) {
      async.elapse(const Duration(minutes: 2));
      setMinutes(10);
      async.elapse(const Duration(minutes: 7, seconds: 59));
      expect(rounds(), 0, reason: 'the 3-minute round was moved to 10');
      async.elapse(const Duration(seconds: 1));
      expect(rounds(), 1, reason: '10 minutes after the round began');
      async.elapse(const Duration(minutes: 10));
      expect(rounds(), 2);
    });
  });

  test('a shorter interval taken up mid-round ends the round earlier', () {
    run(10, (async, push, setMinutes, rounds) {
      async.elapse(const Duration(minutes: 2));
      setMinutes(3);
      async.elapse(const Duration(seconds: 59));
      expect(rounds(), 0);
      async.elapse(const Duration(seconds: 1));
      expect(rounds(), 1, reason: '3 minutes after the round began');
      async.elapse(const Duration(minutes: 3));
      expect(rounds(), 2);
    });
  });

  test('a shorter interval that is already over runs the round now', () {
    run(10, (async, push, setMinutes, rounds) {
      async.elapse(const Duration(minutes: 5));
      setMinutes(3);
      async.elapse(Duration.zero);
      expect(rounds(), 1);
      async.elapse(const Duration(minutes: 3));
      expect(rounds(), 2);
    });
  });

  test('opened offline: the start value is kept until new settings arrive', () {
    // The sync service starts the timer with the saved interval (here 10);
    // when the server answers later with 5, the waiting round follows it.
    run(10, (async, push, setMinutes, rounds) {
      async.elapse(const Duration(minutes: 4));
      expect(rounds(), 0);
      setMinutes(5);
      async.elapse(const Duration(seconds: 59));
      expect(rounds(), 0);
      async.elapse(const Duration(seconds: 1));
      expect(rounds(), 1, reason: '5 minutes after the round began');
    });
  });

  test('the same interval again changes nothing', () {
    run(10, (async, push, setMinutes, rounds) {
      async.elapse(const Duration(minutes: 6));
      setMinutes(10);
      async.elapse(const Duration(minutes: 3, seconds: 59));
      expect(rounds(), 0);
      async.elapse(const Duration(seconds: 1));
      expect(rounds(), 1);
    });
  });

  test('a stopped timer is not started again by new settings', () {
    run(10, (async, push, setMinutes, rounds) {
      push.stop();
      setMinutes(3);
      async.elapse(const Duration(minutes: 30));
      expect(rounds(), 0);
    });
  });
}
