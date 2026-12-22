import 'home_tab_helper.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:work_timer/data/models.dart';
import 'package:work_timer/data/timer_store.dart';
import 'package:work_timer/format.dart';
import 'package:work_timer/main.dart';
import 'package:work_timer/preview/fake_timer_repository.dart';
import 'package:work_timer/theme.dart';
import 'package:work_timer/timers/timers_screen.dart';
import 'package:work_timer/widgets/blocks_widgets.dart';
import 'package:work_timer/widgets/form_fields.dart';

const _sizes = {
  'small phone': Size(360, 640),
  'phone': Size(390, 844),
  'short desktop': Size(800, 420),
  'narrow desktop': Size(800, 600),
  'desktop': Size(1280, 800),
};

void main() {
  setUpAll(() => BlocksType.useGoogleFonts = false);

  final noon = DateTime(2026, 12, 11, 12);
  DateTime at(int hour, [int minute = 0]) =>
      DateTime(2026, 12, 11, hour, minute);

  WorkTimer timer({
    DateTime? endsAt,
    List<(DateTime, DateTime?)> sessions = const [],
  }) => WorkTimer(
    id: 't',
    name: 'Reading',
    colorHex: '#8EC5FF',
    endsAt: endsAt,
    sessions: [
      for (final (index, (start, end)) in sessions.indexed)
        TimerSession(
          id: '$index',
          timerId: 't',
          startedAt: start,
          endedAt: end,
        ),
    ],
  );

  group('time before and after expiry', () {
    void expectSplit(WorkTimer timer, int before, int after) {
      expect(timer.beforeExpiryAt(noon), Duration(minutes: before));
      expect(timer.afterExpiryAt(noon), Duration(minutes: after));
      expect(timer.totalAt(noon), Duration(minutes: before + after));
    }

    test('splits a session that was running at the time', () {
      expectSplit(
        timer(
          endsAt: at(10),
          sessions: [
            (at(11), at(11, 5)),
            (at(9, 30), at(10, 20)),
            (at(8), at(8, 15)),
          ],
        ),
        45,
        25,
      );
    });

    test('counts a session that is still running', () {
      expectSplit(timer(endsAt: at(11), sessions: [(at(10), null)]), 60, 60);
    });

    test('is all before without an end time, or until it comes', () {
      for (final endsAt in [null, at(13)]) {
        expectSplit(timer(endsAt: endsAt, sessions: [(at(11), null)]), 60, 0);
      }
    });

    test('a timer expires exactly at its end time', () {
      final ending = timer(endsAt: noon);
      expect(
        ending.isExpiredAt(noon.subtract(const Duration(seconds: 1))),
        isFalse,
      );
      expect(ending.isExpiredAt(noon), isTrue);
      expect(timer().isExpiredAt(noon), isFalse);
    });
  });

  test('labels say when a timer ends or expired', () {
    expect(timerEndLabel(timer(), noon), isNull);
    expect(timerEndLabel(timer(endsAt: at(17)), noon), 'Ends Today, 5:00 PM');
    expect(timerEndLabel(timer(endsAt: at(9)), noon), 'Expired Today, 9:00 AM');
  });

  test('a duration is added to the time of creation', () {
    expect(
      endAfter(noon, days: 1, hours: 2, minutes: 30),
      DateTime(2026, 12, 12, 14, 30),
    );
    expect(endAfter(noon), noon);
  });

  test('resetting keeps the end time', () async {
    final store = TimerStore(
      FakeTimerRepository(
        timers: [
          timer(endsAt: at(17), sessions: [(at(9), at(10))]),
        ],
      ),
    );
    addTearDown(store.dispose);
    await store.load();
    await store.reset({'t'});
    expect(store.timers.single.sessions, isEmpty);
    expect(store.timers.single.endsAt, at(17));
  });

  late DateTime now;

  Future<TimerStore> pump(
    WidgetTester tester,
    Size size,
    List<WorkTimer> timers,
  ) async {
    now = noon;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = TimerStore(
      FakeTimerRepository(timers: timers, clock: () => now),
      clock: () => now,
    );
    addTearDown(store.dispose);
    await tester.pumpWidget(
      WorkTimerApp(
        home: TimersScreen(
          store: store,
          account: const AccountInfo(name: 'Sam', email: 'sam@example.com'),
          onSignOut: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await showTimersTab(tester);
    return store;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final create = find.widgetWithText(PillButton, 'Create timer');
  bool canCreate(WidgetTester tester) =>
      tester.widget<PillButton>(create).onPressed != null;

  Future<void> openForm(WidgetTester tester) async {
    await tap(tester, find.text('New timer'));
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Essay');
    await tester.pumpAndSettle();
  }

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('on $name', () {
      testWidgets('a timer can end after a duration', (tester) async {
        final store = await pump(tester, size, [timer()]);
        await openForm(tester);
        await tap(tester, find.text('Duration'));
        expect(canCreate(tester), isFalse);

        // The end time's fields come after the ones for time already worked.
        await tester.enterText(
          find.widgetWithText(TextField, 'Days').last,
          '1',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Hours').last,
          '2',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Minutes').last,
          '30',
        );
        await tester.pumpAndSettle();
        expect(find.text('Ends Sat, 12th Dec, 2:30 PM'), findsOneWidget);

        await tap(tester, create);
        expect(store.timers.first.name, 'Essay');
        expect(store.timers.first.endsAt, DateTime(2026, 12, 12, 14, 30));
      });

      testWidgets('a timer can end at a date and time', (tester) async {
        final store = await pump(tester, size, [timer()]);
        await openForm(tester);
        await tap(tester, find.text('Date & time'));
        expect(find.text('Ends Today, 2:00 PM'), findsOneWidget);

        await tap(tester, find.widgetWithText(OutlinedPillButton, 'Today'));
        await tester.tap(find.text('20'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(find.text('Ends Sun, 20th Dec, 2:00 PM'), findsOneWidget);

        await tap(tester, create);
        expect(store.timers.first.endsAt, DateTime(2026, 12, 20, 14));
      });

      testWidgets('an expired timer is marked, and splits its time', (
        tester,
      ) async {
        await pump(tester, size, [
          timer(endsAt: at(11), sessions: [(at(9), at(11, 30))]),
        ]);
        expect(find.byType(ExpiredBadge), findsOneWidget);
        expect(find.textContaining('Expired Today, 11:00 AM'), findsOneWidget);

        await tap(tester, find.text('Reading'));
        expect(find.text('02:30:00'), findsOneWidget);
        expect(find.text('Before expiry'), findsOneWidget);
        expect(find.text('02:00:00'), findsOneWidget);
        expect(find.text('After expiry'), findsOneWidget);
        expect(find.text('00:30:00'), findsOneWidget);
      });
    });
  }

  const phone = Size(390, 844);

  testWidgets('no end time is the default', (tester) async {
    final store = await pump(tester, phone, [timer()]);
    await openForm(tester);
    await tap(tester, create);
    expect(store.timers.first.name, 'Essay');
    expect(store.timers.first.endsAt, isNull);
    expect(find.byType(ExpiredBadge), findsNothing);
  });

  testWidgets('an end time that passes while choosing is refused', (
    tester,
  ) async {
    final store = await pump(tester, phone, [timer()]);
    await openForm(tester);
    await tap(tester, find.text('Date & time'));
    now = at(15);
    await tap(tester, create);
    expect(store.timers, hasLength(1));
    expect(find.text('Choose a time in the future.'), findsOneWidget);
    expect(canCreate(tester), isFalse);
  });

  testWidgets('a paused timer is marked as soon as it expires', (tester) async {
    await pump(tester, phone, [timer(endsAt: at(12, 1))]);
    expect(find.byType(ExpiredBadge), findsNothing);
    expect(find.textContaining('Ends Today, 12:01 PM'), findsOneWidget);
    now = at(12, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ExpiredBadge), findsOneWidget);
  });

  testWidgets('an expired timer can still be started', (tester) async {
    await pump(tester, phone, [timer(endsAt: at(11))]);
    await tap(tester, find.text('Reading'));
    await tester.tap(find.byTooltip('Start Reading'));
    await tester.pumpAndSettle();
    now = at(12, 10);
    await tester.pump(const Duration(seconds: 1));
    // The total, and the time after expiry.
    expect(find.text('00:10:00'), findsNWidgets(2));
    expect(find.text('00:00:00'), findsOneWidget);
  });

  testWidgets('time already worked is added as a session before now', (
    tester,
  ) async {
    final store = await pump(tester, const Size(390, 844), []);
    await tap(tester, find.text('Create your first timer'));
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Essay');
    await tester.enterText(find.widgetWithText(TextField, 'Hours').first, '1');
    await tester.enterText(
      find.widgetWithText(TextField, 'Minutes').first,
      '30',
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Adds a session of 1 hour 30 minutes before now.'),
      findsOneWidget,
    );
    await tap(tester, find.widgetWithText(PillButton, 'Create timer'));

    final timer = store.timers.single;
    // Started by "Start now", after the earlier session.
    expect(timer.sessions, hasLength(2));
    final earlier = timer.loggedSessions.single;
    expect(earlier.endedAt, now);
    expect(earlier.lengthAt(now), const Duration(hours: 1, minutes: 30));
    expect(timer.runningSession, isNotNull);
  });
}
