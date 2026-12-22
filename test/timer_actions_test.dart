import 'home_tab_helper.dart';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:work_timer/data/timer_store.dart';
import 'package:work_timer/main.dart';
import 'package:work_timer/preview/fake_timer_repository.dart';
import 'package:work_timer/theme.dart';
import 'package:work_timer/timers/timers_screen.dart';
import 'package:work_timer/widgets/blocks_widgets.dart';

const _sizes = {
  'small phone': Size(360, 640),
  'phone': Size(390, 844),
  'short desktop': Size(800, 420),
  'narrow desktop': Size(800, 600),
  'desktop': Size(1280, 800),
};

void main() {
  setUpAll(() => BlocksType.useGoogleFonts = false);

  late FakeTimerRepository repository;

  Future<TimerStore> pumpTimers(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repository = FakeTimerRepository.sample();
    final store = TimerStore(repository);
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
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder inDialog(String label) =>
      find.descendant(of: find.byType(Dialog), matching: find.text(label));

  Future<void> choose(WidgetTester tester, String action) async {
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text(action));
  }

  Future<void> longPress(WidgetTester tester, String timer) async {
    await tester.longPress(find.text(timer));
    await tester.pumpAndSettle();
  }

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('on $name', () {
      testWidgets('the more menu is at the top right', (tester) async {
        await pumpTimers(tester, size);
        await tap(tester, find.text('Client website'));
        final center = tester.getCenter(find.byTooltip('More'));
        expect(center.dx, greaterThan(size.width - 70));
        expect(center.dy, lessThan(70));
      });

      testWidgets('a timer can be reset from its page', (tester) async {
        final store = await pumpTimers(tester, size);
        await tap(tester, find.text('Client website'));
        await choose(tester, 'Reset');
        expect(find.text('Reset Client website?'), findsOneWidget);
        expect(store.timerById('client')!.sessions, hasLength(3));

        await tap(tester, inDialog('Reset'));
        expect(store.timerById('client')!.sessions, isEmpty);
        expect(find.text('00:00:00'), findsOneWidget);
        expect(find.text('Start to begin a new session'), findsOneWidget);
        expect(find.text('0 sessions'), findsOneWidget);

        // Nothing is left to reset.
        await choose(tester, 'Reset');
        expect(find.byType(Dialog), findsNothing);
      });

      testWidgets('a timer can be deleted from its page', (tester) async {
        final store = await pumpTimers(tester, size);
        await tap(tester, find.text('Client website'));
        await choose(tester, 'Delete');
        await tap(tester, inDialog('Delete'));
        expect(store.timerById('client'), isNull);
        expect(find.text('Timers'), findsOneWidget);
        expect(find.text('Client website'), findsNothing);
      });

      testWidgets('several timers can be reset, then deleted', (tester) async {
        final store = await pumpTimers(tester, size);
        for (final action in ['Reset', 'Delete']) {
          await longPress(tester, 'Client website');
          expect(find.byType(TimerToggleButton), findsNothing);
          await tap(tester, find.text('Deep work'));
          expect(find.text('2 selected'), findsOneWidget);

          await tap(tester, find.text(action));
          expect(find.text('$action 2 timers?'), findsOneWidget);
          await tap(tester, inDialog(action));
          expect(find.text('2 selected'), findsNothing);
          if (action == 'Reset') {
            expect(store.timerById('client')!.sessions, isEmpty);
            expect(store.timerById('deep')!.sessions, isEmpty);
            expect(store.timerById('admin')!.sessions, hasLength(2));
          }
        }
        expect(store.timers.map((timer) => timer.id), ['admin', 'flutter']);
      });
    });
  }

  const phone = Size(390, 844);

  testWidgets('cancelling changes nothing', (tester) async {
    final store = await pumpTimers(tester, phone);
    await tap(tester, find.text('Client website'));
    for (final action in ['Reset', 'Delete']) {
      await choose(tester, action);
      await tap(tester, find.text('Cancel'));
    }
    expect(store.timerById('client')!.sessions, hasLength(3));

    // Space still works once the menu and dialog have closed.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(store.timerById('client')!.isRunning, isFalse);
  });

  testWidgets('a failed delete says so and keeps the page open', (
    tester,
  ) async {
    await pumpTimers(tester, phone);
    await tap(tester, find.text('Client website'));
    repository.failRequests = true;
    await choose(tester, 'Delete');
    await tap(tester, inDialog('Delete'));
    expect(
      find.textContaining("Couldn't delete Client website"),
      findsOneWidget,
    );
    expect(find.text('Sessions'), findsOneWidget);
  });

  testWidgets('a failed bulk action keeps the selection', (tester) async {
    await pumpTimers(tester, phone);
    await longPress(tester, 'Client website');
    await tap(tester, find.text('Select all'));
    expect(find.text('Select all'), findsNothing);
    repository.failRequests = true;
    await tap(tester, find.text('Delete'));
    await tap(tester, inDialog('Delete'));
    expect(find.textContaining("Couldn't delete 4 timers"), findsOneWidget);
    expect(find.text('4 selected'), findsOneWidget);
  });

  testWidgets('a page closes when its timer is deleted on another device', (
    tester,
  ) async {
    await pumpTimers(tester, phone);
    await tap(tester, find.text('Client website'));
    // Even with a dialog open on top of it.
    await choose(tester, 'Reset');
    await repository.deleteTimers({'client'});
    repository.notifyRemoteChange();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Timers'), findsOneWidget);
    expect(find.text('Client website'), findsNothing);
  });

  testWidgets('timers deleted on another device leave the selection', (
    tester,
  ) async {
    await pumpTimers(tester, phone);
    await longPress(tester, 'Client website');
    await tap(tester, find.text('Select all'));
    expect(find.text('Select all'), findsNothing);
    await repository.deleteTimers({'client'});
    repository.notifyRemoteChange();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);
  });

  testWidgets('deleting every timer returns to the welcome', (tester) async {
    await pumpTimers(tester, phone);
    await longPress(tester, 'Client website');
    await tap(tester, find.text('Select all'));
    expect(find.text('Select all'), findsNothing);
    await tap(tester, find.text('Delete'));
    await tap(tester, inDialog('Delete'));
    expect(find.text('Create your first timer'), findsOneWidget);
  });

  testWidgets('a long press starts selecting, and back stops', (tester) async {
    await pumpTimers(tester, phone);
    await longPress(tester, 'Deep work');
    expect(find.text('1 selected'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsNothing);
    expect(find.text('New timer'), findsOneWidget);
  });

  testWidgets('unselecting the last timer stops selecting', (tester) async {
    await pumpTimers(tester, phone);
    await longPress(tester, 'Client website');
    await tap(tester, find.text('Deep work'));
    await tap(tester, find.text('Client website'));
    expect(find.text('1 selected'), findsOneWidget);

    await tap(tester, find.text('Deep work'));
    expect(find.textContaining('selected'), findsNothing);
    expect(find.text('New timer'), findsOneWidget);
    expect(find.byType(TimerToggleButton), findsWidgets);

    // Tapping opens timers again.
    await tap(tester, find.text('Deep work'));
    expect(find.text('Sessions'), findsOneWidget);
  });
}
