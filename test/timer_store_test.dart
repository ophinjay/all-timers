import 'package:flutter_test/flutter_test.dart';
import 'package:work_timer/data/timer_store.dart';
import 'package:work_timer/preview/fake_timer_repository.dart';
import 'package:work_timer/theme.dart';

void main() {
  late FakeTimerRepository repository;
  late TimerStore store;

  setUp(() {
    repository = FakeTimerRepository.sample();
    store = TimerStore(repository);
  });

  tearDown(() => store.dispose());

  test('load fills the list and the summary', () async {
    await store.load();
    expect(store.isLoading, isFalse);
    expect(store.timers, hasLength(4));
    expect(store.summary, '2 running · 4 timers');
  });

  test('pausing logs a session with a start and end time', () async {
    await store.load();
    final before = store.timerById('client')!;
    final started = before.runningSession!.startedAt;
    final loggedBefore = before.loggedSessions.length;

    await store.toggle(before);

    final after = store.timerById('client')!;
    expect(after.isRunning, isFalse);
    expect(after.loggedSessions, hasLength(loggedBefore + 1));
    expect(after.loggedSessions.first.startedAt, started);
    expect(after.loggedSessions.first.endedAt, isNotNull);
  });

  test('starting opens a new session and keeps the old ones', () async {
    await store.load();
    final before = store.timerById('deep')!;
    await store.toggle(before);
    final after = store.timerById('deep')!;
    expect(after.isRunning, isTrue);
    expect(after.loggedSessions, hasLength(before.loggedSessions.length));
  });

  test('several timers can run at once, independently', () async {
    await store.load();
    await store.toggle(store.timerById('deep')!);
    expect(store.timers.where((timer) => timer.isRunning), hasLength(3));
    await store.toggle(store.timerById('client')!);
    expect(store.timerById('deep')!.isRunning, isTrue);
    expect(store.timerById('admin')!.isRunning, isTrue);
  });

  test('a failed toggle throws, changes nothing and clears busy', () async {
    await store.load();
    final timer = store.timerById('deep')!;
    repository.failRequests = true;
    await expectLater(store.toggle(timer), throwsA(anything));
    expect(store.timerById('deep')!.isRunning, isFalse);
    expect(store.isBusy('deep'), isFalse);
  });

  test('a double tap only toggles once', () async {
    await store.load();
    final timer = store.timerById('deep')!;
    await Future.wait([store.toggle(timer), store.toggle(timer)]);
    expect(store.timerById('deep')!.isRunning, isTrue);
  });

  test('new timers take the next palette colour and trim names', () async {
    await store.load();
    await store.create('  Reading  ');
    // The home page shows the newest timer first.
    final added = store.timers.first;
    expect(added.name, 'Reading');
    expect(added.colorHex, BlocksColors.timerColors[0].hex);
    expect(added.isRunning, isFalse);
  });

  test('a failed load keeps showing the timers already there', () async {
    await store.load();
    repository.failRequests = true;
    await store.load();
    expect(store.loadFailed, isTrue);
    expect(store.timers, hasLength(4));
  });

  test('changes from another device trigger a reload', () async {
    await store.load();
    repository.failRequests = false;
    await repository.createTimer(name: 'Other device', colorHex: '#8EC5FF');
    expect(store.timers, hasLength(4));
    repository.notifyRemoteChange();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(store.timers, hasLength(5));
  });

  test('resetting pauses timers and deletes only their sessions', () async {
    await store.load();
    await store.reset({'client', 'deep'});
    for (final id in ['client', 'deep']) {
      final timer = store.timerById(id)!;
      expect(timer.isRunning, isFalse);
      expect(timer.sessions, isEmpty);
      expect(timer.totalAt(store.now), Duration.zero);
      expect(store.isBusy(id), isFalse);
    }
    expect(store.timerById('admin')!.sessions, hasLength(2));
    expect(store.summary, '1 running · 4 timers');
  });

  test('a reset timer can be started again from zero', () async {
    await store.load();
    await store.reset({'client'});
    await store.toggle(store.timerById('client')!);
    expect(store.timerById('client')!.sessions, hasLength(1));
    expect(store.timerById('client')!.isRunning, isTrue);
  });

  test('deleting removes only the given timers', () async {
    await store.load();
    await store.delete({'client', 'deep'});
    expect(store.timers.map((timer) => timer.id), ['admin', 'flutter']);
  });

  test('a failed reset or delete throws and changes nothing', () async {
    await store.load();
    repository.failRequests = true;
    await expectLater(store.reset({'client'}), throwsA(anything));
    await expectLater(store.delete({'client'}), throwsA(anything));
    expect(store.timerById('client')!.sessions, hasLength(3));
    expect(store.timerById('client')!.isRunning, isTrue);
    expect(store.isBusy('client'), isFalse);
  });
}
