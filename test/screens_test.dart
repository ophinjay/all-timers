import 'home_tab_helper.dart';

import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:work_timer/auth/google_sign_in.dart';
import 'package:work_timer/auth/sign_in_screen.dart';
import 'package:work_timer/data/models.dart';
import 'package:work_timer/data/timer_store.dart';
import 'package:work_timer/main.dart';
import 'package:work_timer/preview/fake_timer_repository.dart';
import 'package:work_timer/theme.dart';
import 'package:work_timer/timers/timers_screen.dart';
import 'package:work_timer/widgets/blocks_widgets.dart';

const _sizes = {
  'small phone': Size(360, 640),
  'phone': Size(390, 844),
  'desktop': Size(1280, 800),
  'narrow desktop': Size(800, 600),
  'short desktop': Size(800, 420),
  'medium desktop': Size(1119, 700),
  'side by side desktop': Size(1120, 700),
};

const _account = AccountInfo(name: 'Sam Rivera', email: 'sam@example.com');

void main() {
  setUpAll(() => BlocksType.useGoogleFonts = false);

  void useSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<TimerStore> pumpTimers(
    WidgetTester tester,
    FakeTimerRepository repository, {
    Future<void> Function()? onSignOut,
  }) async {
    final store = TimerStore(repository);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      WorkTimerApp(
        home: TimersScreen(
          store: store,
          account: _account,
          onSignOut: onSignOut ?? () async {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await showTimersTab(tester);
    return store;
  }

  /// Brings the sessions into view, where they start out in a tab.
  Future<void> showSessions(WidgetTester tester) async {
    final tab = find.byTooltip('Show sessions');
    if (tab.evaluate().isEmpty) return;
    await tester.tap(tab);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('fits on $name', () {
      testWidgets('sign-in, all stages', (tester) async {
        useSize(tester, size);
        final errors = StreamController<Object>.broadcast();
        final pending = Completer<SignInResult>();
        addTearDown(errors.close);
        await tester.pumpWidget(
          WorkTimerApp(
            home: SignInScreen(
              onContinueWithGoogle: () => pending.future,
              authErrors: errors.stream,
            ),
          ),
        );
        expect(find.text('Continue with Google'), findsOneWidget);

        await tester.ensureVisible(find.text('Continue with Google'));
        await tester.pump();
        await tester.tap(find.text('Continue with Google'));
        await tester.pump();
        expect(
          find.text(
            size.width >= wideLayoutWidth
                ? 'Finish signing in'
                : 'Signing you in',
          ),
          findsOneWidget,
        );

        errors.add('cancelled');
        await tester.pump();
        expect(find.textContaining("didn't finish"), findsOneWidget);
        expect(find.text('Continue with Google'), findsOneWidget);
      });

      testWidgets('timer list and timer page', (tester) async {
        useSize(tester, size);
        await pumpTimers(tester, FakeTimerRepository.sample());
        expect(find.text('Client website'), findsOneWidget);

        await tester.tap(find.text('Client website'));
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        expect(find.text('Sessions'), findsOneWidget);
        expect(find.textContaining('This session'), findsOneWidget);
        expect(find.text('Running'), findsNothing);
      });

      testWidgets('new account', (tester) async {
        useSize(tester, size);
        await pumpTimers(tester, FakeTimerRepository());
        expect(find.text('Welcome, Sam'), findsOneWidget);
        expect(find.text('Create your first timer'), findsOneWidget);
      });

      testWidgets('long names and very long totals', (tester) async {
        useSize(tester, size);
        final repository = FakeTimerRepository();
        await repository.createTimer(
          name: 'A timer with a really long name ' * 2,
          colorHex: '#FF8A66',
        );
        final store = await pumpTimers(tester, repository);
        final timer = store.timers.single;
        await repository.startTimer(timer.id);
        await store.load();
        await tester.pump();
        await tester.tap(find.textContaining('A timer with').first);
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
      });
    });
  }

  testWidgets('a new timer can be created and started', (tester) async {
    useSize(tester, const Size(390, 844));
    final store = await pumpTimers(tester, FakeTimerRepository());

    await tester.tap(find.text('Create your first timer'));
    await tester.pumpAndSettle();

    final create = find.widgetWithText(FilledButton, 'Create timer');
    expect(tester.widget<FilledButton>(create).onPressed, isNull);

    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Reading');
    await tester.pump();
    await tester.tap(create);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(store.timers.single.name, 'Reading');
    expect(find.text('Reading'), findsOneWidget);

    expect(store.timers.single.isRunning, isTrue);
    expect(find.byTooltip('Pause Reading'), findsOneWidget);
  });

  Future<void> fillInNewTimer(WidgetTester tester) async {
    await tester.tap(find.text('New timer'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Reading');
    await tester.pump();
  }

  Future<void> createTimer(WidgetTester tester) async {
    final create = find.widgetWithText(FilledButton, 'Create timer');
    await tester.ensureVisible(create);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(create);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets('a new timer can be left paused on $name', (tester) async {
      useSize(tester, size);
      final store = await pumpTimers(tester, FakeTimerRepository.sample());
      await fillInNewTimer(tester);
      final startNow = find.widgetWithText(CheckboxListTile, 'Start now');
      expect(tester.widget<CheckboxListTile>(startNow).value, isTrue);

      await tester.ensureVisible(startNow);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await tester.tap(startNow);
      await tester.pump();
      await createTimer(tester);
      expect(store.timers.first.name, 'Reading');
      expect(store.timers.first.sessions, isEmpty);
    });
  }

  testWidgets('a new timer that cannot start is still created, once', (
    tester,
  ) async {
    useSize(tester, const Size(390, 844));
    final repository = FakeTimerRepository.sample()..failStarts = true;
    final store = await pumpTimers(tester, repository);
    await fillInNewTimer(tester);
    await createTimer(tester);
    expect(find.text('Create timer'), findsNothing);
    expect(
      find.textContaining("Created Reading, but couldn't start it"),
      findsOneWidget,
    );
    expect(store.timers, hasLength(5));
    expect(store.timers.first.isRunning, isFalse);
  });

  testWidgets('pausing on the timer page logs a session there', (tester) async {
    useSize(tester, const Size(390, 844));
    final store = await pumpTimers(tester, FakeTimerRepository.sample());

    await tester.tap(find.text('Client website'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('2 sessions'), findsOneWidget);

    await tester.tap(find.byTooltip('Pause Client website'));
    await tester.pump();
    await tester.pump();

    expect(find.text('3 sessions'), findsOneWidget);
    expect(find.text('Start to begin a new session'), findsOneWidget);
    expect(find.text('Paused'), findsNothing);
    expect(store.timerById('client')!.isRunning, isFalse);
  });

  testWidgets('the timer keeps counting on its page', (tester) async {
    useSize(tester, const Size(1280, 800));
    var now = DateTime(2026, 12, 10, 12);
    final repository = FakeTimerRepository(clock: () => now);
    await repository.createTimer(name: 'Ticking', colorHex: '#FF8A66');
    final store = TimerStore(repository, clock: () => now);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      WorkTimerApp(
        home: TimersScreen(
          store: store,
          account: _account,
          onSignOut: () async {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await showTimersTab(tester);
    await tester.tap(find.byTooltip('Start Ticking'));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('Ticking'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('00:00:00'), findsOneWidget);

    now = now.add(const Duration(seconds: 65));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('00:01:05'), findsOneWidget);
    expect(find.text('This session 00:01:05'), findsOneWidget);
  });

  testWidgets('a timer keeps its colour when paused', (tester) async {
    useSize(tester, const Size(390, 844));
    final store = await pumpTimers(tester, FakeTimerRepository.sample());
    Color tileColor() => tester
        .widget<Material>(
          find
              .ancestor(
                of: find.text('Client website'),
                matching: find.byType(Material),
              )
              .first,
        )
        .color!;
    final running = tileColor();
    expect(running, BlocksColors.timerColors[0].bright);

    await tester.tap(find.byTooltip('Pause Client website'));
    await tester.pump();
    await tester.pump();

    expect(store.timerById('client')!.isRunning, isFalse);
    expect(tileColor(), running);
  });

  testWidgets('the home page has no today bar', (tester) async {
    useSize(tester, const Size(1280, 800));
    await pumpTimers(tester, FakeTimerRepository.sample());
    expect(find.byType(TodayStrip), findsNothing);
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets('space starts and pauses the timer page on $name', (
      tester,
    ) async {
      useSize(tester, size);
      final store = await pumpTimers(tester, FakeTimerRepository.sample());
      await tester.tap(find.text('Client website'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      await tester.pump();
      expect(store.timerById('client')!.isRunning, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      await tester.pump();
      expect(store.timerById('client')!.isRunning, isTrue);
    });
  }

  testWidgets('holding space only toggles once', (tester) async {
    useSize(tester, const Size(1280, 800));
    final store = await pumpTimers(tester, FakeTimerRepository.sample());
    await tester.tap(find.text('Client website'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump();
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();

    expect(store.timerById('client')!.isRunning, isFalse);
  });

  testWidgets('space does nothing on the home page', (tester) async {
    useSize(tester, const Size(1280, 800));
    final store = await pumpTimers(tester, FakeTimerRepository.sample());
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump();
    expect(store.timerById('client')!.isRunning, isTrue);
    expect(store.timerById('deep')!.isRunning, isFalse);
  });

  group('sign-in results', () {
    Future<void> start(
      WidgetTester tester,
      Future<SignInResult> Function() onContinue,
    ) async {
      useSize(tester, const Size(1280, 800));
      await tester.pumpWidget(
        WorkTimerApp(
          home: SignInScreen(
            onContinueWithGoogle: onContinue,
            authErrors: const Stream.empty(),
          ),
        ),
      );
      await tester.tap(find.text('Continue with Google'));
      await tester.pump();
    }

    testWidgets('closing the window returns to sign-in with no error', (
      tester,
    ) async {
      await start(tester, () async => SignInResult.cancelled);
      await tester.pump();
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.textContaining("didn't finish"), findsNothing);
    });

    testWidgets('a failure shows the error and lets you retry', (tester) async {
      await start(tester, () async => SignInResult.failed);
      await tester.pump();
      expect(find.textContaining("didn't finish"), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
    });

    testWidgets('success keeps waiting until signed in', (tester) async {
      await start(tester, () async => SignInResult.signedIn);
      await tester.pump();
      expect(find.text('Finish signing in'), findsOneWidget);
    });

    testWidgets('a result after pressing Cancel is ignored', (tester) async {
      final pending = Completer<SignInResult>();
      await start(tester, () => pending.future);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(find.text('Continue with Google'), findsOneWidget);

      pending.complete(SignInResult.failed);
      await tester.pump();
      expect(find.textContaining("didn't finish"), findsNothing);
    });
  });

  group('desktop timer page layout', () {
    Future<void> openTimer(WidgetTester tester, Size size) async {
      useSize(tester, size);
      await pumpTimers(tester, FakeTimerRepository.sample());
      await tester.tap(find.text('Client website'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    }

    testWidgets('puts sessions in a tab under the timer in a narrower window', (
      tester,
    ) async {
      await openTimer(tester, const Size(800, 600));
      final clockBottom = tester
          .getBottomLeft(find.textContaining('This session'))
          .dy;
      expect(
        tester.getTopLeft(find.text('Sessions')).dy,
        greaterThan(clockBottom),
      );
    });

    testWidgets('puts sessions beside the timer in a wider window', (
      tester,
    ) async {
      await openTimer(tester, const Size(1280, 800));
      final clockRight = tester
          .getTopRight(find.textContaining('This session'))
          .dx;
      expect(
        tester.getTopLeft(find.text('Sessions')).dx,
        greaterThan(clockRight),
      );
    });

    for (final width in [800.0, 1119.0, 1120.0, 1280.0]) {
      testWidgets('keeps table labels on one line at width $width', (
        tester,
      ) async {
        await openTimer(tester, Size(width, 700));
        await showSessions(tester);
        for (final label in ['Day', 'Start', 'End', 'Sessions']) {
          final style = tester.widget<Text>(find.text(label)).style!;
          expect(
            tester.getSize(find.text(label)).height,
            lessThanOrEqualTo(style.fontSize! * style.height! + 1),
            reason: label,
          );
        }
      });
    }
  });

  group('sessions', () {
    for (final MapEntry(key: name, value: size) in _sizes.entries) {
      testWidgets('tapping a row colours its timeline bar on $name', (
        tester,
      ) async {
        useSize(tester, size);
        final noon = DateTime(2026, 12, 10, 12);
        TimerSession session(String id, int hour) => TimerSession(
          id: id,
          timerId: 't',
          startedAt: DateTime(2026, 12, 10, hour),
          endedAt: DateTime(2026, 12, 10, hour, 30),
        );
        final store = TimerStore(
          FakeTimerRepository(
            clock: () => noon,
            timers: [
              WorkTimer(
                id: 't',
                name: 'Coloured',
                colorHex: '#8EC5FF',
                sessions: [session('late', 10), session('early', 8)],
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
              account: _account,
              onSignOut: () async {},
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        await showTimersTab(tester);
        await tester.tap(find.text('Coloured'));
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        await showSessions(tester);

        Color barColor(String id) => tester
            .widget<ColoredBox>(
              find.descendant(
                of: find.byKey(ValueKey('today-bar-$id')),
                matching: find.byType(ColoredBox),
              ),
            )
            .color;
        final timerColor = BlocksColors.forHex('#8EC5FF').bright;
        expect(barColor('early'), BlocksColors.ink);

        Future<void> tapRow(String time) async {
          final row = find.textContaining(time).first;
          await tester.ensureVisible(row);
          await tester.pumpAndSettle(const Duration(milliseconds: 50));
          await tester.tap(row);
          await tester.pump();
        }

        await tapRow('8:00 AM');
        expect(barColor('early'), timerColor);
        expect(barColor('late'), BlocksColors.ink);

        // Selecting another row moves the colour to its bar.
        await tapRow('10:00 AM');
        expect(barColor('early'), BlocksColors.ink);
        expect(barColor('late'), timerColor);

        // Tapping the selected row clears it.
        await tapRow('10:00 AM');
        expect(barColor('late'), BlocksColors.ink);
      });
    }

    double rowTop(WidgetTester tester, String time) =>
        tester.getTopLeft(find.textContaining(time).first).dy;

    testWidgets('are newest first and can be sorted oldest first', (
      tester,
    ) async {
      useSize(tester, const Size(390, 844));
      await pumpTimers(tester, FakeTimerRepository.sample());
      await tester.tap(find.text('Client website'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await showSessions(tester);

      final today = find.text('Today');
      expect(find.text('Newest first'), findsOneWidget);
      final newestFirstTop = tester.getTopLeft(today.last).dy;

      await tester.tap(find.text('Newest first'));
      await tester.pump();

      expect(find.text('Oldest first'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Today').last).dy,
        greaterThan(newestFirstTop),
      );
    });

    testWidgets('hovering a timeline bar scrolls its row into view', (
      tester,
    ) async {
      useSize(tester, const Size(1280, 800));
      final noon = DateTime(2026, 12, 10, 20);
      final repository = FakeTimerRepository(
        clock: () => noon,
        timers: [
          WorkTimer(
            id: 'busy',
            name: 'Busy',
            colorHex: '#FF8A66',
            sessions: [
              for (var i = 0; i < 40; i++)
                TimerSession(
                  id: 's$i',
                  timerId: 'busy',
                  startedAt: DateTime(2026, 12, 10, 8, 15 * i),
                  endedAt: DateTime(2026, 12, 10, 8, 15 * i + 10),
                ),
            ],
          ),
        ],
      );
      final store = TimerStore(repository, clock: () => noon);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        WorkTimerApp(
          home: TimersScreen(
            store: store,
            account: _account,
            onSignOut: () async {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await showTimersTab(tester);
      await tester.tap(find.text('Busy'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));

      // The oldest session starts off the bottom of the panel.
      expect(rowTop(tester, '8:00 AM'), greaterThan(800));

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('today-bar-s0'))),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 50));

      expect(rowTop(tester, '8:00 AM'), inInclusiveRange(0, 800));
    });
  });

  testWidgets('a failed start shows a message', (tester) async {
    useSize(tester, const Size(390, 844));
    final repository = FakeTimerRepository.sample();
    await pumpTimers(tester, repository);
    repository.failRequests = true;

    await tester.tap(find.byTooltip('Start Deep work'));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining("Couldn't start Deep work"), findsOneWidget);
  });

  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('the heading has no count, only a failure, at $size', (
      tester,
    ) async {
      useSize(tester, size);
      final repository = FakeTimerRepository.sample();
      final store = await pumpTimers(tester, repository);
      expect(find.textContaining('running'), findsNothing);
      expect(find.text("Can't reach server"), findsNothing);

      repository.failRequests = true;
      await store.load();
      await tester.pump();
      expect(find.text("Can't reach server"), findsOneWidget);
    });
  }

  testWidgets('load failure offers a retry', (tester) async {
    useSize(tester, const Size(390, 844));
    final repository = FakeTimerRepository.sample()..failRequests = true;
    await pumpTimers(tester, repository);
    expect(find.text("Couldn't load your timers"), findsOneWidget);

    repository.failRequests = false;
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Client website'), findsOneWidget);
  });

  testWidgets('sign out is available from the account button', (tester) async {
    useSize(tester, const Size(390, 844));
    var signedOut = false;
    await pumpTimers(
      tester,
      FakeTimerRepository.sample(),
      onSignOut: () async => signedOut = true,
    );

    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('sam@example.com'), findsOneWidget);

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(signedOut, isTrue);
  });
}
