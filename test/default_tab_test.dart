import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:work_timer/data/models.dart';
import 'package:work_timer/data/timer_store.dart';
import 'package:work_timer/main.dart';
import 'package:work_timer/preview/fake_timer_repository.dart';
import 'package:work_timer/theme.dart';
import 'package:work_timer/timers/timers_screen.dart';
import 'package:work_timer/widgets/blocks_widgets.dart';
import 'package:work_timer/widgets/logo.dart';

import 'home_tab_helper.dart';

void main() {
  setUpAll(() => BlocksType.useGoogleFonts = false);

  final now = DateTime(2026, 12, 10, 12);
  const phone = Size(390, 844);
  const desktop = Size(1280, 800);

  Future<void> pump(
    WidgetTester tester,
    Size size, {
    bool runningProject = false,
    bool runningTimer = false,
    bool extraProject = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeTimerRepository(
      clock: () => now,
      projects: [
        const Project(
          id: 'p',
          name: 'Shop',
          colorHex: '#8EC5FF',
          hourlyRateCents: 6000,
        ),
        if (extraProject)
          const Project(
            id: 'q',
            name: 'Blog',
            colorHex: '#7FE0AE',
            hourlyRateCents: 4000,
          ),
      ],
      timers: [
        WorkTimer(
          id: 't',
          name: 'Reading',
          colorHex: '#FF8A66',
          sessions: [
            if (runningTimer)
              TimerSession(
                id: 's',
                timerId: 't',
                startedAt: now.subtract(const Duration(minutes: 5)),
              ),
          ],
        ),
      ],
    );
    final store = TimerStore(repository, clock: () => now);
    addTearDown(store.dispose);
    if (runningProject) {
      await store.load();
      await store.startTask(store.projectById('p')!);
    }
    await tester.pumpWidget(
      WorkTimerApp(
        home: TimersScreen(
          store: store,
          account: const AccountInfo(name: 'Sam', email: 'sam@example.com'),
          onSignOut: () async {},
        ),
      ),
    );
    // A running timer keeps the clock going, so it never settles.
    await tester.pump();
    await tester.pump();
  }

  for (final (name, size) in [('phone', phone), ('desktop', desktop)]) {
    group('on $name', () {
      testWidgets('projects are the default', (tester) async {
        await pump(tester, size);
        expect(find.text('New project'), findsOneWidget);
        expect(find.text('New timer'), findsNothing);
      });

      testWidgets('a running timer alone makes timers the default', (
        tester,
      ) async {
        await pump(tester, size, runningTimer: true);
        expect(find.text('New timer'), findsOneWidget);
      });

      testWidgets('running projects and timers keep projects', (tester) async {
        await pump(tester, size, runningTimer: true, runningProject: true);
        expect(find.text('New project'), findsOneWidget);
      });
    });
  }

  testWidgets('the phone menu is the logo, and opens from the bottom', (
    tester,
  ) async {
    await pump(tester, phone);
    final menu = find.byKey(const ValueKey('home-menu'));
    expect(
      find.descendant(of: menu, matching: find.byType(WorkTimerLogo)),
      findsOneWidget,
    );
    // Only the current list is titled until the menu opens.
    expect(find.text('Timers'), findsNothing);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Timers'), findsOneWidget);
    expect(find.text('Projects'), findsNWidgets(2));
    expect(find.byIcon(Icons.menu_rounded), findsOneWidget);

    await tester.tap(find.text('Timers'));
    await tester.pumpAndSettle();
    expect(find.text('New timer'), findsOneWidget);
    expect(find.text('Timers'), findsOneWidget);
    await showHomeTab(tester, 'Projects');
    expect(find.text('New project'), findsOneWidget);
  });

  testWidgets('desktop shows the logo and no phone menu', (tester) async {
    await pump(tester, desktop);
    expect(find.byType(WorkTimerLogo), findsOneWidget);
    expect(find.byKey(const ValueKey('home-menu')), findsNothing);
  });

  testWidgets('a running project leads, with its timer as the reading', (
    tester,
  ) async {
    await pump(tester, phone, runningProject: true, extraProject: true);
    expect(find.text('Running'), findsOneWidget);
    expect(find.text('Others'), findsOneWidget);
    expect(find.text('working now'), findsNothing);
    expect(find.text(r'$0.00 earned on this task'), findsOneWidget);
    // Only the other project says what it earned in the month.
    expect(find.textContaining('earned in'), findsOneWidget);
    expect(find.text('00:00:00'), findsOneWidget);
    expect(find.text(r'$0.00'), findsOneWidget); // Only the other project.
    expect(
      tester.getTopLeft(find.text('Shop')).dy,
      lessThan(tester.getTopLeft(find.text('Blog')).dy),
    );
  });

  testWidgets('no headings when every project is in one group', (tester) async {
    await pump(tester, phone, runningProject: true);
    expect(find.text('Running'), findsNothing);
    expect(find.text('Others'), findsNothing);
    await pump(tester, phone, extraProject: true);
    expect(find.text('Others'), findsNothing);
  });

  testWidgets(
    'a running project page shows the timer and what the task has earned',
    (tester) async {
      await pump(tester, phone, runningProject: true);
      await tester.tap(find.text('Shop'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('00:00:00'), findsOneWidget);
      expect(find.textContaining('This session'), findsNothing);
      expect(find.text(r'$0.00 earned @ $60/hour'), findsOneWidget);
      expect(find.text('Pause'), findsOneWidget);
      expect(find.text('Complete'), findsOneWidget);
    },
  );

  for (final (name, size) in [('phone', phone), ('desktop', desktop)]) {
    testWidgets('on $name a project with a task has a pause or resume button', (
      tester,
    ) async {
      await pump(tester, size, runningProject: true, extraProject: true);
      // Only the running one, not the other project.
      expect(find.byType(TimerToggleButton), findsOneWidget);
      await tester.tap(find.byTooltip('Pause Shop'));
      await tester.pump();
      await tester.pump();
      // Paused, it still has its task, so it stays in Running to be resumed.
      expect(find.text('Running'), findsOneWidget);
      expect(find.textContaining('Paused'), findsNothing);
      expect(find.byTooltip('Start Shop'), findsOneWidget);
      expect(find.byType(TimerToggleButton), findsOneWidget);
      await tester.tap(find.byTooltip('Start Shop'));
      await tester.pump();
      await tester.pump();
      expect(find.byTooltip('Pause Shop'), findsOneWidget);
    });
  }
}
