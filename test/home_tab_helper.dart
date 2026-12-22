import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Home opens on projects unless only timers are running, so tests of timers
/// switch to them first, with the tab on a wide screen or the menu on a phone.
Future<void> showHomeTab(WidgetTester tester, String label) async {
  final menu = find.byKey(const ValueKey('home-menu'));
  if (menu.evaluate().isNotEmpty) {
    await tester.tap(menu);
    await tester.pumpAndSettle();
  } else if (find.text(label).evaluate().isEmpty) {
    return; // The welcome screen has nothing to switch.
  }
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> showTimersTab(WidgetTester tester) async {
  if (find.text('New timer').evaluate().isNotEmpty) return;
  await showHomeTab(tester, 'Timers');
}
