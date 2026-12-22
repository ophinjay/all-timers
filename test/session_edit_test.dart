import 'package:flutter_test/flutter_test.dart';
import 'package:work_timer/data/models.dart';
import 'package:work_timer/data/session_edit.dart';

void main() {
  final noon = DateTime(2026, 12, 10, 12);
  DateTime at(int hour, [int minute = 0]) =>
      DateTime(2026, 12, 10, hour, minute);

  TimerSession session(String id, DateTime start, [DateTime? end]) =>
      TimerSession(id: id, timerId: 't', startedAt: start, endedAt: end);

  WorkTimer timer(List<TimerSession> sessions, {DateTime? createdAt}) =>
      WorkTimer(
        id: 't',
        name: 'Reading',
        colorHex: '#8EC5FF',
        createdAt: createdAt,
        sessions: sessions,
      );

  final first = session('a', at(9), at(10));
  final second = session('b', at(10, 30), at(11));
  final third = session('c', at(11, 30), at(11, 40));

  test('a session is held between its neighbours and now', () {
    final t = timer([third, first, second], createdAt: at(8));
    final bounds = sessionBounds(t, second, noon);
    expect(bounds.lower, at(10));
    expect(bounds.upper, at(11, 30));
    expect(bounds.longest, const Duration(hours: 1, minutes: 30));

    // The last one can run up to the present.
    expect(sessionBounds(t, third, noon).upper, noon);
    // The first can't start before the timer was created.
    expect(sessionBounds(t, first, noon).lower, at(8));
  });

  test('a running session is the one after, so it holds back the end', () {
    final running = session('r', at(11, 50));
    final t = timer([first, running]);
    expect(sessionBounds(t, first, noon).upper, at(11, 50));
  });

  test(
    'time entered at creation, before the timer existed, has no start limit',
    () {
      final earlier = session('e', at(7), at(8));
      final t = timer([earlier, first], createdAt: at(8));
      expect(sessionBounds(t, earlier, noon).lower, isNull);
      expect(sessionBounds(t, earlier, noon).longest, isNull);
    },
  );

  test('a shorter or longer session keeps its start', () {
    final t = timer([first, second, third], createdAt: at(8));
    final shorter = fitSession(t, second, const Duration(minutes: 20), noon)!;
    expect(shorter.start, at(10, 30));
    expect(shorter.end, at(10, 50));
    final longer = fitSession(t, second, const Duration(minutes: 55), noon)!;
    expect(longer.start, at(10, 30));
    expect(longer.end, at(11, 25));
  });

  test('a session that would run into the next one starts earlier', () {
    final t = timer([first, second, third], createdAt: at(8));
    // 90 minutes from 10:30 would pass 11:30, so it ends there and starts at
    // 10:00, right as the first one ends.
    final fit = fitSession(t, second, const Duration(minutes: 90), noon)!;
    expect(fit.end, at(11, 30));
    expect(fit.start, at(10));
  });

  test('one that can\'t fit is refused', () {
    final t = timer([first, second, third], createdAt: at(8));
    expect(fitSession(t, second, const Duration(minutes: 91), noon), isNull);
  });

  test('the last session can\'t go past now', () {
    final t = timer([first, second, third], createdAt: at(8));
    final fit = fitSession(t, third, const Duration(minutes: 60), noon)!;
    expect(fit.end, noon);
    expect(fit.start, at(11));
    // But not back into the one before, which ended at 11:00.
    expect(fitSession(t, third, const Duration(minutes: 61), noon), isNull);
  });
}
