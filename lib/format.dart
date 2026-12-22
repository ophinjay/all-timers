import 'data/models.dart';

String _pad(int value) => value.toString().padLeft(2, '0');

/// `01:02:03`. Hours keep growing past 99.
String clock(Duration duration) =>
    '${clockHours(duration)}:${clockMinutes(duration)}:${clockSeconds(duration)}';

String clockHours(Duration duration) => _pad(duration.inHours);
String clockMinutes(Duration duration) => _pad(duration.inMinutes % 60);
String clockSeconds(Duration duration) => _pad(duration.inSeconds % 60);

/// `9:05 AM`, `12:30 PM`.
String timeOfDay(DateTime time) {
  final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return '$hour:${_pad(time.minute)} ${time.hour < 12 ? 'AM' : 'PM'}';
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _ordinal(int day) {
  if (day >= 11 && day <= 13) return '${day}th';
  return switch (day % 10) {
    1 => '${day}st',
    2 => '${day}nd',
    3 => '${day}rd',
    _ => '${day}th',
  };
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// `Today`, or a date like `Tue, 8th Dec`, with the year if it isn't this one.
String dayLabel(DateTime time, DateTime now) {
  if (_sameDay(time, now)) return 'Today';
  return _dateLabel(time, now);
}

String _dateLabel(DateTime time, DateTime now) {
  final date =
      '${_weekdays[time.weekday - 1]}, ${_ordinal(time.day)} ${_months[time.month - 1]}';
  return time.year == now.year ? date : '$date ${time.year}';
}

/// `Today, 11:20 AM` or `Tue, 8th Dec, 11:20 AM`.
String dateTimeLabel(DateTime time, DateTime now) =>
    '${dayLabel(time, now)}, ${timeOfDay(time)}';

/// `Tue, 8th Dec, 11:20 AM`, even today. For notifications, which can still be
/// showing on another day.
String fixedDateTimeLabel(DateTime time, DateTime now) =>
    '${_dateLabel(time, now)}, ${timeOfDay(time)}';

/// When a logged session ended. Shows the date too if it ended on a later day
/// than it started.
String sessionEndLabel(TimerSession session, DateTime now) {
  final end = session.endedAt!;
  return _sameDay(session.startedAt, end)
      ? timeOfDay(end)
      : dateTimeLabel(end, now);
}

/// `1h 15m`, `12m` or `40s`.
String lengthLabel(Duration duration) {
  if (duration.inHours > 0) {
    return '${duration.inHours}h ${duration.inMinutes % 60}m';
  }
  if (duration.inMinutes > 0) return '${duration.inMinutes}m';
  return '${duration.inSeconds}s';
}

/// `45 min`, then `1h 35m` or `2h` from an hour up.
String taskMinutesLabel(int minutes) {
  if (minutes < 60) return '$minutes min';
  final rest = minutes % 60;
  return rest == 0 ? '${minutes ~/ 60}h' : '${minutes ~/ 60}h ${rest}m';
}

/// `2 days 3 hours`, `1 hour 30 minutes`.
String durationLabel(int minutes) {
  String? part(int count, String unit) =>
      count == 0 ? null : '$count $unit${count == 1 ? '' : 's'}';
  return [
    ?part(minutes ~/ 1440, 'day'),
    ?part(minutes ~/ 60 % 24, 'hour'),
    ?part(minutes % 60, 'minute'),
  ].join(' ');
}

String sessionCount(int count) =>
    '$count ${count == 1 ? 'session' : 'sessions'}';

/// `$1,240.00`.
String money(int cents) {
  final dollars = (cents ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+$)'),
    (_) => ',',
  );
  return '\$$dollars.${_pad(cents % 100)}';
}

/// `$60/h` or `$62.50/h`.
String rateLabel(int hourlyCents) {
  final amount = money(hourlyCents);
  return hourlyCents % 100 == 0
      ? '${amount.substring(0, amount.length - 3)}/h'
      : '$amount/h';
}

const _fullMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// `December`, with the year if it isn't this one.
String monthLabel(DateTime time, DateTime now) {
  final month = _fullMonths[time.month - 1];
  return time.year == now.year ? month : '$month ${time.year}';
}

/// The line under a timer's name in the list.
String timerMeta(WorkTimer timer, DateTime now) {
  final running = timer.runningSession;
  if (running != null) {
    return 'Started ${dateTimeLabel(running.startedAt, now)}';
  }
  final logged = timer.loggedSessions;
  if (logged.isEmpty) return 'Not started yet';
  return 'Last ran ${dateTimeLabel(logged.first.endedAt!, now)}';
}

/// `Ends Today, 5:00 PM`, or `Expired` once that has passed. Null if the timer
/// has no end time.
String? timerEndLabel(WorkTimer timer, DateTime now) {
  final endsAt = timer.endsAt;
  if (endsAt == null) return null;
  final verb = timer.isExpiredAt(now) ? 'Expired' : 'Ends';
  return '$verb ${dateTimeLabel(endsAt, now)}';
}

/// A stretch of today, as fractions of the day from 0 to 1.
class TodayBar {
  const TodayBar(this.start, this.width, this.sessionId);

  final double start;
  final double width;
  final String sessionId;
}

/// Where a timer's sessions fall within today.
List<TodayBar> todayBars(WorkTimer timer, DateTime now) {
  final midnight = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final dayLength = tomorrow.difference(midnight).inMilliseconds;
  final bars = <TodayBar>[];
  for (final session in timer.sessions.reversed) {
    final end = session.endedAt ?? now;
    if (!end.isAfter(midnight) || !session.startedAt.isBefore(tomorrow)) {
      continue;
    }
    final from = session.startedAt.isBefore(midnight)
        ? midnight
        : session.startedAt;
    final to = end.isAfter(tomorrow) ? tomorrow : end;
    final start = from.difference(midnight).inMilliseconds / dayLength;
    final width = to.difference(from).inMilliseconds / dayLength;
    bars.add(TodayBar(start, width, session.id));
  }
  return bars;
}
