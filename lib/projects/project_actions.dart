import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/timer_store.dart';
import '../widgets/dialogs.dart';

/// Asks first, then deletes these projects with all their tasks, telling the
/// user if that fails. Returns whether it was done.
Future<bool> confirmDeleteProjects(
  BuildContext context,
  TimerStore store,
  List<Project> projects,
) async {
  if (projects.isEmpty) return false;
  final one = projects.length == 1;
  final what = one ? projects.single.name : '${projects.length} projects';
  final confirmed = await showConfirmDialog(
    context,
    title: 'Delete $what?',
    message:
        'This deletes ${one ? 'the project' : 'the projects'} with all '
        '${one ? 'its' : 'their'} tasks and what they earned. '
        "You can't undo this.",
    action: 'Delete',
  );
  if (!confirmed || !context.mounted) return false;
  return tryOrTell(
    context,
    () => store.deleteProjects({for (final project in projects) project.id}),
    failure: "Couldn't delete $what.",
  );
}
