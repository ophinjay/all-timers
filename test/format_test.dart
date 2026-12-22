import 'package:flutter_test/flutter_test.dart';
import 'package:work_timer/data/models.dart';
import 'package:work_timer/format.dart';

void main() {
  final now = DateTime(2026, 12, 10, 15, 30);

  TimerSession session(DateTime start, [DateTime? end]) =>
      TimerSession(id: 's', timerId: 't', startedAt: start, endedAt: end);

  WorkTimer timerWith(List<TimerSession> sessions) =>
      WorkTimer(id: 't', name: 'T', colorHex: '#FF8A66', sessions: sessions);

  test('clock pads each part and lets hours pass 99', () {
    expect(clock(const Duration(hours: 1, minutes: 2, seconds: 3)), '01:02:03');
    expect(clock(const Duration(hours: 123, minutes: 59)), '123:59:00');
  });

  test('timeOfDay uses AM and PM, including around noon and midnight', () {
    expect(timeOfDay(DateTime(2026, 12, 8, 0, 5)), '12:05 AM');
    expect(timeOfDay(DateTime(2026, 12, 8, 9, 5)), '9:05 AM');
    expect(timeOfDay(DateTime(2026, 12, 8, 12, 0)), '12:00 PM');
    expect(timeOfDay(DateTime(2026, 12, 8, 23, 59)), '11:59 PM');
  });

  test('dates show Today, otherwise a full date with an ordinal day', () {
    expect(dayLabel(DateTime(2026, 12, 10, 1), now), 'Today');
    expect(
      dateTimeLabel(DateTime(2026, 12, 10, 11, 20), now),
      'Today, 11:20 AM',
    );
    expect(
      dateTimeLabel(DateTime(2026, 12, 8, 11, 20), now),
      'Tue, 8th Dec, 11:20 AM',
    );
    expect(dayLabel(DateTime(2026, 12, 9), now), 'Wed, 9th Dec');
    expect(dayLabel(DateTime(2025, 12, 3), now), 'Wed, 3rd Dec 2025');
  });

  test('ordinals cover every ending, including the teens', () {
    String day(int number) => dayLabel(DateTime(2026, 1, number), now);
    expect(day(1), endsWith(' 1st Jan'));
    expect(day(2), endsWith(' 2nd Jan'));
    expect(day(3), endsWith(' 3rd Jan'));
    expect(day(4), endsWith(' 4th Jan'));
    expect(day(11), endsWith(' 11th Jan'));
    expect(day(12), endsWith(' 12th Jan'));
    expect(day(13), endsWith(' 13th Jan'));
    expect(day(21), endsWith(' 21st Jan'));
    expect(day(22), endsWith(' 22nd Jan'));
    expect(day(23), endsWith(' 23rd Jan'));
    expect(day(31), endsWith(' 31st Jan'));
  });

  test('a session ending on a later day shows the date it ended', () {
    expect(
      sessionEndLabel(
        session(DateTime(2026, 12, 8, 9), DateTime(2026, 12, 8, 17, 30)),
        now,
      ),
      '5:30 PM',
    );
    expect(
      sessionEndLabel(
        session(DateTime(2026, 12, 8, 23), DateTime(2026, 12, 9, 1)),
        now,
      ),
      'Wed, 9th Dec, 1:00 AM',
    );
  });

  test('lengthLabel uses the largest sensible units', () {
    expect(lengthLabel(const Duration(hours: 1, minutes: 15)), '1h 15m');
    expect(lengthLabel(const Duration(minutes: 12, seconds: 30)), '12m');
    expect(lengthLabel(const Duration(seconds: 40)), '40s');
  });

  test('totals add finished sessions to the running one', () {
    final timer = timerWith([
      session(now.subtract(const Duration(minutes: 10))),
      session(
        now.subtract(const Duration(hours: 2)),
        now.subtract(const Duration(hours: 1)),
      ),
    ]);
    expect(timer.isRunning, isTrue);
    expect(timer.totalAt(now), const Duration(hours: 1, minutes: 10));
    expect(timer.currentAt(now), const Duration(minutes: 10));
    expect(timer.loggedSessions, hasLength(1));
  });

  test('a device clock behind the server never gives negative time', () {
    final timer = timerWith([session(now.add(const Duration(minutes: 5)))]);
    expect(timer.totalAt(now), Duration.zero);
    expect(timer.currentAt(now), Duration.zero);
  });

  test('logged sessions are newest first, whatever order they arrive in', () {
    final oldest = session(DateTime(2026, 12, 8, 9), DateTime(2026, 12, 8, 10));
    final newest = session(
      DateTime(2026, 12, 10, 9),
      DateTime(2026, 12, 10, 10),
    );
    final middle = session(DateTime(2026, 12, 9, 9), DateTime(2026, 12, 9, 10));
    final timer = timerWith([oldest, newest, middle]);
    expect(timer.loggedSessions, [newest, middle, oldest]);
    expect(timerMeta(timer, now), 'Last ran Today, 10:00 AM');
  });

  test('timerMeta describes each state', () {
    expect(timerMeta(timerWith(const []), now), 'Not started yet');
    expect(
      timerMeta(timerWith([session(DateTime(2026, 12, 10, 9, 5))]), now),
      'Started Today, 9:05 AM',
    );
    expect(
      timerMeta(timerWith([session(DateTime(2026, 12, 8, 11, 20))]), now),
      'Started Tue, 8th Dec, 11:20 AM',
    );
    expect(
      timerMeta(
        timerWith([
          session(DateTime(2026, 12, 9, 9), DateTime(2026, 12, 9, 10, 30)),
        ]),
        now,
      ),
      'Last ran Wed, 9th Dec, 10:30 AM',
    );
  });

  group('todayBars', () {
    test('places a session within the day', () {
      final bars = todayBars(
        timerWith([
          session(DateTime(2026, 12, 10, 6), DateTime(2026, 12, 10, 12)),
        ]),
        now,
      );
      expect(bars, hasLength(1));
      expect(bars.single.start, closeTo(0.25, 0.001));
      expect(bars.single.width, closeTo(0.25, 0.001));
    });

    test('cuts a session that began yesterday at midnight', () {
      final bars = todayBars(
        timerWith([
          session(DateTime(2026, 12, 9, 22), DateTime(2026, 12, 10, 6)),
        ]),
        now,
      );
      expect(bars.single.start, 0);
      expect(bars.single.width, closeTo(0.25, 0.001));
    });

    test('leaves out sessions from other days', () {
      final bars = todayBars(
        timerWith([
          session(DateTime(2026, 12, 9, 9), DateTime(2026, 12, 9, 10)),
        ]),
        now,
      );
      expect(bars, isEmpty);
    });

    test('keeps a running session up to now', () {
      final bars = todayBars(
        timerWith([session(DateTime(2026, 12, 10, 12))]),
        DateTime(2026, 12, 10, 18),
      );
      expect(bars.single.width, closeTo(0.25, 0.001));
    });
  });
}
