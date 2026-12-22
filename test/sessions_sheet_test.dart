import 'home_tab_helper.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:work_timer/data/models.dart';
import 'package:work_timer/data/timer_store.dart';
import 'package:work_timer/main.dart';
import 'package:work_timer/preview/fake_timer_repository.dart';
import 'package:work_timer/theme.dart';
import 'package:work_timer/widgets/blocks_widgets.dart';
import 'package:work_timer/timers/timers_screen.dart';

const _sizes = {
  'small phone': Size(360, 640),
  'phone': Size(390, 844),
  'short desktop': Size(800, 420),
  'narrow desktop': Size(800, 600),
  'medium desktop': Size(1119, 700),
};

void main() {
  setUpAll(() => BlocksType.useGoogleFonts = false);

  final noon = DateTime(2026, 12, 10, 12);

  Future<TimerStore> openTimer(
    WidgetTester tester,
    Size size, {
    int sessions = 3,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = TimerStore(
      FakeTimerRepository(
        clock: () => noon,
        timers: [
          WorkTimer(
            id: 't',
            name: 'Reading',
            colorHex: '#8EC5FF',
            sessions: [
              for (var i = 0; i < sessions; i++)
                TimerSession(
                  id: 's$i',
                  timerId: 't',
                  startedAt: noon.subtract(Duration(minutes: 10 * i + 10)),
                  endedAt: noon.subtract(Duration(minutes: 10 * i + 5)),
                ),
            ],
          ),
        ],
      ),
      clock: () => noon,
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
    await tester.tap(find.text('Reading'));
    await tester.pumpAndSettle();
    return store;
  }

  final newest = find.textContaining('11:50 AM').hitTestable();

  void expectClosed() {
    expect(newest, findsNothing);
    expect(find.byTooltip('Show sessions'), findsOneWidget);
    expect(find.byTooltip('Close sessions'), findsNothing);
  }

  void expectOpen() {
    expect(newest, findsOneWidget);
    expect(find.byTooltip('Close sessions'), findsOneWidget);
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('Sessions'));
    await tester.pumpAndSettle();
    expectOpen();
  }

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('on $name', () {
      testWidgets('sessions start as a tab at the bottom', (tester) async {
        await openTimer(tester, size);
        expectClosed();
        expect(find.text('3 sessions').hitTestable(), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Sessions')).dy,
          greaterThan(size.height - 80),
        );
      });

      testWidgets('a session can be deleted, after confirming', (tester) async {
        final store = await openTimer(tester, size);
        await open(tester);
        // The newest, so the first row.
        await tester.tap(find.byTooltip('Edit session').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete session'));
        await tester.pumpAndSettle();
        expect(find.text('Delete this session?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(store.timerById('t')!.sessions, hasLength(3));

        await tester.tap(find.byTooltip('Edit session').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete session'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('Delete'),
          ),
        );
        await tester.pumpAndSettle();
        expect(store.timerById('t')!.sessions.map((session) => session.id), [
          's1',
          's2',
        ]);
        expect(find.text('2 sessions'), findsOneWidget);
        expect(find.byTooltip('Edit session'), findsNWidgets(2));
      });

      testWidgets('a session can be shortened, and the end follows', (
        tester,
      ) async {
        final store = await openTimer(tester, size);
        await open(tester);
        await tester.tap(find.byTooltip('Edit session').first);
        await tester.pumpAndSettle();
        // 5 minutes long to start with.
        final save = find.widgetWithText(PillButton, 'Save');
        expect(tester.widget<PillButton>(save).onPressed, isNull);
        await tester.enterText(find.widgetWithText(TextField, 'Minutes'), '3');
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        final session = store.timerById('t')!.sessions.first;
        expect(session.startedAt, noon.subtract(const Duration(minutes: 10)));
        expect(session.endedAt, noon.subtract(const Duration(minutes: 7)));
      });

      testWidgets('a longer session moves its start to avoid the future', (
        tester,
      ) async {
        final store = await openTimer(tester, size);
        await open(tester);
        await tester.tap(find.byTooltip('Edit session').first);
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Minutes'), '12');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(PillButton, 'Save'));
        await tester.pumpAndSettle();
        // It can only run to now, so it starts earlier, but not before the
        // previous session ended at 11:45.
        final session = store.timerById('t')!.sessions.first;
        expect(session.endedAt, noon);
        expect(session.startedAt, noon.subtract(const Duration(minutes: 12)));
      });

      testWidgets('a session too long for its gap is refused', (tester) async {
        final store = await openTimer(tester, size);
        await open(tester);
        await tester.tap(find.byTooltip('Edit session').first);
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Minutes'), '30');
        await tester.pumpAndSettle();
        expect(
          find.textContaining('The longest is 15 minutes'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<PillButton>(find.widgetWithText(PillButton, 'Save'))
              .onPressed,
          isNull,
        );
        expect(
          store.timerById('t')!.sessions.first.endedAt,
          noon.subtract(const Duration(minutes: 5)),
        );
      });

      testWidgets('tapping opens it, and the close button closes', (
        tester,
      ) async {
        await openTimer(tester, size);
        await open(tester);
        await tester.tap(find.byTooltip('Close sessions'));
        await tester.pumpAndSettle();
        expectClosed();
      });

      testWidgets('clicking outside closes it, without pressing anything', (
        tester,
      ) async {
        await openTimer(tester, size);
        await open(tester);
        // Over the back button.
        await tester.tapAt(const Offset(40, 30));
        await tester.pumpAndSettle();
        expectClosed();
      });

      testWidgets('swiping up opens it and swiping down closes it', (
        tester,
      ) async {
        await openTimer(tester, size);
        final tab = find.text('Sessions');
        await tester.fling(tab, const Offset(0, -100), 1000);
        await tester.pumpAndSettle();
        expectOpen();
        await tester.fling(tab, const Offset(0, 100), 1000);
        await tester.pumpAndSettle();
        expectClosed();
      });
    });
  }

  const phone = Size(390, 844);

  testWidgets('the sheet follows a slow drag, then settles', (tester) async {
    await openTimer(tester, phone);
    final tab = find.text('Sessions');
    final closedTop = tester.getTopLeft(tab).dy;
    final drag = await tester.startGesture(tester.getCenter(tab));
    await drag.moveBy(const Offset(0, -30));
    await drag.moveBy(const Offset(0, -100));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getTopLeft(tab).dy, lessThan(closedTop - 90));
    // Let go before half way.
    await drag.up();
    await tester.pumpAndSettle();
    expectClosed();
  });

  for (final sessions in [1, 3, 40]) {
    testWidgets('pulling down a list of $sessions closes the sheet', (
      tester,
    ) async {
      await openTimer(tester, phone, sessions: sessions);
      await open(tester);
      await tester.fling(newest, const Offset(0, 300), 1000);
      await tester.pumpAndSettle();
      expectClosed();
    });
  }

  testWidgets('scrolling through the list keeps the sheet open', (
    tester,
  ) async {
    await openTimer(tester, phone, sessions: 40);
    await open(tester);
    await tester.drag(newest, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(newest, findsNothing);
    await tester.dragFrom(const Offset(195, 500), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close sessions'), findsOneWidget);
  });

  testWidgets('back closes the sheet before the page', (tester) async {
    await openTimer(tester, phone);
    await open(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expectClosed();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Timers'), findsOneWidget);
  });

  testWidgets('escape closes the sheet, and space still works', (tester) async {
    final store = await openTimer(tester, const Size(800, 600));
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(store.timerById('t')!.isRunning, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expectClosed();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(store.timerById('t')!.isRunning, isFalse);
  });

  testWidgets('large text fits in the tab', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openTimer(tester, phone);
    expect(find.text('3 sessions').hitTestable(), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('3 sessions')).dy,
      lessThanOrEqualTo(phone.height),
    );
  });

  testWidgets('a session can be deleted beside the timer too', (tester) async {
    final store = await openTimer(tester, const Size(1120, 700));
    await tester.tap(find.byTooltip('Edit session').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete session'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Delete')),
    );
    await tester.pumpAndSettle();
    expect(store.timerById('t')!.sessions.map((session) => session.id), [
      's1',
      's2',
    ]);
  });

  testWidgets('sessions stay beside the timer in a wide window', (
    tester,
  ) async {
    await openTimer(tester, const Size(1120, 700));
    expect(find.byTooltip('Show sessions'), findsNothing);
    expect(newest, findsOneWidget);
  });
}
