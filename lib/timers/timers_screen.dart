import 'package:material_ui/material_ui.dart';

import '../data/alert_settings.dart';
import '../data/models.dart';
import '../data/timer_store.dart';
import '../format.dart';
import '../projects/new_project_form.dart';
import '../projects/project_actions.dart';
import '../projects/project_screen.dart';
import '../projects/project_tile.dart';
import '../theme.dart';
import '../widgets/blocks_widgets.dart';
import '../widgets/dialogs.dart';
import '../widgets/logo.dart';
import '../widgets/selection.dart';
import 'timer_actions.dart';
import 'alert_sound_dialog.dart';
import 'new_timer_form.dart';
import 'timer_detail_screen.dart';

/// Who is signed in, for the account button and the welcome message.
class AccountInfo {
  const AccountInfo({required this.name, required this.email, this.photoUrl});

  final String name;
  final String email;
  final String? photoUrl;

  String get firstName => name.trim().split(RegExp(r'\s+')).first;
  String get initial =>
      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
}

class TimersScreen extends StatefulWidget {
  const TimersScreen({
    super.key,
    required this.store,
    required this.account,
    required this.onSignOut,
    this.alertSettings,
  });

  final TimerStore store;
  final AccountInfo account;

  /// Null if this device has no alerts to set.
  final AlertSettings? alertSettings;
  final Future<void> Function() onSignOut;

  @override
  State<TimersScreen> createState() => _TimersScreenState();
}

class _TimersScreenState extends State<TimersScreen>
    with WidgetsBindingObserver {
  TimerStore get _store => widget.store;

  /// Chosen once the data has loaded, see [_defaultTab].
  _HomeTab? _tab;

  /// The timers picked for a bulk action, or null when not selecting. Never
  /// empty, as unselecting the last one stops selecting.
  Set<String>? _selectedIds;

  @override
  void initState() {
    super.initState();
    _store.addListener(_dropMissingFromSelection);
    WidgetsBinding.instance.addObserver(this);
    _store.load();
  }

  @override
  void dispose() {
    _store.removeListener(_dropMissingFromSelection);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Timers and projects can be deleted elsewhere while they're selected here.
  void _dropMissingFromSelection() {
    final selected = _selectedIds;
    if (selected == null) return;
    final remaining = {
      for (final timer in _store.timers)
        if (selected.contains(timer.id)) timer.id,
      for (final project in _store.projects)
        if (selected.contains(project.id)) project.id,
    };
    if (remaining.length != selected.length) _setSelection(remaining);
  }

  void _setSelection(Set<String>? ids) =>
      setState(() => _selectedIds = ids == null || ids.isEmpty ? null : ids);

  void _toggleSelected(String id) {
    final selected = _selectedIds ?? const {};
    _setSelection(
      selected.contains(id) ? selected.difference({id}) : {...selected, id},
    );
  }

  Future<void> _runOnSelected(TimerAction action) async {
    final timers = [
      for (final timer in _store.timers)
        if (_selectedIds?.contains(timer.id) ?? false) timer,
    ];
    final done = await confirmTimerAction(context, _store, action, timers);
    // After a failure the selection stays, ready to try again.
    if (done && mounted) _setSelection(null);
  }

  Future<void> _deleteSelectedProjects() async {
    final projects = [
      for (final project in _store.projects)
        if (_selectedIds?.contains(project.id) ?? false) project,
    ];
    final done = await confirmDeleteProjects(context, _store, projects);
    if (done && mounted) _setSelection(null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Catch up on anything that changed while the app was in the background.
    if (state == AppLifecycleState.resumed) _store.load();
  }

  void _open(WorkTimer timer) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TimerDetailScreen(store: _store, timerId: timer.id),
      ),
    );
  }

  Future<void> _toggle(WorkTimer timer) => toggleTimer(context, _store, timer);

  void _addTimer() {
    // From the welcome screen there's no tab yet, and this is where it goes.
    if (_store.isEmpty) _tab = _HomeTab.timers;
    showForm(context, NewTimerForm(store: _store));
  }

  void _addProject() {
    // So that it's on screen once it's been created.
    _showTab(_HomeTab.projects);
    showForm(context, NewProjectForm(store: _store));
  }

  void _openProject(Project project) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProjectScreen(store: _store, projectId: project.id),
      ),
    );
  }

  /// Projects, unless only timers are running.
  _HomeTab get _defaultTab {
    final projectRunning = _store.projects.any(
      (project) => project.taskTimer?.isRunning ?? false,
    );
    final timerRunning = _store.timers.any((timer) => timer.isRunning);
    return !projectRunning && timerRunning
        ? _HomeTab.timers
        : _HomeTab.projects;
  }

  void _showTab(_HomeTab tab) => setState(() {
    _tab = tab;
    _selectedIds = null;
  });

  /// Projects with a task, running or paused, come first, under their own heading when
  /// there are others too.
  _Tiles _projectTiles(bool wide) {
    final running = [
      for (final project in _store.projects)
        if (project.taskTimer != null) project,
    ];
    final others = [
      for (final project in _store.projects)
        if (!running.contains(project)) project,
    ];
    final selectedIds = _selectedIds;
    _TileSection section(String? title, List<Project> projects) =>
        _TileSection(title, projects.length, (index) {
          final project = projects[index];
          return ProjectTile(
            project: project,
            now: _store.now,
            wide: wide,
            isBusy:
                _store.isBusy(project.id) ||
                (project.timer != null && _store.isBusy(project.timer!.id)),
            isSelected: selectedIds?.contains(project.id),
            onOpen: () => selectedIds == null
                ? _openProject(project)
                : _toggleSelected(project.id),
            onLongPress: () => _toggleSelected(project.id),
            onToggle: project.taskTimer == null
                ? null
                : () => toggleTimer(context, _store, project.taskTimer!),
          );
        });
    final split = running.isNotEmpty && others.isNotEmpty;
    return _Tiles([
      if (running.isNotEmpty) section(split ? 'Running' : null, running),
      if (others.isNotEmpty) section(split ? 'Others' : null, others),
    ]);
  }

  Widget _selectionBar(bool wide, Set<String> selectedIds, _HomeTab tab) {
    final VoidCallback onSelectAll;
    final int total;
    final List<Widget> actions;
    switch (tab) {
      case _HomeTab.timers:
        final selected = [
          for (final timer in _store.timers)
            if (selectedIds.contains(timer.id)) timer,
        ];
        final isBusy = selected.any((timer) => _store.isBusy(timer.id));
        VoidCallback? run(TimerAction action) =>
            isBusy || !action.appliesTo(selected)
            ? null
            : () => _runOnSelected(action);
        total = _store.timers.length;
        onSelectAll = () =>
            _setSelection({for (final timer in _store.timers) timer.id});
        actions = [
          OutlinedPillButton(
            label: TimerAction.reset.label,
            icon: TimerAction.reset.icon,
            onPressed: run(TimerAction.reset),
          ),
          PillButton(
            label: TimerAction.delete.label,
            icon: TimerAction.delete.icon,
            onPressed: run(TimerAction.delete),
          ),
        ];
      case _HomeTab.projects:
        final isBusy = _store.projects.any(
          (project) =>
              selectedIds.contains(project.id) && _store.isBusy(project.id),
        );
        total = _store.projects.length;
        onSelectAll = () =>
            _setSelection({for (final project in _store.projects) project.id});
        actions = [
          PillButton(
            label: 'Delete',
            icon: Icons.delete_outline_rounded,
            onPressed: isBusy ? null : _deleteSelectedProjects,
          ),
        ];
    }
    return _SelectionBar(
      wide: wide,
      selectedCount: selectedIds.length,
      totalCount: total,
      onSelect: () => _setSelection(null),
      onSelectAll: onSelectAll,
      actions: actions,
    );
  }

  Widget _timerTile(WorkTimer timer, {required bool wide}) {
    final selectedIds = _selectedIds;
    void onOpen() =>
        selectedIds == null ? _open(timer) : _toggleSelected(timer.id);
    final isBusy = _store.isBusy(timer.id);
    return wide
        ? _WideTile(
            timer: timer,
            now: _store.now,
            isBusy: isBusy,
            isSelected: selectedIds?.contains(timer.id),
            onOpen: onOpen,
            onLongPress: () => _toggleSelected(timer.id),
            onToggle: () => _toggle(timer),
          )
        : _PhoneTile(
            timer: timer,
            now: _store.now,
            isBusy: isBusy,
            isSelected: selectedIds?.contains(timer.id),
            onOpen: onOpen,
            onLongPress: () => _toggleSelected(timer.id),
            onToggle: () => _toggle(timer),
          );
  }

  @override
  Widget build(BuildContext context) {
    final selectedIds = _selectedIds;
    // Going back leaves selection first, rather than the app.
    return PopScope(
      canPop: selectedIds == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _setSelection(null);
      },
      child: Scaffold(
        body: SafeArea(
          child: ListenableBuilder(
            listenable: _store,
            builder: (context, _) {
              if (_store.isLoading) {
                return const Center(child: WaitingIndicator());
              }
              if (_store.loadFailed && _store.isEmpty) {
                return _LoadFailed(onRetry: _store.load);
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= wideLayoutWidth;
                  final accountButton = _AccountButton(
                    account: widget.account,
                    alertSettings: widget.alertSettings,
                    onSignOut: widget.onSignOut,
                    size: wide ? 52 : 44,
                  );
                  if (_store.isEmpty) {
                    return _Welcome(
                      wide: wide,
                      firstName: widget.account.firstName,
                      accountButton: accountButton,
                      onAdd: _addTimer,
                      onAddProject: _addProject,
                    );
                  }
                  final tab = _tab ??= _defaultTab;
                  final selectionBar = selectedIds == null
                      ? null
                      : _selectionBar(wide, selectedIds, tab);
                  final heading = _HomeHeading(
                    tab: tab,
                    wide: wide,
                    status: _store.loadFailed ? "Can't reach server" : null,
                    onSelect: _showTab,
                  );
                  final (addLabel, onAdd, emptyText, tiles) = switch (tab) {
                    _HomeTab.timers => (
                      'New timer',
                      _addTimer,
                      'No timers yet. Add one for something you want to track.',
                      _Tiles.single(
                        _store.timers.length,
                        (index) => _timerTile(_store.timers[index], wide: wide),
                      ),
                    ),
                    _HomeTab.projects => (
                      'New project',
                      _addProject,
                      'No projects yet. Add one to log paid work and see what '
                          'it earns.',
                      _projectTiles(wide),
                    ),
                  };
                  return wide
                      ? _WideList(
                          key: ValueKey(tab),
                          heading: heading,
                          accountButton: accountButton,
                          addLabel: addLabel,
                          onAdd: onAdd,
                          emptyText: emptyText,
                          tiles: tiles,
                          selectionBar: selectionBar,
                        )
                      : _PhoneList(
                          key: ValueKey(tab),
                          heading: heading,
                          menuButton: _TabMenuButton(
                            tab: tab,
                            store: _store,
                            onSelect: _showTab,
                          ),
                          accountButton: accountButton,
                          addLabel: addLabel,
                          onAdd: onAdd,
                          emptyText: emptyText,
                          tiles: tiles,
                          selectionBar: selectionBar,
                        );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Starts or pauses a timer, telling the user if that fails.
Future<void> toggleTimer(
  BuildContext context,
  TimerStore store,
  WorkTimer timer,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await store.toggle(timer);
  } catch (_) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          "Couldn't ${timer.isRunning ? 'pause' : 'start'} ${timer.name}. "
          'Check your connection and try again.',
        ),
      ),
    );
  }
}

class WaitingIndicator extends StatelessWidget {
  const WaitingIndicator({super.key});

  @override
  Widget build(BuildContext context) =>
      const CircularProgressIndicator(color: BlocksColors.ink);
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Couldn't load your timers",
              textAlign: TextAlign.center,
              style: BlocksType.display(26, 32),
            ),
            const SizedBox(height: 8),
            Text(
              'Check your connection and try again.',
              textAlign: TextAlign.center,
              style: BlocksType.body(16, 24, color: BlocksColors.inkMuted),
            ),
            const SizedBox(height: 20),
            PillButton(label: 'Try again', onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}

class _AccountButton extends StatelessWidget {
  const _AccountButton({
    required this.account,
    required this.alertSettings,
    required this.onSignOut,
    required this.size,
  });

  final AccountInfo account;
  final AlertSettings? alertSettings;
  final Future<void> Function() onSignOut;
  final double size;

  @override
  Widget build(BuildContext context) {
    final photo = account.photoUrl;
    return PopupMenuButton<void>(
      tooltip: 'Account',
      position: PopupMenuPosition.under,
      color: BlocksColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: BlocksColors.ink, width: 2),
      ),
      itemBuilder: (_) => [
        PopupMenuItem<void>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                account.name,
                style: BlocksType.body(16, 22, weight: FontWeight.w800),
              ),
              Text(
                account.email,
                style: BlocksType.body(14, 20, color: BlocksColors.textMuted),
              ),
            ],
          ),
        ),
        if (alertSettings case final settings?)
          PopupMenuItem<void>(
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => AlertSoundDialog(settings: settings),
            ),
            child: Text(
              'Alert sound',
              style: BlocksType.body(15, 20, weight: FontWeight.w700),
            ),
          ),
        PopupMenuItem<void>(
          onTap: onSignOut,
          child: Text(
            'Sign out',
            style: BlocksType.body(15, 20, weight: FontWeight.w700),
          ),
        ),
      ],
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: BlocksColors.ink,
        foregroundImage: photo == null ? null : NetworkImage(photo),
        onForegroundImageError: photo == null ? null : (_, _) {},
        child: Text(
          account.initial,
          style: BlocksType.body(
            size * 0.38,
            size * 0.5,
            weight: FontWeight.w800,
            color: BlocksColors.surface,
          ),
        ),
      ),
    );
  }
}

enum _HomeTab {
  timers('Timers'),
  projects('Projects');

  const _HomeTab(this.label);

  final String label;
}

/// The home page's title, which also switches between timers and projects.
class _HomeHeading extends StatelessWidget {
  const _HomeHeading({
    required this.tab,
    required this.wide,
    required this.status,
    required this.onSelect,
  });

  final _HomeTab tab;
  final bool wide;

  /// Only for a problem; null when all is well.
  final String? status;
  final ValueChanged<_HomeTab> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              // On a phone the menu switches, so only the current one shows.
              for (final other in _HomeTab.values)
                if (wide || other == tab) ...[
                  if (wide && other != _HomeTab.values.first)
                    SizedBox(width: wide ? 24 : 16),
                  Semantics(
                    button: wide,
                    selected: other == tab,
                    child: InkWell(
                      onTap: wide ? () => onSelect(other) : null,
                      borderRadius: BorderRadius.circular(12),
                      child: Text(
                        other.label,
                        style: BlocksType.display(
                          wide ? 52 : 38,
                          wide ? 56 : 42,
                          color: other == tab
                              ? BlocksColors.ink
                              : BlocksColors.ink.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                  ),
                ],
            ],
          ),
        ),
        if (status case final status?) ...[
          const SizedBox(height: 4),
          Text(
            status,
            style: BlocksType.body(
              wide ? 15 : 14,
              wide ? 22 : 20,
              color: BlocksColors.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

/// Phone only. Shows the logo, which opens a sheet from the bottom for
/// switching between projects and timers; the icon is a burger while it's open.
class _TabMenuButton extends StatefulWidget {
  const _TabMenuButton({
    required this.tab,
    required this.store,
    required this.onSelect,
  });

  final _HomeTab tab;
  final TimerStore store;
  final ValueChanged<_HomeTab> onSelect;

  @override
  State<_TabMenuButton> createState() => _TabMenuButtonState();
}

class _TabMenuButtonState extends State<_TabMenuButton> {
  bool _open = false;

  Future<void> _show() async {
    setState(() => _open = true);
    final picked = await showModalBottomSheet<_HomeTab>(
      context: context,
      useSafeArea: true,
      backgroundColor: BlocksColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final tab in _HomeTab.values)
                _TabMenuItem(
                  tab: tab,
                  selected: tab == widget.tab,
                  status: switch (tab) {
                    _HomeTab.timers => widget.store.timersStatus,
                    _HomeTab.projects => widget.store.projectsStatus,
                  },
                  onTap: () => Navigator.of(sheetContext).pop(tab),
                ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() => _open = false);
    if (picked != null) widget.onSelect(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Menu',
      child: InkWell(
        key: const ValueKey('home-menu'),
        onTap: _show,
        customBorder: const CircleBorder(),
        child: SizedBox.square(
          dimension: 44,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _open
                ? const Icon(
                    Icons.menu_rounded,
                    key: ValueKey('burger'),
                    size: 32,
                    color: BlocksColors.ink,
                  )
                : const Center(
                    key: ValueKey('logo'),
                    child: WorkTimerLogo(size: 40),
                  ),
          ),
        ),
      ),
    );
  }
}

class _TabMenuItem extends StatelessWidget {
  const _TabMenuItem({
    required this.tab,
    required this.selected,
    required this.status,
    required this.onTap,
  });

  final _HomeTab tab;
  final bool selected;
  final String status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tab.label,
                      style: BlocksType.display(
                        32,
                        38,
                        color: selected
                            ? BlocksColors.ink
                            : BlocksColors.ink.withValues(alpha: 0.35),
                      ),
                    ),
                    Text(
                      status,
                      style: BlocksType.body(
                        14,
                        20,
                        color: BlocksColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                const Icon(Icons.check_rounded, color: BlocksColors.ink),
            ],
          ),
        ),
      ),
    );
  }
}

/// What's in a list on the home page.
class _Tiles {
  const _Tiles(this.sections);

  _Tiles.single(int count, Widget Function(int index) build)
    : sections = [if (count > 0) _TileSection(null, count, build)];

  final List<_TileSection> sections;

  int get count => sections.fold(0, (sum, section) => sum + section.count);
}

/// Tiles under an optional heading.
class _TileSection {
  const _TileSection(this.title, this.count, this.build);

  final String? title;
  final int count;
  final Widget Function(int index) build;
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) =>
      Text(title, style: BlocksType.display(20, 26, weight: FontWeight.w700));
}

TextStyle get _emptyStyle =>
    BlocksType.body(16, 24, color: BlocksColors.inkMuted);

class _PhoneList extends StatelessWidget {
  const _PhoneList({
    super.key,
    required this.heading,
    required this.menuButton,
    required this.accountButton,
    required this.addLabel,
    required this.onAdd,
    required this.emptyText,
    required this.tiles,
    required this.selectionBar,
  });

  final Widget heading;
  final Widget menuButton;
  final Widget accountButton;
  final String addLabel;
  final VoidCallback onAdd;
  final String emptyText;
  final _Tiles tiles;

  /// Null when not selecting.
  final Widget? selectionBar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                menuButton,
                const SizedBox(width: 12),
                Expanded(child: heading),
                const SizedBox(width: 12),
                accountButton,
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: tiles.count == 0
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(emptyText, style: _emptyStyle),
                  )
                : ListView(
                    children: [
                      for (final (i, section) in tiles.sections.indexed) ...[
                        if (section.title case final title?)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              4,
                              i == 0 ? 0 : 14,
                              4,
                              8,
                            ),
                            child: _SectionTitle(title),
                          ),
                        for (var j = 0; j < section.count; j++) ...[
                          if (j > 0) const SizedBox(height: 10),
                          section.build(j),
                        ],
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          selectionBar ??
              OutlinedPillButton(
                label: addLabel,
                icon: Icons.add_rounded,
                onPressed: onAdd,
              ),
        ],
      ),
    );
  }
}

class _PhoneTile extends StatelessWidget {
  const _PhoneTile({
    required this.timer,
    required this.now,
    required this.isBusy,
    required this.isSelected,
    required this.onOpen,
    required this.onLongPress,
    required this.onToggle,
  });

  final WorkTimer timer;
  final DateTime now;
  final bool isBusy;

  /// Null when not selecting.
  final bool? isSelected;
  final VoidCallback onOpen;
  final VoidCallback onLongPress;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: timerBackground(timer),
      shape: tileShape(26, isSelected),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NameWithBadge(
                      name: timer.name,
                      isExpired: timer.isExpiredAt(now),
                      style: BlocksType.display(
                        17,
                        22,
                        weight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        clock(timer.totalAt(now)),
                        style: BlocksType.clock(30, 36),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        timerMeta(timer, now),
                        ?timerEndLabel(timer, now),
                      ].join('\n'),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: BlocksType.body(
                        13,
                        18,
                        color: BlocksColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isSelected case final isSelected?)
                SelectionMark(isSelected: isSelected, isBusy: isBusy)
              else
                TimerToggleButton(
                  isRunning: timer.isRunning,
                  isBusy: isBusy,
                  timerName: timer.name,
                  onPressed: onToggle,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WideList extends StatelessWidget {
  const _WideList({
    super.key,
    required this.heading,
    required this.accountButton,
    required this.addLabel,
    required this.onAdd,
    required this.emptyText,
    required this.tiles,
    required this.selectionBar,
  });

  final Widget heading;
  final Widget accountButton;
  final String addLabel;
  final VoidCallback onAdd;
  final String emptyText;
  final _Tiles tiles;

  /// Null when not selecting.
  final Widget? selectionBar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: Column(
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(40, 40, 40, 28),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const WorkTimerLogo(size: 52),
                              const SizedBox(width: 20),
                              Expanded(child: heading),
                              const SizedBox(width: 12),
                              PillButton(
                                label: addLabel,
                                icon: Icons.add_rounded,
                                height: 52,
                                onPressed: onAdd,
                              ),
                              const SizedBox(width: 12),
                              accountButton,
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (tiles.count == 0)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(40, 0, 40, 40),
                      sliver: SliverToBoxAdapter(
                        child: Text(emptyText, style: _emptyStyle),
                      ),
                    ),
                  for (final section in tiles.sections) ...[
                    if (section.title case final title?)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(40, 0, 40, 12),
                        sliver: SliverToBoxAdapter(child: _SectionTitle(title)),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(40, 0, 40, 28),
                      sliver: SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 400,
                              mainAxisExtent: 210,
                              mainAxisSpacing: 16,
                              crossAxisSpacing: 16,
                            ),
                        itemCount: section.count,
                        itemBuilder: (_, index) => section.build(index),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (selectionBar case final bar?)
              Padding(
                padding: const EdgeInsets.fromLTRB(40, 12, 40, 20),
                child: bar,
              ),
          ],
        ),
      ),
    );
  }
}

class _WideTile extends StatelessWidget {
  const _WideTile({
    required this.timer,
    required this.now,
    required this.isBusy,
    required this.isSelected,
    required this.onOpen,
    required this.onLongPress,
    required this.onToggle,
  });

  final WorkTimer timer;
  final DateTime now;
  final bool isBusy;

  /// Null when not selecting.
  final bool? isSelected;
  final VoidCallback onOpen;
  final VoidCallback onLongPress;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: timerBackground(timer),
      shape: tileShape(30, isSelected),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NameWithBadge(
                name: timer.name,
                isExpired: timer.isExpiredAt(now),
                style: BlocksType.display(22, 28, weight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  clock(timer.totalAt(now)),
                  style: BlocksType.clock(50, 58, spacing: -1),
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        timerMeta(timer, now),
                        ?timerEndLabel(timer, now),
                      ].join('\n'),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: BlocksType.body(
                        14,
                        20,
                        color: BlocksColors.inkMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (isSelected case final isSelected?)
                    SelectionMark(isSelected: isSelected, isBusy: isBusy)
                  else
                    TimerToggleButton(
                      isRunning: timer.isRunning,
                      isBusy: isBusy,
                      timerName: timer.name,
                      onPressed: onToggle,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The bulk actions, shown below the list while selecting.
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.wide,
    required this.selectedCount,
    required this.totalCount,
    required this.onSelect,
    required this.onSelectAll,
    required this.actions,
  });

  final bool wide;
  final int selectedCount;
  final int totalCount;

  /// Stops selecting.
  final VoidCallback onSelect;
  final VoidCallback onSelectAll;

  /// Buttons, in order, the last being the main one.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final controls = [
      IconButton(
        onPressed: onSelect,
        tooltip: 'Stop selecting',
        icon: const Icon(Icons.close_rounded, color: BlocksColors.ink),
      ),
      const SizedBox(width: 4),
      Expanded(
        child: Text(
          '$selectedCount selected',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BlocksType.body(16, 22, weight: FontWeight.w800),
        ),
      ),
      if (selectedCount < totalCount)
        TextButton(
          onPressed: onSelectAll,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 44),
            foregroundColor: BlocksColors.ink,
            textStyle: BlocksType.body(15, 20, weight: FontWeight.w700),
          ),
          child: const Text('Select all'),
        ),
    ];
    if (wide) {
      return Row(
        children: [
          ...controls,
          for (final action in actions) ...[const SizedBox(width: 12), action],
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: controls),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final (i, action) in actions.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: action),
            ],
          ],
        ),
      ],
    );
  }
}

/// A timer's colour identifies it, so it stays the same when paused.
Color timerBackground(WorkTimer timer) =>
    BlocksColors.forHex(timer.colorHex).bright;

class _Welcome extends StatelessWidget {
  const _Welcome({
    required this.wide,
    required this.firstName,
    required this.accountButton,
    required this.onAdd,
    required this.onAddProject,
  });

  final bool wide;
  final String firstName;
  final Widget accountButton;
  final VoidCallback onAdd;
  final VoidCallback onAddProject;

  @override
  Widget build(BuildContext context) {
    final heading = Text(
      firstName.isEmpty ? 'Welcome' : 'Welcome, $firstName',
      style: wide ? BlocksType.display(52, 56) : BlocksType.display(38, 42),
    );
    final intro = Text(
      'Your account is ready. Add a timer for the first thing you want to track, '
      'or a project for paid work.',
      style: BlocksType.body(
        wide ? 18 : 16,
        wide ? 27 : 24,
        color: BlocksColors.inkMuted,
      ),
    );
    final button = PillButton(
      label: 'Create your first timer',
      onPressed: onAdd,
    );
    final projectButton = OutlinedPillButton(
      label: 'Create a project',
      onPressed: onAddProject,
    );
    final tints = [
      for (final color in BlocksColors.timerColors) color.pale,
      if (!wide) ...[BlocksColors.track, BlocksColors.track],
    ];
    final blocks = GridView.count(
      crossAxisCount: wide ? 4 : 2,
      mainAxisSpacing: wide ? 16 : 10,
      crossAxisSpacing: wide ? 16 : 10,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: wide ? 1.3 : 1.25,
      shrinkWrap: true,
      children: [
        for (final tint in tints)
          DecoratedBox(
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(wide ? 30 : 26),
            ),
          ),
      ],
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            wide ? 40 : 20,
            wide ? 40 : 16,
            wide ? 40 : 20,
            24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: 12),
                  accountButton,
                ],
              ),
              const SizedBox(height: 10),
              intro,
              const SizedBox(height: 24),
              if (wide) ...[
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [button, projectButton],
                ),
                const SizedBox(height: 36),
                blocks,
              ] else ...[
                blocks,
                const SizedBox(height: 24),
                SizedBox(width: double.infinity, child: button),
                const SizedBox(height: 10),
                SizedBox(width: double.infinity, child: projectButton),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
