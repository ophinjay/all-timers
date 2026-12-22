import 'models.dart';

/// Where a finished session may sit: no earlier than [lower] (null for no
/// limit) and no later than [upper].
class SessionBounds {
  const SessionBounds({required this.lower, required this.upper});

  final DateTime? lower;
  final DateTime upper;

  /// The longest it can be, or null if there's no limit.
  Duration? get longest => lower == null ? null : upper.difference(lower!);
}

/// The limits for [session], which is on [timer]: the end of the session before
/// it, or when the timer was created, and the start of the next one, or [now].
SessionBounds sessionBounds(
  WorkTimer timer,
  TimerSession session,
  DateTime now,
) {
  final others = [
    for (final other in timer.sessions)
      if (other.id != session.id) other,
  ]..sort((a, b) => a.startedAt.compareTo(b.startedAt));
  TimerSession? previous;
  TimerSession? next;
  for (final other in others) {
    if (other.startedAt.isBefore(session.startedAt)) {
      previous = other;
    } else {
      next ??= other;
    }
  }
  final created = timer.createdAt;
  // Time entered when the timer was made starts before it was, so it's only
  // held back by the sessions around it.
  final DateTime? lower =
      previous?.endedAt ??
      (created != null && !session.startedAt.isBefore(created)
          ? created
          : null);
  return SessionBounds(lower: lower, upper: next?.startedAt ?? now);
}

/// A session's new start and end.
class SessionFit {
  const SessionFit(this.start, this.end);

  final DateTime start;
  final DateTime end;
}

/// Gives [session] this [length], keeping its start where it is. If that would
/// run into the next session or the present, it ends there instead and starts
/// earlier. Null if the length doesn't fit between its neighbours.
SessionFit? fitSession(
  WorkTimer timer,
  TimerSession session,
  Duration length,
  DateTime now,
) {
  final bounds = sessionBounds(timer, session, now);
  var start = session.startedAt;
  var end = start.add(length);
  if (end.isAfter(bounds.upper)) {
    end = bounds.upper;
    start = end.subtract(length);
  }
  final lower = bounds.lower;
  if (lower != null && start.isBefore(lower)) return null;
  return SessionFit(start, end);
}
