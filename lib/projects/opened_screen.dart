import 'package:material_ui/material_ui.dart';

import '../data/timer_store.dart';
import '../timers/timer_detail_screen.dart';
import 'project_screen.dart';

/// Opens whatever was tapped in the menu bar panel or a notification, which only
/// know its id: a timer, a project, or a project's timer, which opens the
/// project.
///
/// It may not have loaded yet, if the tap is what started the app.
class OpenedScreen extends StatefulWidget {
  const OpenedScreen({super.key, required this.store, required this.id});

  final TimerStore store;
  final String id;

  @override
  State<OpenedScreen> createState() => _OpenedScreenState();
}

class _OpenedScreenState extends State<OpenedScreen> {
  /// Kept, so that the page closes by itself if the project is deleted.
  String? _projectId;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        _projectId ??= store.projectIdFor(widget.id);
        return switch (_projectId) {
          final projectId? => ProjectScreen(store: store, projectId: projectId),
          null => TimerDetailScreen(store: store, timerId: widget.id),
        };
      },
    );
  }
}
