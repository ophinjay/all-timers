import '../format.dart';
import 'models.dart';

/// What Android and macOS need to alert the user that timers and projects' tasks
/// are ending soon.
///
/// They do the waiting, as they can be on time with the app closed or hidden,
/// and they remember which alerts have already happened. Anything that has
/// expired stays in the list, so that only what's gone is forgotten.
List<Map<String, Object>> endingSoonAlerts({
  required List<WorkTimer> timers,
  required List<Project> projects,
  required DateTime now,
}) {
  Map<String, Object>? alert(WorkTimer timer, String kind, String name) =>
      switch ((timer.endingSoonAt, timer.endsAt)) {
        (final at?, final endsAt?) => {
          'id': timer.id,
          'kind': kind,
          'name': name,
          'atMs': at.millisecondsSinceEpoch,
          'endsAtMs': endsAt.millisecondsSinceEpoch,
          'endsLabel': fixedDateTimeLabel(endsAt, now),
        },
        _ => null,
      };
  return [
    for (final timer in timers) ?alert(timer, 'timer', timer.name),
    for (final project in projects)
      if (project.taskTimer case final timer?)
        // The message says that it's a task in this project.
        ?alert(timer, 'task', project.name),
  ];
}
