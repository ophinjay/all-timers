import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/timer_store.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/blocks_widgets.dart';
import '../widgets/dialogs.dart';
import '../widgets/slide_up_sheet.dart';
import 'edit_session_form.dart';
import 'expiry_split.dart';
import 'timer_actions.dart';
import 'timers_screen.dart';

/// A timer on its own full page. It keeps running here and in the list, because
/// its time always comes from the session's start time.
class TimerDetailScreen extends StatefulWidget {
  const TimerDetailScreen({
    super.key,
    required this.store,
    required this.timerId,
  });

  final TimerStore store;
  final String timerId;

  @override
  State<TimerDetailScreen> createState() => _TimerDetailScreenState();
}

class _TimerDetailScreenState extends State<TimerDetailScreen>
    with SingleTickerProviderStateMixin {
  /// How far the sessions sheet is open, from 0 to 1.
  late final _sheet = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  /// Kept so that the page still has something to show while it closes.
  WorkTimer? _lastTimer;

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  void _editSession(WorkTimer timer, TimerSession session) => showForm(
    context,
    EditSessionForm(
      store: widget.store,
      timer: timer,
      session: session,
      onDelete: () => _deleteSession(timer, session),
    ),
  );

  Future<void> _deleteSession(WorkTimer timer, TimerSession session) async {
    final now = widget.store.now;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete this session?',
      message:
          '${timeOfDay(session.startedAt)} – ${sessionEndLabel(session, now)} '
          '(${lengthLabel(session.lengthAt(now))}) will be taken off '
          "${timer.name}. You can't undo this.",
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await tryOrTell(
      context,
      () => widget.store.deleteSession(timer, session),
      failure: "Couldn't delete the session.",
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final current = store.timerById(widget.timerId);
        // Deleted, here or on another device.
        if (current == null && !store.isLoading && !store.loadFailed) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) closePage(this.context);
          });
        }
        final timer = _lastTimer = current ?? _lastTimer;
        if (timer == null) return const Scaffold();
        final now = store.now;
        void toggle() {
          if (current != null) toggleTimer(context, store, current);
        }

        final moreButton = TimerMoreButton(store: store, timer: timer);
        // Space starts or pauses the timer. Holding it down only counts once.
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(
              LogicalKeyboardKey.space,
              includeRepeats: false,
            ): toggle,
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                slideSheet(_sheet, open: false),
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: timerBackground(timer),
              body: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final sideBySide = width >= sideBySideWidth;
                  final useTable = width >= wideLayoutWidth;
                  final page = SafeArea(
                    bottom: false,
                    child: _TimerPage(
                      timer: timer,
                      now: now,
                      isBusy: store.isBusy(timer.id),
                      onToggle: toggle,
                      moreButton: moreButton,
                      onEditSession: (session) => _editSession(timer, session),
                      isSessionBusy: (session) => store.isBusy(session.id),
                      layout: sideBySide
                          ? _PageLayout.sideBySide
                          : useTable
                          ? _PageLayout.desktop
                          : _PageLayout.phone,
                    ),
                  );
                  if (sideBySide) return page;
                  return SlideUpSheet(
                    animation: _sheet,
                    closeLabel: 'Close sessions',
                    panelBuilder: (context, sheet) => _SessionsPanel(
                      timer: timer,
                      now: now,
                      useTable: useTable,
                      onEdit: (session) => _editSession(timer, session),
                      isBusy: (session) => store.isBusy(session.id),
                      sheet: sheet,
                    ),
                    child: page,
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

enum _PageLayout { phone, desktop, sideBySide }

/// The timer itself, with its sessions beside it if there's room.
class _TimerPage extends StatelessWidget {
  const _TimerPage({
    required this.timer,
    required this.now,
    required this.isBusy,
    required this.onToggle,
    required this.moreButton,
    required this.onEditSession,
    required this.isSessionBusy,
    required this.layout,
  });

  final WorkTimer timer;
  final DateTime now;
  final bool isBusy;
  final VoidCallback onToggle;
  final Widget moreButton;
  final ValueChanged<TimerSession> onEditSession;
  final bool Function(TimerSession) isSessionBusy;
  final _PageLayout layout;

  Widget _clock(double size, double height, double spacing) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      clock(timer.totalAt(now)),
      style: BlocksType.clock(size, height, spacing: spacing),
    ),
  );

  Widget _sessionLine(double size, double height) => Text(
    timer.isRunning
        ? 'This session ${clock(timer.currentAt(now))}'
        : 'Start to begin a new session',
    style: BlocksType.clock(
      size,
      height,
      weight: FontWeight.w600,
      color: BlocksColors.inkMuted,
    ),
  );

  /// When the timer ends or, once it has, its time before and after that.
  List<Widget> _endTime(double size, double height) {
    final label = timerEndLabel(timer, now);
    if (label == null) return const [];
    return [
      Text(
        label,
        style: BlocksType.body(size, height, weight: FontWeight.w700),
      ),
      if (timer.isExpiredAt(now)) ...[
        const SizedBox(height: 16),
        ExpirySplit(timer: timer, now: now),
      ],
    ];
  }

  Widget get _pillToggle => SizedBox(
    width: 200,
    child: PillButton(
      label: timer.isRunning ? 'Pause' : 'Start',
      height: 72,
      isLoading: isBusy,
      onPressed: onToggle,
    ),
  );

  Widget get _phoneTopBar => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
    child: Row(
      children: [
        const BackButton(color: BlocksColors.ink),
        Expanded(
          child: Text(
            timer.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BlocksType.display(21, 26, weight: FontWeight.w700),
          ),
        ),
        moreButton,
      ],
    ),
  );

  Widget _desktopTopBar(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 12, 16, 0),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TextButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded),
          label: const Text('All timers'),
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: EdgeInsets.zero,
            foregroundColor: BlocksColors.ink,
            textStyle: BlocksType.body(15, 20, weight: FontWeight.w700),
          ),
        ),
        moreButton,
      ],
    ),
  );

  /// Fills the space above the sessions tab, shrinking in a short window so
  /// that the button always stays in view.
  Widget _centred(List<Widget> children) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    child: LayoutBuilder(
      builder: (context, constraints) => Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: constraints.maxWidth,
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ),
    ),
  );

  Widget get _besideSessions => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        flex: 3,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(timer.name, style: BlocksType.display(44, 50)),
              const SizedBox(height: 56),
              _clock(128, 136, -5),
              const SizedBox(height: 8),
              _sessionLine(17, 24),
              ..._endTime(17, 24),
              const SizedBox(height: 36),
              _pillToggle,
            ],
          ),
        ),
      ),
      Expanded(
        flex: 2,
        child: Container(
          margin: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: BlocksColors.surface,
            borderRadius: BorderRadius.circular(32),
          ),
          clipBehavior: Clip.antiAlias,
          child: _SessionsPanel(
            timer: timer,
            now: now,
            useTable: true,
            onEdit: onEditSession,
            isBusy: isSessionBusy,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        layout == _PageLayout.phone ? _phoneTopBar : _desktopTopBar(context),
        Expanded(
          child: switch (layout) {
            _PageLayout.phone => _centred([
              _clock(84, 92, -3),
              const SizedBox(height: 4),
              _sessionLine(15, 22),
              ..._endTime(15, 22),
              const SizedBox(height: 32),
              TimerToggleButton(
                isRunning: timer.isRunning,
                isBusy: isBusy,
                timerName: timer.name,
                onPressed: onToggle,
                size: 96,
              ),
            ]),
            _PageLayout.desktop => _centred([
              Text(
                timer.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BlocksType.display(40, 46),
              ),
              const SizedBox(height: 8),
              _clock(128, 136, -5),
              const SizedBox(height: 4),
              _sessionLine(17, 24),
              ..._endTime(17, 24),
              const SizedBox(height: 28),
              _pillToggle,
            ]),
            _PageLayout.sideBySide => _besideSessions,
          },
        ),
      ],
    );
  }
}

/// How far a session row's text sits inside its highlight.
const _rowInset = 8.0;

class _SessionsPanel extends StatefulWidget {
  const _SessionsPanel({
    required this.timer,
    required this.now,
    required this.useTable,
    required this.onEdit,
    required this.isBusy,
    this.sheet,
  });

  final WorkTimer timer;
  final DateTime now;
  final bool useTable;
  final ValueChanged<TimerSession> onEdit;
  final bool Function(TimerSession) isBusy;

  /// Null when the panel is always in view.
  final SheetControls? sheet;

  @override
  State<_SessionsPanel> createState() => _SessionsPanelState();
}

class _SessionsPanelState extends State<_SessionsPanel> {
  bool _newestFirst = true;
  String? _hoveredSessionId;
  String? _selectedSessionId;
  final _rowKeys = <String, GlobalKey>{};

  GlobalKey _rowKey(TimerSession session) =>
      _rowKeys.putIfAbsent(session.id, GlobalKey.new);

  /// Highlights a session's row, and scrolls only as far as needed to show it.
  void _hoverSession(String? sessionId) {
    if (sessionId == _hoveredSessionId) return;
    setState(() => _hoveredSessionId = sessionId);
    final row = _rowKeys[sessionId]?.currentContext;
    // A running session has no row yet.
    if (row == null) return;
    for (final policy in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      Scrollable.ensureVisible(
        row,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        alignmentPolicy: policy,
      );
    }
  }

  /// Selects a session, so that its timeline bar stands out. Tapping it again
  /// clears the selection.
  void _toggleSelected(TimerSession session) => setState(() {
    _selectedSessionId = session.id == _selectedSessionId ? null : session.id;
  });

  @override
  Widget build(BuildContext context) {
    final useTable = widget.useTable;
    final logged = widget.timer.loggedSessions;
    final sessions = _newestFirst ? logged : logged.reversed.toList();
    final padding = useTable ? 28.0 : 20.0;
    final color = BlocksColors.forHex(widget.timer.colorHex);
    final highlighted = {_hoveredSessionId, _selectedSessionId};
    final sheet = widget.sheet;

    final heading = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Sessions',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BlocksType.display(
            useTable ? 24 : 20,
            useTable ? 30 : 26,
            weight: FontWeight.w700,
          ),
        ),
        Text(
          sessionCount(sessions.length),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BlocksType.body(13, 18, color: BlocksColors.textMuted),
        ),
      ],
    );
    final sort = sessions.length > 1
        ? TextButton.icon(
            onPressed: () => setState(() => _newestFirst = !_newestFirst),
            icon: Icon(
              _newestFirst
                  ? Icons.arrow_downward_rounded
                  : Icons.arrow_upward_rounded,
              size: 18,
            ),
            label: Text(_newestFirst ? 'Newest first' : 'Oldest first'),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 44),
              foregroundColor: BlocksColors.ink,
              textStyle: BlocksType.body(14, 18, weight: FontWeight.w700),
            ),
          )
        : null;
    // Stays in place, so that it can be hovered while the rows scroll.
    Widget today() => Padding(
      padding: EdgeInsets.symmetric(horizontal: padding),
      child: TodayStrip(
        bars: todayBars(widget.timer, widget.now),
        height: useTable ? 18 : 14,
        onHoverBar: _hoverSession,
        selectedSessionId: _selectedSessionId,
        selectedColor: color.bright,
      ),
    );
    Widget list() => sessions.isEmpty
        ? Padding(
            padding: EdgeInsets.fromLTRB(padding, 12, padding, 0),
            child: Text(
              'Pause this timer to log your first session.',
              style: BlocksType.body(14, 20, color: BlocksColors.textMuted),
            ),
          )
        : SingleChildScrollView(
            // In the sheet, pulling down past the top has to be noticed even
            // when the rows all fit.
            physics: sheet == null
                ? null
                : const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
            // Rows reach past the headings, so their text lines up with them.
            padding: EdgeInsets.fromLTRB(
              padding - _rowInset,
              4,
              padding - _rowInset,
              24 + (sheet?.bottomInset ?? 0),
            ),
            child: useTable
                ? _SessionsTable(
                    sessions: sessions,
                    now: widget.now,
                    rowKey: _rowKey,
                    highlightedIds: highlighted,
                    highlight: color.pale,
                    onTap: _toggleSelected,
                    onEdit: widget.onEdit,
                    isBusy: widget.isBusy,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final session in sessions)
                        _SessionRow(
                          key: _rowKey(session),
                          session: session,
                          now: widget.now,
                          color: highlighted.contains(session.id)
                              ? color.pale
                              : null,
                          onTap: () => _toggleSelected(session),
                          onEdit: widget.isBusy(session)
                              ? null
                              : () => widget.onEdit(session),
                        ),
                    ],
                  ),
          );

    if (sheet != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.only(left: padding, right: padding - 12),
            child: SheetHeader(
              heading: heading,
              sort: sort,
              sheet: sheet,
              showLabel: 'Show sessions',
              closeLabel: 'Close sessions',
            ),
          ),
          if (sheet.isShown) ...[
            today(),
            const SizedBox(height: 8),
            Expanded(
              child: ScrollConfiguration(
                // The sheet itself moves instead.
                behavior: ScrollConfiguration.of(context)
                    .copyWith(overscroll: false),
                child: list(),
              ),
            ),
          ],
        ],
      );
    }
    return Padding(
      padding: EdgeInsets.only(top: padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          today(),
          const SizedBox(height: 20),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: padding),
            child: Row(
              children: [
                Expanded(child: heading),
                ?sort,
              ],
            ),
          ),
          Expanded(child: list()),
        ],
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({
    super.key,
    required this.session,
    required this.now,
    required this.onTap,
    required this.onEdit,
    this.color,
  });

  final TimerSession session;
  final DateTime now;
  final VoidCallback onTap;

  /// Null while it's being deleted.
  final VoidCallback? onEdit;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            vertical: 12,
            horizontal: _rowInset,
          ),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: BlocksColors.track)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${timeOfDay(session.startedAt)} – ${sessionEndLabel(session, now)}',
                      style: BlocksType.clock(15, 20, weight: FontWeight.w600),
                    ),
                    Text(
                      dayLabel(session.startedAt, now),
                      style: BlocksType.body(
                        13,
                        18,
                        color: BlocksColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                lengthLabel(session.lengthAt(now)),
                style: BlocksType.clock(15, 20),
              ),
              _EditSessionButton(onPressed: onEdit),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditSessionButton extends StatelessWidget {
  const _EditSessionButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: 'Edit session',
      visualDensity: VisualDensity.compact,
      icon: const Icon(Icons.edit_outlined, size: 22),
      color: BlocksColors.inkMuted,
    );
  }
}

class _SessionsTable extends StatelessWidget {
  const _SessionsTable({
    required this.sessions,
    required this.now,
    required this.rowKey,
    required this.highlightedIds,
    required this.highlight,
    required this.onTap,
    required this.onEdit,
    required this.isBusy,
  });

  final List<TimerSession> sessions;
  final DateTime now;
  final GlobalKey Function(TimerSession) rowKey;
  final Set<String?> highlightedIds;
  final Color highlight;
  final ValueChanged<TimerSession> onTap;
  final ValueChanged<TimerSession> onEdit;
  final bool Function(TimerSession) isBusy;

  @override
  Widget build(BuildContext context) {
    Widget header(String text, {TextAlign align = TextAlign.start}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: _rowInset),
      child: Text(
        text,
        textAlign: align,
        style: BlocksType.body(
          13,
          18,
          weight: FontWeight.w700,
          color: BlocksColors.textMuted,
        ),
      ),
    );
    Widget cell(
      TimerSession session,
      String text,
      TextStyle style, {
      TextAlign align = TextAlign.start,
      Key? key,
    }) => TableRowInkWell(
      onTap: () => onTap(session),
      child: Padding(
        key: key,
        padding: const EdgeInsets.symmetric(
          vertical: 12,
          horizontal: _rowInset,
        ),
        child: Text(text, textAlign: align, style: style),
      ),
    );
    final time = BlocksType.clock(15, 20, weight: FontWeight.w600);
    const line = TableBorder(
      horizontalInside: BorderSide(color: BlocksColors.track),
      bottom: BorderSide(color: BlocksColors.track),
    );
    return Table(
      border: line,
      columnWidths: const {
        // Every column keeps enough room for its usual content, and shares out
        // any extra. A long end date wraps within its own cell.
        // The day wraps if it must, so the delete button fits even when the
        // sessions sit beside the timer in the narrowest window that allows.
        0: MaxColumnWidth(FixedColumnWidth(72), FlexColumnWidth(3)),
        1: MaxColumnWidth(FixedColumnWidth(88), FlexColumnWidth(2)),
        2: MaxColumnWidth(FixedColumnWidth(88), FlexColumnWidth(2)),
        3: MaxColumnWidth(FixedColumnWidth(76), FlexColumnWidth(2)),
        4: FixedColumnWidth(40),
      },
      children: [
        TableRow(
          children: [
            header('Day'),
            header('Start'),
            header('End'),
            header('Length', align: TextAlign.end),
            const SizedBox.shrink(),
          ],
        ),
        for (final session in sessions)
          TableRow(
            decoration: highlightedIds.contains(session.id)
                ? BoxDecoration(color: highlight)
                : null,
            children: [
              cell(
                session,
                dayLabel(session.startedAt, now),
                BlocksType.body(15, 20, color: BlocksColors.textMuted),
                key: rowKey(session),
              ),
              cell(session, timeOfDay(session.startedAt), time),
              cell(session, sessionEndLabel(session, now), time),
              cell(
                session,
                lengthLabel(session.lengthAt(now)),
                BlocksType.clock(15, 20),
                align: TextAlign.end,
              ),
              TableCell(
                verticalAlignment: TableCellVerticalAlignment.middle,
                child: _EditSessionButton(
                  onPressed: isBusy(session) ? null : () => onEdit(session),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
