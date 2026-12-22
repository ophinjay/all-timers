import 'package:work_timer/widgets/selection.dart';

import 'home_tab_helper.dart';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:work_timer/data/ending_soon.dart';
import 'package:work_timer/data/models.dart';
import 'package:work_timer/data/timer_store.dart';
import 'package:work_timer/desktop/menu_bar_bridge.dart';
import 'package:work_timer/format.dart';
import 'package:work_timer/main.dart';
import 'package:work_timer/mobile/running_notifications.dart';
import 'package:work_timer/preview/fake_timer_repository.dart';
import 'package:work_timer/projects/new_project_form.dart';
import 'package:work_timer/projects/opened_screen.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => BlocksType.useGoogleFonts = false);

  final start = DateTime(2026, 12, 11, 12);
  late DateTime now;
  late FakeTimerRepository repository;
  setUp(() => now = start);

  CompletedTask done(String id, DateTime completedAt, int cents) =>
      CompletedTask(
        id: id,
        note: 'Work $id',
        minutes: 60,
        hourlyRateCents: cents,
        amountCents: cents,
        completedAt: completedAt,
      );

  Project project({int? taskMinutes, List<CompletedTask> tasks = const []}) =>
      Project(
        id: 'p',
        name: 'Online shop',
        colorHex: '#8EC5FF',
        hourlyRateCents: 6000,
        taskMinutes: taskMinutes,
        completedTasks: tasks,
      );

  TimerStore makeStore(List<Project> projects, {List<WorkTimer>? timers}) {
    repository = FakeTimerRepository(
      projects: projects,
      timers: timers,
      clock: () => now,
    );
    final store = TimerStore(repository, clock: () => now);
    addTearDown(store.dispose);
    return store;
  }

  group('money', () {
    test('is formatted in dollars', () {
      expect(money(0), r'$0.00');
      expect(money(5), r'$0.05');
      expect(money(99999), r'$999.99');
      expect(money(124000), r'$1,240.00');
      expect(money(123456789), r'$1,234,567.89');
      expect(rateLabel(6000), r'$60/h');
      expect(rateLabel(6250), r'$62.50/h');
      expect(rateLabel(120000), r'$1,200/h');
    });

    test('is read from the rate field', () {
      expect(parseCents('60'), 6000);
      expect(parseCents('62.5'), 6250);
      expect(parseCents('62,50'), 6250);
      expect(parseCents('.5'), 50);
      expect(parseCents('19.99'), 1999);
      for (final text in ['', '0', '0.00', '.', 'abc', '-5', '1.234']) {
        expect(parseCents(text), isNull, reason: text);
      }
    });

    test('task times show hours from an hour up', () {
      expect(taskMinutesLabel(0), '0 min');
      expect(taskMinutesLabel(59), '59 min');
      expect(taskMinutesLabel(60), '1h');
      expect(taskMinutesLabel(95), '1h 35m');
      expect(taskMinutesLabel(125), '2h 5m');
      expect(taskMinutesLabel(1500), '25h');
    });

    test('counts any started minute as a whole one', () {
      for (final (seconds, minutes, cents) in const [
        (0, 0, 0),
        (1, 1, 167),
        (29, 1, 167),
        (60, 1, 167),
        (61, 2, 333),
        (5700, 95, 15833),
      ]) {
        expect(billableMinutes(Duration(seconds: seconds)), minutes);
        expect(earnedCents(minutes, 10000), cents);
      }
      expect(earnedCents(61, 6250), 6354);
    });
  });

  test('a month only counts tasks completed in it', () {
    final shop = project(
      tasks: [
        done('a', DateTime(2026, 12, 31, 23, 59), 100),
        done('b', DateTime(2026, 12), 20),
        done('c', DateTime(2026, 11, 30, 23, 59), 3000),
        done('d', DateTime(2025, 12, 11), 40000),
      ],
    );
    expect(shop.earnedCentsIn(start), 120);
    expect(shop.earnedCentsIn(DateTime(2026, 11, 5)), 3000);
    expect(shop.earnedCentsIn(DateTime(2027)), 0);
  });

  group('store', () {
    test('a task adds up its sessions when completed', () async {
      final store = makeStore([project()]);
      await store.load();
      await store.startTask(store.projects.single);
      final task = store.projects.single.taskTimer!;
      expect(task.isRunning, isTrue);
      expect(store.timers, isEmpty, reason: 'tasks are not in the timers list');
      expect(store.timerById(task.id), isNotNull);

      now = now.add(const Duration(minutes: 20, seconds: 20));
      await store.toggle(task);
      now = now.add(const Duration(hours: 5));
      await store.toggle(store.projects.single.taskTimer!);
      now = now.add(const Duration(minutes: 40, seconds: 20));
      expect(store.projects.single.taskTimer!.sessions, hasLength(2));

      await store.completeTask(store.projects.single, note: ' Cart ');
      final shop = store.projects.single;
      expect(shop.taskTimer, isNull);
      expect(shop.completedTasks.single.minutes, 61);
      expect(shop.completedTasks.single.amountCents, 6100);
      expect(shop.completedTasks.single.note, 'Cart');
    });

    test('one timer is used for each task in turn', () async {
      final store = makeStore([]);
      await store.createProject(name: 'Shop', hourlyRateCents: 6000);
      final timerId = store.projects.single.timer!.id;
      expect(store.activeTimers, isEmpty, reason: 'it is not on a task yet');
      for (final minutes in [10, 25]) {
        await store.startTask(store.projects.single);
        expect(store.projects.single.taskTimer!.id, timerId);
        expect(store.projects.single.taskTimer!.sessions, hasLength(1));
        now = now.add(Duration(minutes: minutes));
        await store.completeTask(store.projects.single);
        expect(store.projects.single.runningTaskId, isNull);
        expect(store.projects.single.timer!.sessions, isEmpty);
      }
      expect(
        [for (final task in store.projects.single.completedTasks) task.minutes],
        [25, 10],
      );
      expect(store.activeTimers, isEmpty);
    });

    test('completing again leaves the next task alone', () async {
      final store = makeStore([project()]);
      await store.load();
      await store.startTask(store.projects.single);
      final first = store.projects.single;
      await store.completeTask(first);
      await store.startTask(store.projects.single);
      await store.completeTask(first);
      expect(store.projects.single.taskTimer!.isRunning, isTrue);
      expect(store.projects.single.completedTasks, hasLength(1));
    });

    test('a double tap only starts or completes once', () async {
      final store = makeStore([project()]);
      await store.load();
      final shop = store.projects.single;
      await Future.wait([store.startTask(shop), store.startTask(shop)]);
      final started = store.projects.single;
      await Future.wait([
        store.completeTask(started),
        store.completeTask(started),
      ]);
      expect(store.projects.single.completedTasks, hasLength(1));
    });

    test('a failed request changes nothing', () async {
      final store = makeStore([project()]);
      await store.load();
      await store.startTask(store.projects.single);
      final started = store.projects.single;
      repository.failRequests = true;
      for (final request in [
        () => store.completeTask(started),
        () => store.discardTask(started),
        () => store.deleteProject(store.projects.single),
      ]) {
        await expectLater(request(), throwsA(anything));
        expect(store.projects.single.taskTimer!.isRunning, isTrue);
        expect(store.isBusy('p'), isFalse);
      }
    });
  });

  test('each task has its own end time, and the project has none', () async {
    final store = makeStore([project(taskMinutes: 100)]);
    await store.load();
    List<Map<String, Object>> alerts() => endingSoonAlerts(
      timers: store.timers,
      projects: store.projects,
      now: now,
    );
    expect(alerts(), isEmpty, reason: 'no task has been started');

    for (var i = 0; i < 2; i++) {
      now = now.add(const Duration(days: 3));
      await store.startTask(store.projects.single);
      final timer = store.projects.single.taskTimer!;
      expect(timer.endsAt, now.add(const Duration(minutes: 100)));
      final alert = alerts().single;
      expect(alert['kind'], 'task');
      expect(alert['name'], 'Online shop');
      expect(
        alert['atMs'],
        now.add(const Duration(minutes: 90)).millisecondsSinceEpoch,
      );
      await store.completeTask(store.projects.single);
      expect(store.projects.single.timer!.endsAt, isNull);
      expect(alerts(), isEmpty);
    }
  });

  test('an expired task shows in the menu bar and notification', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('work_timer/menu_bar');
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final store = makeStore([project(taskMinutes: 30)]);
    await store.load();
    await store.startTask(store.projects.single);
    now = now.add(const Duration(hours: 1));
    final bridge = MenuBarBridge(navigatorKey: GlobalKey<NavigatorState>())
      ..attach(store);
    addTearDown(bridge.detach);
    final state = bridge.buildState();
    expect(state['summary'], '1 running · 1 timer');
    final row = (state['timers']! as List).single as Map;
    expect(row['name'], 'Online shop task');
    expect(row['expired'], isTrue);
    final notification = runningTimersPayload(store.activeTimers, now).single;
    expect(notification['name'], 'Online shop task');
    expect(notification['endsAtMs'], isNotNull);
  });

  test('lengths are written out', () {
    expect(durationLabel(1), '1 minute');
    expect(durationLabel(90), '1 hour 30 minutes');
    expect(durationLabel(1440), '1 day');
    expect(durationLabel(1440 * 2 + 180), '2 days 3 hours');
  });

  Future<TimerStore> pump(
    WidgetTester tester,
    Size size,
    List<Project> projects, {
    List<WorkTimer>? timers,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = makeStore(projects, timers: timers);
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
    return store;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder inDialog(String text) =>
      find.descendant(of: find.byType(Dialog), matching: find.text(text));

  /// On narrow pages the tasks wait in a sheet at the bottom.
  Future<void> showTasks(WidgetTester tester) async {
    final tab = find.byTooltip('Show tasks');
    if (tab.evaluate().isEmpty) return;
    await tester.tap(tab);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  Future<void> openProject(WidgetTester tester) async {
    await tap(tester, find.text('Projects'));
    await tap(tester, find.text('Online shop'));
  }

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('on $name', () {
      testWidgets('a project can be created', (tester) async {
        final store = await pump(tester, size, []);
        await tap(tester, find.text('Create a project'));
        final create = find.widgetWithText(PillButton, 'Create project');
        bool canCreate() => tester.widget<PillButton>(create).onPressed != null;
        Future<void> enter(String label, String text) async {
          // Time for each task comes before time already worked.
          await tester.enterText(
            find.widgetWithText(TextField, label).first,
            text,
          );
          await tester.pumpAndSettle();
        }

        await enter('Name', 'Online shop');
        expect(canCreate(), isFalse);
        await enter(r'Hourly rate ($)', '62.5');
        expect(canCreate(), isTrue);
        await enter('Days', '30');
        await enter('Hours', '2');
        expect(
          find.text('Each task expires 30 days 2 hours after you start it.'),
          findsOneWidget,
        );
        await tap(tester, create);

        final created = store.projects.single;
        expect(created.hourlyRateCents, 6250);
        expect(created.taskMinutes, 30 * 1440 + 120);
        // Back on the projects list, rather than the timers.
        expect(find.text('Online shop'), findsOneWidget);
      });

      testWidgets('a task can be worked on, paused and completed', (
        tester,
      ) async {
        final store = await pump(tester, size, [
          project(tasks: [done('old', DateTime(2026, 12, 2), 10000)]),
        ]);
        await openProject(tester);
        // No task: the month's time and earnings, and the rate by the title.
        expect(find.text('01:00:00'), findsOneWidget);
        expect(
          find.text(r'worked in December · $100.00 earned'),
          findsOneWidget,
        );
        expect(find.text(r'$60/hour'), findsOneWidget);
        await tap(tester, find.text('Start working'));
        expect(find.text('Start working'), findsNothing);

        now = now.add(const Duration(minutes: 30));
        await tap(tester, find.text('Pause'));
        expect(find.text('Resume'), findsOneWidget);
        // Paused, it keeps what it has earned.
        expect(find.text(r'$30.00 earned @ $60/hour'), findsOneWidget);
        expect(store.projects.single.runningTaskId, isNotNull);
        now = now.add(const Duration(hours: 1));
        await tap(tester, find.text('Resume'));
        now = now.add(const Duration(minutes: 65));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('01:35:00'), findsOneWidget);
        expect(find.text(r'$95.00 earned @ $60/hour'), findsOneWidget);

        await tap(tester, find.text('Complete'));
        expect(inDialog(r'$95.00'), findsOneWidget);
        expect(inDialog(r'95 min × $60/h'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'Checkout page');
        await tap(tester, inDialog('Complete'));

        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Start working'), findsOneWidget);
        expect(store.projects.single.completedTasks, hasLength(2));
        expect(find.text('02:35:00'), findsOneWidget);
        expect(
          find.text(r'worked in December · $195.00 earned'),
          findsOneWidget,
        );
        await showTasks(tester);
        await tester.scrollUntilVisible(
          find.text('Checkout page'),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text(r'Today · 1h 35m at $60/h'), findsOneWidget);
      });
    });
  }

  const phone = Size(390, 844);

  testWidgets('starting does not resume a task paused on another device', (
    tester,
  ) async {
    final store = await pump(tester, phone, [project()]);
    await openProject(tester);
    // This device hasn't heard about it yet.
    await repository.startTask('p');
    await repository.pauseTimer(store.projects.single.timer!.id);

    await tap(tester, find.text('Start working'));
    expect(
      find.text('Online shop already has a running task.'),
      findsOneWidget,
    );
    expect(store.projects.single.taskTimer!.isRunning, isFalse);
    expect(store.projects.single.taskTimer!.sessions, hasLength(1));
    expect(find.text('Resume'), findsOneWidget);
  });

  testWidgets('completed tasks are grouped by month', (tester) async {
    await pump(tester, phone, [
      project(
        tasks: [
          done('a', DateTime(2026, 12, 10), 1000),
          done('b', DateTime(2026, 12), 2500),
          done('c', DateTime(2025, 11, 30), 4000),
        ],
      ),
    ]);
    await tap(tester, find.text('Projects'));
    expect(find.text('earned in December'), findsOneWidget);
    expect(find.text(r'$35.00'), findsOneWidget);
    await tap(tester, find.text('Online shop'));
    await showTasks(tester);
    expect(find.text('December'), findsOneWidget);
    expect(find.text('November 2025'), findsOneWidget);
    expect(find.text(r'$35.00'), findsOneWidget);
    expect(find.text(r'$40.00'), findsNWidgets(2));
  });

  testWidgets('a completed task can be deleted', (tester) async {
    final store = await pump(tester, phone, [
      project(tasks: [done('a', DateTime(2026, 12, 10), 1000)]),
    ]);
    await openProject(tester);
    await showTasks(tester);
    // Deleting is in the edit form.
    await tap(tester, find.byTooltip('Edit task'));
    await tap(tester, find.text('Delete task'));
    expect(find.textContaining(r'$10.00 for 60 min'), findsOneWidget);
    await tap(tester, inDialog('Cancel'));
    expect(store.projects.single.completedTasks, hasLength(1));
    await tap(tester, find.byTooltip('Edit task'));
    await tap(tester, find.text('Delete task'));
    await tap(tester, inDialog('Delete'));
    expect(store.projects.single.completedTasks, isEmpty);
  });

  testWidgets('a task can be discarded, earning nothing', (tester) async {
    final store = await pump(tester, phone, [project()]);
    await openProject(tester);
    await tap(tester, find.text('Start working'));
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Discard task'));
    await tap(tester, inDialog('Discard'));
    expect(store.projects.single.taskTimer, isNull);
    expect(store.projects.single.completedTasks, isEmpty);
    expect(find.text('Start working'), findsOneWidget);
  });

  testWidgets('deleting a project closes its page', (tester) async {
    final store = await pump(
      tester,
      phone,
      [project()],
      timers: [
        const WorkTimer(
          id: 't',
          name: 'Own',
          colorHex: '#FF8A66',
          sessions: [],
        ),
      ],
    );
    await openProject(tester);
    await tap(tester, find.text('Start working'));
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Delete project'));
    await tap(tester, inDialog('Delete'));
    expect(store.projects, isEmpty);
    expect(store.timers, hasLength(1));
    expect(find.textContaining('No projects yet'), findsOneWidget);
  });

  testWidgets('a note is kept if completing fails', (tester) async {
    final store = await pump(tester, phone, [project()]);
    await openProject(tester);
    await tap(tester, find.text('Start working'));
    await tap(tester, find.text('Complete'));
    await tester.enterText(find.byType(TextField), 'Checkout page');
    repository.failRequests = true;
    await tap(tester, inDialog('Complete'));
    expect(find.textContaining("Couldn't complete the task"), findsOneWidget);
    expect(find.text('Checkout page'), findsOneWidget);

    repository.failRequests = false;
    await tap(tester, inDialog('Complete'));
    expect(store.projects.single.completedTasks.single.note, 'Checkout page');
  });

  testWidgets('a project deleted elsewhere closes its page and dialog', (
    tester,
  ) async {
    await pump(tester, phone, [project()]);
    await openProject(tester);
    await tap(tester, find.text('Start working'));
    await tap(tester, find.text('Complete'));
    await repository.deleteProject('p');
    repository.notifyRemoteChange();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Create a project'), findsOneWidget);
  });

  testWidgets('a task can expire, and be carried on with', (tester) async {
    await pump(tester, phone, [project(taskMinutes: 120)]);
    await tap(tester, find.text('Projects'));
    expect(find.textContaining('ends'), findsNothing);
    await tap(tester, find.text('Online shop'));
    expect(find.text(r'worked in December · $0.00 earned'), findsOneWidget);
    expect(find.text(r'$60/hour'), findsOneWidget);
    await tap(tester, find.text('Start working'));
    expect(find.text('Ends Today, 2:00 PM'), findsOneWidget);

    now = now.add(const Duration(hours: 2, minutes: 30));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Expired Today, 2:00 PM'), findsOneWidget);
    expect(find.text('Before expiry'), findsOneWidget);
    expect(find.text('02:00:00'), findsOneWidget);
    expect(find.text('00:30:00'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);

    await tap(tester, find.byTooltip('Back'));
    expect(find.text('Task expired'), findsOneWidget);
    expect(find.textContaining('Task expired Today, 2:00 PM'), findsOneWidget);

    // The project itself hasn't, so nothing is left once the task is done.
    await tap(tester, find.text('Online shop'));
    await tap(tester, find.text('Complete'));
    expect(inDialog(r'$150.00'), findsOneWidget);
    await tap(tester, inDialog('Complete'));
    await tap(tester, find.byTooltip('Back'));
    expect(find.byType(ExpiredBadge), findsNothing);
    expect(find.textContaining('xpired'), findsNothing);
  });

  testWidgets('tasks and projects opened by id show the project', (
    tester,
  ) async {
    final store = makeStore([project()]);
    await store.load();
    await store.startTask(store.projects.single);
    final task = store.projects.single.taskTimer!;
    for (final id in ['p', task.id]) {
      await tester.pumpWidget(
        WorkTimerApp(
          home: OpenedScreen(key: ValueKey(id), store: store, id: id),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Complete'), findsOneWidget);
    }
    // It stays on the project once the task has gone.
    await store.completeTask(store.projects.single);
    await tester.pumpAndSettle();
    expect(find.text('Start working'), findsOneWidget);
  });

  testWidgets('switching to projects stops selecting timers', (tester) async {
    await pump(
      tester,
      phone,
      [project()],
      timers: [
        const WorkTimer(
          id: 't',
          name: 'Own',
          colorHex: '#FF8A66',
          sessions: [],
        ),
      ],
    );
    await showHomeTab(tester, 'Timers');
    await tester.longPress(find.text('Own'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await showHomeTab(tester, 'Projects');
    expect(find.text('1 selected'), findsNothing);
    expect(find.text('New project'), findsOneWidget);
    await showHomeTab(tester, 'Timers');
    expect(find.text('Own'), findsOneWidget);
  });

  testWidgets('on a phone the tasks wait in a sheet until swiped up', (
    tester,
  ) async {
    await pump(tester, phone, [
      project(tasks: [done('a', DateTime(2026, 12, 10), 1000)]),
    ]);
    await openProject(tester);
    // The month's time, as there's no task.
    expect(find.text('01:00:00'), findsOneWidget);
    expect(find.text('Start working'), findsOneWidget);
    expect(find.text('1 completed'), findsOneWidget);
    expect(find.byTooltip('Edit task'), findsNothing);

    await tester.fling(find.text('1 completed'), const Offset(0, -300), 1500);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit task'), findsOneWidget);
    await tap(tester, find.byTooltip('Close tasks'));
    expect(find.byTooltip('Edit task'), findsNothing);
  });

  testWidgets('on a wide desktop the tasks sit beside the timer', (
    tester,
  ) async {
    await pump(tester, const Size(1280, 800), [
      project(tasks: [done('a', DateTime(2026, 12, 10), 1000)]),
    ]);
    await openProject(tester);
    expect(find.byTooltip('Edit task'), findsOneWidget);
    expect(find.byTooltip('Show tasks'), findsNothing);
    expect(find.text('Start working'), findsOneWidget);
  });

  Project named(String id, String name) =>
      Project(id: id, name: name, colorHex: '#8EC5FF', hourlyRateCents: 6000);

  for (final (name, size) in [
    ('phone', phone),
    ('desktop', const Size(1280, 800)),
  ]) {
    group('selecting projects on $name', () {
      testWidgets('several can be selected and deleted', (tester) async {
        final store = await pump(tester, size, [
          named('a', 'Alpha'),
          named('b', 'Beta'),
          named('c', 'Gamma'),
        ]);
        await tester.longPress(find.text('Alpha'));
        await tester.pumpAndSettle();
        expect(find.text('1 selected'), findsOneWidget);
        expect(find.byType(SelectionMark), findsNWidgets(3));
        // Tapping now selects, rather than opening.
        await tap(tester, find.text('Beta'));
        expect(find.text('2 selected'), findsOneWidget);
        await tap(tester, find.text('Delete'));
        expect(find.text('Delete 2 projects?'), findsOneWidget);
        await tap(tester, inDialog('Delete'));

        expect(find.text('2 selected'), findsNothing);
        expect(store.projects.map((project) => project.id), ['c']);
        expect(find.text('Gamma'), findsOneWidget);
        expect(find.text('Alpha'), findsNothing);
      });

      testWidgets('select all, unselecting the last stops, cancel keeps', (
        tester,
      ) async {
        final store = await pump(tester, size, [
          named('a', 'Alpha'),
          named('b', 'Beta'),
        ]);
        await tester.longPress(find.text('Alpha'));
        await tester.pumpAndSettle();
        await tap(tester, find.text('Select all'));
        expect(find.text('2 selected'), findsOneWidget);
        expect(find.text('Select all'), findsNothing);
        await tap(tester, find.text('Delete'));
        await tap(tester, inDialog('Cancel'));
        expect(store.projects, hasLength(2));
        expect(find.text('2 selected'), findsOneWidget);

        await tap(tester, find.text('Alpha'));
        await tap(tester, find.text('Beta'));
        expect(find.textContaining('selected'), findsNothing);
        expect(find.text('Delete'), findsNothing);
      });

      testWidgets('a failed delete keeps the selection', (tester) async {
        await pump(tester, size, [named('a', 'Alpha')]);
        await tester.longPress(find.text('Alpha'));
        await tester.pumpAndSettle();
        repository.failRequests = true;
        await tap(tester, find.text('Delete'));
        expect(find.text('Delete Alpha?'), findsOneWidget);
        await tap(tester, inDialog('Delete'));
        expect(find.textContaining("Couldn't delete Alpha"), findsOneWidget);
        expect(find.text('1 selected'), findsOneWidget);
      });
    });
  }

  testWidgets('work done elsewhere is saved as a first task', (tester) async {
    final store = await pump(tester, phone, []);
    await tap(tester, find.text('Create a project'));
    Future<void> enter(Finder field, String text) async {
      await tester.enterText(field, text);
      await tester.pumpAndSettle();
    }

    final create = find.widgetWithText(PillButton, 'Create project');
    bool canCreate() => tester.widget<PillButton>(create).onPressed != null;
    await enter(find.widgetWithText(TextField, 'Name'), 'Old client');
    await enter(find.widgetWithText(TextField, r'Hourly rate ($)'), '70');
    expect(canCreate(), isTrue);

    // Time without an amount, or the other way round, isn't enough.
    await enter(find.widgetWithText(TextField, 'Hours').last, '2');
    await enter(find.widgetWithText(TextField, 'Minutes').last, '30');
    expect(canCreate(), isFalse);
    expect(
      find.text('Enter both the time and what it earned, or leave both empty.'),
      findsOneWidget,
    );
    await enter(find.widgetWithText(TextField, r'Already earned ($)'), '150');
    expect(canCreate(), isTrue);
    expect(find.textContaining('2 hours 30 minutes'), findsWidgets);
    expect(find.textContaining(r'$150.00 ($60/h)'), findsOneWidget);
    await tap(tester, create);

    final created = store.projects.single;
    expect(created.hourlyRateCents, 7000);
    final task = created.completedTasks.single;
    expect(task.minutes, 150);
    expect(task.amountCents, 15000);
    // Worked out from the two, not the project's rate.
    expect(task.hourlyRateCents, 6000);
    expect(task.kind, TaskKind.earlier);
    expect(task.note, earlierWorkNote);
    expect(created.taskTimer, isNull);
  });

  testWidgets('a completed task can be edited, and what it earned follows', (
    tester,
  ) async {
    final store = await pump(tester, phone, [
      project(tasks: [done('a', DateTime(2026, 12, 10), 6000)]),
    ]);
    await openProject(tester);
    await showTasks(tester);
    await tap(tester, find.byTooltip('Edit task'));
    final save = find.widgetWithText(PillButton, 'Save');
    bool canSave() => tester.widget<PillButton>(save).onPressed != null;
    // The 60 minutes it has, to start with.
    expect(find.widgetWithText(TextField, 'Hours').last, findsOneWidget);
    expect(canSave(), isFalse);

    // Forgot to stop the timer for a break: 60 minutes was really 25.
    await tester.enterText(find.widgetWithText(TextField, 'Hours'), '');
    await tester.enterText(find.widgetWithText(TextField, 'Minutes'), '25');
    await tester.pumpAndSettle();
    expect(
      find.textContaining(r'$25.00 at $60/h (was $60.00)'),
      findsOneWidget,
    );
    expect(canSave(), isTrue);
    await tap(tester, save);

    final task = store.projects.single.completedTasks.single;
    expect(task.minutes, 25);
    expect(task.amountCents, 2500);
    expect(task.hourlyRateCents, 6000);
    expect(find.text(r'$25.00'), findsWidgets);
  });

  testWidgets('earlier work is set apart and has no day', (tester) async {
    await pump(tester, phone, [
      project(
        tasks: [
          done('a', DateTime(2026, 12, 11), 6000),
          CompletedTask(
            id: 'e',
            kind: TaskKind.earlier,
            note: earlierWorkNote,
            minutes: 120,
            hourlyRateCents: 5000,
            amountCents: 10000,
            completedAt: DateTime(2026, 12, 11),
          ),
        ],
      ),
    ]);
    await openProject(tester);
    await showTasks(tester);
    expect(find.text(earlierWorkNote), findsOneWidget);
    // No "Today ·" in front of it, unlike a regular task.
    expect(find.text(r'2h at $50/h'), findsOneWidget);
    expect(find.textContaining(r'Today · 1h at $60/h'), findsOneWidget);
    expect(find.textContaining(r'Today · 2h'), findsNothing);
  });

  test('a task kind is stored as REGULAR or EARLIER', () {
    expect(TaskKind.regular.value, 'REGULAR');
    expect(TaskKind.earlier.value, 'EARLIER');
    expect(TaskKind.fromValue('EARLIER'), TaskKind.earlier);
    // Anything else, such as no value, is regular.
    expect(TaskKind.fromValue(null), TaskKind.regular);
    expect(done('a', DateTime(2026, 12, 11), 100).kind, TaskKind.regular);
  });
}
