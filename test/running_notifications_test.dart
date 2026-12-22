import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:work_timer/data/timer_store.dart';
import 'package:work_timer/main.dart';
import 'package:work_timer/mobile/running_notifications.dart';
import 'package:work_timer/preview/fake_timer_repository.dart';
import 'package:work_timer/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => BlocksType.useGoogleFonts = false);

  late List<List<Object?>> synced;
  late int permissionRequests;
  late String? pendingOpen;
  late FakeTimerRepository repository;
  late TimerStore store;
  late GlobalKey<NavigatorState> navigatorKey;
  late RunningNotifications notifications;

  setUp(() async {
    synced = [];
    permissionRequests = 0;
    pendingOpen = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(runningTimersChannel, (call) async {
          switch (call.method) {
            case 'sync':
              synced.add(call.arguments as List<Object?>);
            case 'requestPermission':
              permissionRequests++;
            case 'takePendingOpen':
              return pendingOpen;
          }
          return null;
        });
    repository = FakeTimerRepository.sample();
    store = TimerStore(repository);
    navigatorKey = GlobalKey<NavigatorState>();
    notifications = RunningNotifications(navigatorKey: navigatorKey);
    await store.load();
  });

  tearDown(() {
    notifications.detach();
    store.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(runningTimersChannel, null);
  });

  List<String> ids(List<Object?> payload) => [
    for (final timer in payload.cast<Map<Object?, Object?>>())
      timer['id']! as String,
  ];

  test('shows only running timers, in home page order', () {
    notifications.attach(store);
    expect(ids(synced.last), ['client', 'admin']);

    final client = synced.last.first! as Map<Object?, Object?>;
    expect(client['name'], 'Client website');
    expect(client['colorHex'], BlocksColors.timerColors[0].hex);
    expect(client['loggedMs'], const Duration(minutes: 225).inMilliseconds);
    expect(client['startedAtMs'], isA<int>());
    expect(client['order'], 0);
  });

  test('pausing removes a row, and starting adds one', () async {
    notifications.attach(store);
    await store.toggle(store.timerById('client')!);
    expect(ids(synced.last), ['admin']);

    await store.toggle(store.timerById('deep')!);
    expect(ids(synced.last), ['deep', 'admin']);
  });

  test('sends nothing when only the clock has moved', () {
    notifications.attach(store);
    final before = synced.length;
    store.notifyListeners();
    expect(synced, hasLength(before));
  });

  test('leaves rows alone while loading or when the server fails', () async {
    final loading = TimerStore(FakeTimerRepository.sample());
    addTearDown(loading.dispose);
    notifications.attach(loading);
    await pumpEventQueue();
    expect(synced, isEmpty, reason: 'not loaded yet');
    notifications.detach();
    synced.clear();

    notifications.attach(store);
    final before = synced.length;
    repository.failRequests = true;
    await store.load();
    expect(synced, hasLength(before));
  });

  test('signing out clears every row', () {
    notifications.attach(store);
    notifications.detach();
    expect(synced.last, isEmpty);
  });

  test('asks for permission once, and only when a timer is running', () async {
    final idle = TimerStore(FakeTimerRepository());
    addTearDown(idle.dispose);
    await idle.load();
    notifications.attach(idle);
    expect(permissionRequests, 0);
    notifications.detach();

    notifications.attach(store);
    expect(permissionRequests, 1);
    await store.toggle(store.timerById('client')!);
    expect(permissionRequests, 1);
  });

  test('pausing from a row logs a session', () async {
    notifications.attach(store);
    await notifications.handleCall(const MethodCall('pause', 'client'));

    final timer = store.timerById('client')!;
    expect(timer.isRunning, isFalse);
    expect(timer.loggedSessions, hasLength(3));
    expect(ids(synced.last), ['admin']);
  });

  test('pausing a timer that is already paused just refreshes rows', () async {
    notifications.attach(store);
    await notifications.handleCall(const MethodCall('pause', 'deep'));
    expect(store.timerById('deep')!.isRunning, isFalse);
    expect(ids(synced.last), ['client', 'admin']);
  });

  test('a failed pause reports back, so the row is restored', () async {
    notifications.attach(store);
    repository.failRequests = true;
    await expectLater(
      notifications.handleCall(const MethodCall('pause', 'client')),
      throwsA(anything),
    );
    expect(store.timerById('client')!.isRunning, isTrue);
  });

  test('pausing while signed out reports back', () async {
    await expectLater(
      notifications.handleCall(const MethodCall('pause', 'client')),
      throwsA(anything),
    );
  });

  test('granting permission sends the rows again', () async {
    notifications.attach(store);
    final before = synced.length;
    await notifications.handleCall(const MethodCall('resend'));
    expect(synced, hasLength(before + 1));
  });

  testWidgets('tapping a row opens its timer page', (tester) async {
    await tester.pumpWidget(
      WorkTimerApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('Home')),
      ),
    );
    notifications.attach(store);
    await tester.pump();
    await notifications.handleCall(const MethodCall('openTimer', 'deep'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Deep work'), findsOneWidget);

    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a row tapped while the app was closed opens on launch', (
    tester,
  ) async {
    pendingOpen = 'deep';
    await tester.pumpWidget(
      WorkTimerApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('Home')),
      ),
    );
    notifications.attach(store);
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Deep work'), findsOneWidget);
  });
}
