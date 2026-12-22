import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:work_timer/data/ending_soon.dart';
import 'package:work_timer/data/models.dart';
import 'package:work_timer/data/timer_store.dart';
import 'package:work_timer/desktop/menu_bar_bridge.dart';
import 'package:work_timer/mobile/running_notifications.dart';
import 'package:work_timer/preview/fake_timer_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final noon = DateTime(2026, 12, 11, 12);
  DateTime at(int hour, [int minute = 0]) =>
      DateTime(2026, 12, 11, hour, minute);

  WorkTimer timer(
    String id, {
    DateTime? createdAt,
    DateTime? endsAt,
    bool running = false,
  }) => WorkTimer(
    id: id,
    name: 'Timer $id',
    colorHex: '#8EC5FF',
    createdAt: createdAt,
    endsAt: endsAt,
    sessions: [
      if (running) TimerSession(id: 's$id', timerId: id, startedAt: at(11)),
    ],
  );

  test('a timer is ending soon 90% of the way from creation', () {
    expect(timer('a', createdAt: at(8), endsAt: at(18)).endingSoonAt, at(17));
    expect(timer('a', createdAt: at(8)).endingSoonAt, isNull);
    expect(timer('a', endsAt: at(8)).endingSoonAt, isNull);
    expect(timer('a', createdAt: at(8), endsAt: at(8)).endingSoonAt, isNull);
  });

  test('resetting keeps when a timer is ending soon', () {
    final before = timer('a', createdAt: at(8), endsAt: at(18), running: true);
    expect(before.withSessions(const []).endingSoonAt, at(17));
  });

  test('alerts cover paused and expired timers, but not endless ones', () {
    final alerts = endingSoonAlerts(
      timers: [
        timer('paused', createdAt: at(8), endsAt: at(18)),
        timer('expired', createdAt: at(8), endsAt: at(9), running: true),
        timer('endless', createdAt: at(8), running: true),
      ],
      projects: const [],
      now: noon,
    );
    expect([for (final alert in alerts) alert['id']], ['paused', 'expired']);
    expect(alerts.first, {
      'id': 'paused',
      'kind': 'timer',
      'name': 'Timer paused',
      'atMs': at(17).millisecondsSinceEpoch,
      'endsAtMs': at(18).millisecondsSinceEpoch,
      'endsLabel': 'Fri, 11th Dec, 6:00 PM',
    });
  });

  late Map<String, List<Object?>> sent;
  late FakeTimerRepository repository;

  void listen(MethodChannel channel) {
    sent = {};
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.putIfAbsent(call.method, () => []).add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  TimerStore storeWith(List<WorkTimer> timers) {
    repository = FakeTimerRepository(timers: timers, clock: () => noon);
    final store = TimerStore(repository, clock: () => noon);
    addTearDown(store.dispose);
    return store;
  }

  group('Android', () {
    late RunningNotifications notifications;

    setUp(() {
      listen(runningTimersChannel);
      notifications = RunningNotifications(
        navigatorKey: GlobalKey<NavigatorState>(),
      );
      addTearDown(notifications.detach);
    });

    test('is told of alerts, and asks for permission to show them', () async {
      final store = storeWith([timer('a', createdAt: at(8), endsAt: at(18))]);
      notifications.attach(store);
      expect(sent['syncAlerts'], isNull, reason: 'not loaded yet');
      await store.load();
      expect(sent['syncAlerts']!.last, hasLength(1));
      expect(sent['requestPermission'], hasLength(1));

      await store.delete({'a'});
      expect(sent['syncAlerts']!.last, isEmpty);
    });

    test('is not asked for permission for a timer that has expired', () async {
      final store = storeWith([timer('a', createdAt: at(8), endsAt: at(9))]);
      await store.load();
      notifications.attach(store);
      expect(sent['requestPermission'], isNull);
    });

    test('signing out cancels alerts', () async {
      final store = storeWith([timer('a', createdAt: at(8), endsAt: at(18))]);
      await store.load();
      notifications.attach(store);
      notifications.detach();
      expect(sent['syncAlerts']!.last, isEmpty);
    });

    test('running rows say when they end', () {
      final rows = runningTimersPayload([
        timer('a', createdAt: at(8), endsAt: at(18), running: true),
        timer('b', running: true),
      ], noon);
      expect(rows.first['endsAtMs'], at(18).millisecondsSinceEpoch);
      expect(rows.first['endsLabel'], 'Fri, 11th Dec, 6:00 PM');
      expect(rows.last.containsKey('endsAtMs'), isFalse);
    });
  });

  test('the menu bar is told of alerts and expiry', () async {
    listen(const MethodChannel('work_timer/menu_bar'));
    final bridge = MenuBarBridge(navigatorKey: GlobalKey<NavigatorState>());
    addTearDown(bridge.detach);
    final store = storeWith([
      timer('a', createdAt: at(8), endsAt: at(18)),
      timer('b', createdAt: at(8), endsAt: at(9)),
      timer('c'),
    ]);
    bridge.attach(store);
    Map<Object?, Object?> last() => sent['update']!.last! as Map;
    // Not an empty list, which would forget the pings that have happened.
    expect(last()['alerts'], isNull);

    await store.load();
    expect(last()['alerts'], hasLength(2));
    final timers = (last()['timers']! as List).cast<Map<Object?, Object?>>();
    expect(
      [for (final timer in timers) (timer['endLabel'], timer['expired'])],
      [
        ('Ends Today, 6:00 PM', false),
        ('Expired Today, 9:00 AM', true),
        (null, false),
      ],
    );

    repository.failRequests = true;
    await store.load();
    expect(last()['alerts'], isNull);
  });
}
