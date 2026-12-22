import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:work_timer/data/timer_store.dart';
import 'package:work_timer/desktop/menu_bar_bridge.dart';
import 'package:work_timer/main.dart';
import 'package:work_timer/preview/fake_timer_repository.dart';
import 'package:work_timer/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => BlocksType.useGoogleFonts = false);

  late List<Map<Object?, Object?>> sent;
  late FakeTimerRepository repository;
  late TimerStore store;
  late GlobalKey<NavigatorState> navigatorKey;
  late MenuBarBridge bridge;

  setUp(() async {
    sent = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('work_timer/menu_bar'), (
          call,
        ) async {
          if (call.method == 'update') {
            sent.add(call.arguments as Map<Object?, Object?>);
          }
          return null;
        });
    repository = FakeTimerRepository.sample();
    store = TimerStore(repository);
    navigatorKey = GlobalKey<NavigatorState>();
    bridge = MenuBarBridge(navigatorKey: navigatorKey);
    await store.load();
  });

  tearDown(() {
    bridge.detach();
    store.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('work_timer/menu_bar'),
          null,
        );
  });

  List<Object?> timersIn(Map<Object?, Object?> state) =>
      state['timers']! as List<Object?>;

  Map<Object?, Object?> timerIn(Map<Object?, Object?> state, String id) =>
      timersIn(state)
          .cast<Map<Object?, Object?>>()
          .firstWhere((timer) => timer['id'] == id);

  test('starts signed out', () {
    expect(sent.single, {'signedIn': false});
  });

  test('sends every timer once signed in', () {
    bridge.attach(store);
    final state = sent.last;
    expect(state['signedIn'], isTrue);
    expect(state['summary'], '2 running · 4 timers');
    expect(timersIn(state), hasLength(4));

    final running = timerIn(state, 'client');
    expect(running['name'], 'Client website');
    expect(running['startedAtMs'], isNotNull);
    expect(running['colorHex'], BlocksColors.timerColors[0].hex);

    final paused = timerIn(state, 'deep');
    expect(paused['startedAtMs'], isNull);
    expect(paused['loggedMs'], const Duration(minutes: 80).inMilliseconds);
  });

  test('a running timer only counts finished sessions as logged', () {
    bridge.attach(store);
    // The sample's running session is left out: the panel adds it as it ticks.
    expect(
      timerIn(sent.last, 'client')['loggedMs'],
      const Duration(minutes: 225).inMilliseconds,
    );
  });

  test('sends nothing when only the clock has moved', () {
    bridge.attach(store);
    final before = sent.length;
    // The store notifies each second while a timer runs.
    store.notifyListeners();
    expect(sent, hasLength(before));
  });

  test('starting and pausing from the panel logs a session', () async {
    bridge.attach(store);
    await bridge.handleCall(const MethodCall('toggle', 'client'));

    final timer = store.timerById('client')!;
    expect(timer.isRunning, isFalse);
    expect(timer.loggedSessions, hasLength(3));
    expect(timerIn(sent.last, 'client')['startedAtMs'], isNull);

    await bridge.handleCall(const MethodCall('toggle', 'client'));
    expect(store.timerById('client')!.isRunning, isTrue);
    expect(timerIn(sent.last, 'client')['startedAtMs'], isNotNull);
  });

  test('a failed toggle shows an error, and the next one clears it', () async {
    bridge.attach(store);
    repository.failRequests = true;
    await bridge.handleCall(const MethodCall('toggle', 'deep'));
    expect(sent.last['error'], contains("Couldn't start Deep work"));

    repository.failRequests = false;
    await bridge.handleCall(const MethodCall('toggle', 'deep'));
    expect(sent.last['error'], isNull);
    expect(store.timerById('deep')!.isRunning, isTrue);
  });

  test('refresh reloads the timers', () async {
    bridge.attach(store);
    await repository.createTimer(name: 'From phone', colorHex: '#8EC5FF');
    await bridge.handleCall(const MethodCall('refresh'));
    expect(timersIn(sent.last), hasLength(5));
  });

  test(
    'opening the panel resends the state, even if nothing changed',
    () async {
      bridge.attach(store);
      final before = sent.length;
      await bridge.handleCall(const MethodCall('refresh'));
      expect(sent.length, greaterThan(before));
    },
  );

  test('an undelivered update is sent again next time', () async {
    final channel = const MethodChannel('work_timer/menu_bar');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    // Nothing is listening yet, as when the panel isn't ready.
    messenger.setMockMethodCallHandler(channel, null);
    bridge.attach(store);
    await pumpEventQueue();

    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.add(call.arguments as Map<Object?, Object?>);
      return null;
    });
    final before = sent.length;
    store.notifyListeners();
    await pumpEventQueue();
    expect(sent, hasLength(before + 1));
    expect(sent.last['signedIn'], isTrue);
  });

  test('unknown timers and signed-out requests are ignored', () async {
    await bridge.handleCall(const MethodCall('toggle', 'client'));
    await bridge.handleCall(const MethodCall('openTimer', 'client'));
    bridge.attach(store);
    await bridge.handleCall(const MethodCall('toggle', 'missing'));
    expect(store.timerById('client')!.isRunning, isTrue);
  });

  test('signing out clears the panel', () {
    bridge.attach(store);
    bridge.detach();
    expect(sent.last, {'signedIn': false});
    store.notifyListeners();
    expect(sent.last, {'signedIn': false});
  });

  testWidgets('clicking a timer opens its page, replacing any open page', (
    tester,
  ) async {
    bridge.attach(store);
    await tester.pumpWidget(
      WorkTimerApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('Home')),
      ),
    );

    await bridge.handleCall(const MethodCall('openTimer', 'deep'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Deep work'), findsOneWidget);

    await bridge.handleCall(const MethodCall('openTimer', 'client'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Client website'), findsOneWidget);
    expect(find.text('Deep work'), findsNothing);

    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Home'), findsOneWidget);
  });
}
