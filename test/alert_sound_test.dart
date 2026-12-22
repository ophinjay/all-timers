import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:work_timer/data/alert_settings.dart';
import 'package:work_timer/data/timer_store.dart';
import 'package:work_timer/main.dart';
import 'package:work_timer/preview/fake_timer_repository.dart';
import 'package:work_timer/theme.dart';
import 'package:work_timer/timers/timers_screen.dart';

const _channel = MethodChannel('test/alerts');

void main() {
  setUpAll(() => BlocksType.useGoogleFonts = false);

  late String? saved;
  late String testResult;
  late List<String> tested;
  late bool fail;

  Future<void> pump(
    WidgetTester tester,
    Size size, {
    AlertSettings? settings = const AlertSettings(_channel),
  }) async {
    saved = null;
    testResult = 'ok';
    tested = [];
    fail = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (
      call,
    ) async {
      if (fail) throw PlatformException(code: 'failed');
      switch (call.method) {
        case 'getAlertSound':
          return saved;
        case 'setAlertSound':
          saved = call.arguments as String;
        case 'testAlert':
          tested.add(call.arguments as String);
          return testResult;
      }
      return null;
    });
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = TimerStore(FakeTimerRepository.sample());
    addTearDown(store.dispose);
    await tester.pumpWidget(
      WorkTimerApp(
        home: TimersScreen(
          store: store,
          account: const AccountInfo(name: 'Sam', email: 'sam@example.com'),
          onSignOut: () async {},
          alertSettings: settings,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  AlertSound? selected(WidgetTester tester) => tester
      .widget<RadioGroup<AlertSound>>(find.byType(RadioGroup<AlertSound>))
      .groupValue;

  for (final size in const [Size(360, 640), Size(800, 420), Size(1280, 800)]) {
    testWidgets('the sound can be chosen and tested at $size', (tester) async {
      await pump(tester, size);
      await tap(tester, 'Alert sound');
      expect(selected(tester), AlertSound.chimeAndVoice);

      await tap(tester, 'Voice only');
      expect(saved, 'voice');
      await tap(tester, 'Play a test');
      expect(tested, ['Test timer']);
      await tap(tester, 'Done');

      await tester.tap(find.byTooltip('Account'));
      await tester.pumpAndSettle();
      await tap(tester, 'Alert sound');
      expect(selected(tester), AlertSound.voice);
    });
  }

  testWidgets('a test explains why it was not heard', (tester) async {
    await pump(tester, const Size(390, 844));
    await tap(tester, 'Alert sound');
    testResult = 'silenced';
    await tap(tester, 'Play a test');
    expect(find.textContaining('Do Not Disturb'), findsOneWidget);
    testResult = 'notificationsOff';
    await tap(tester, 'Play a test');
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    testResult = 'ok';
    await tap(tester, 'Play a test');
    expect(find.textContaining('Notifications are off'), findsNothing);
  });

  testWidgets('a choice that cannot be saved is put back', (tester) async {
    await pump(tester, const Size(390, 844));
    await tap(tester, 'Alert sound');
    fail = true;
    await tap(tester, 'No sound');
    expect(selected(tester), AlertSound.chimeAndVoice);
    expect(find.textContaining('Something went wrong'), findsOneWidget);
  });

  testWidgets('devices without alerts have no setting', (tester) async {
    await pump(tester, const Size(390, 844), settings: null);
    expect(find.text('Sign out'), findsOneWidget);
    expect(find.text('Alert sound'), findsNothing);
  });
}
