import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/timer_store.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/blocks_widgets.dart';
import '../widgets/dialogs.dart';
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
                _slideSheet(_sheet, open: false),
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
                      layout: sideBySide
                          ? _PageLayout.sideBySide
                          : useTable
                          ? _PageLayout.desktop
                          : _PageLayout.phone,
                    ),
                  );
                  if (sideBySide) return page;
                  return _SessionsSheet(
                    animation: _sheet,
                    timer: timer,
                    now: now,
                    useTable: useTable,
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
    required this.layout,
  });

  final WorkTimer timer;
  final DateTime now;
  final bool isBusy;
  final VoidCallback onToggle;
  final Widget moreButton;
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
          child: _SessionsPanel(timer: timer, now: now, useTable: true),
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

void _slideSheet(AnimationController animation, {required bool open}) =>
    animation.animateTo(open ? 1 : 0, curve: Curves.easeOutCubic);

/// Keeps the sessions in a tab at the bottom of the page, which slides up over
/// it when tapped or swiped.
///
/// It's part of the page rather than a route of its own, so that it can follow
/// a finger both ways, and so the page's keyboard shortcuts still work.
class _SessionsSheet extends StatefulWidget {
  const _SessionsSheet({
    required this.animation,
    required this.timer,
    required this.now,
    required this.useTable,
    required this.child,
  });

  final AnimationController animation;
  final WorkTimer timer;
  final DateTime now;
  final bool useTable;
  final Widget child;

  @override
  State<_SessionsSheet> createState() => _SessionsSheetState();
}

class _SessionsSheetState extends State<_SessionsSheet> {
  /// A swipe faster than this decides the direction, however short it is.
  static const _flingSpeed = 300.0;

  AnimationController get _animation => widget.animation;
  late bool _isShown = _animation.value > 0;

  /// How far the sheet moves between closed and open.
  double _travel = 1;
  bool _draggedByList = false;

  @override
  void initState() {
    super.initState();
    _animation.addListener(_updateShown);
  }

  @override
  void dispose() {
    _animation.removeListener(_updateShown);
    super.dispose();
  }

  void _updateShown() {
    final isShown = _animation.value > 0;
    if (isShown != _isShown) setState(() => _isShown = isShown);
  }

  void _open() => _slideSheet(_animation, open: true);
  void _close() => _slideSheet(_animation, open: false);

  void _dragBy(double distance) => _animation.value -= distance / _travel;

  void _settle(double velocity) => _slideSheet(
    _animation,
    open: velocity.abs() > _flingSpeed ? velocity < 0 : _animation.value > 0.5,
  );

  /// Pulling the list down when it's already at the top pulls the sheet down.
  bool _onListScroll(ScrollNotification notification) {
    if (notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.overscroll < 0) {
      _draggedByList = true;
      _dragBy(-notification.overscroll);
    } else if (notification is ScrollEndNotification && _draggedByList) {
      _draggedByList = false;
      _settle(notification.dragDetails?.primaryVelocity ?? 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final tabHeight =
        _SheetHeader.heightFor(MediaQuery.textScalerOf(context)) + bottomInset;
    return PopScope(
      canPop: !_isShown,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = math.max(constraints.maxHeight * 0.85, tabHeight);
          _travel = math.max(height - tabHeight, 1);
          return Stack(
            children: [
              Positioned.fill(bottom: tabHeight, child: widget.child),
              if (_isShown)
                Positioned.fill(
                  child: FadeTransition(
                    opacity: _animation,
                    child: ModalBarrier(
                      color: Colors.black54,
                      onDismiss: _close,
                      semanticsLabel: 'Close sessions',
                    ),
                  ),
                ),
              AnimatedBuilder(
                animation: _animation,
                builder: (context, child) => Positioned(
                  left: 0,
                  right: 0,
                  bottom: (_animation.value - 1) * _travel,
                  height: height,
                  child: child!,
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: GestureDetector(
                      onTap: _isShown ? null : _open,
                      onVerticalDragUpdate: (details) =>
                          _dragBy(details.delta.dy),
                      onVerticalDragEnd: (details) =>
                          _settle(details.velocity.pixelsPerSecond.dy),
                      child: Material(
                        color: BlocksColors.surface,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: NotificationListener<ScrollNotification>(
                          onNotification: _onListScroll,
                          child: _SessionsPanel(
                            timer: widget.timer,
                            now: widget.now,
                            useTable: widget.useTable,
                            sheet: (
                              isShown: _isShown,
                              onOpen: _open,
                              onClose: _close,
                              bottomInset: bottomInset,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// What the panel needs to know when it's inside a [_SessionsSheet].
typedef _SheetControls = ({
  bool isShown,
  VoidCallback onOpen,
  VoidCallback onClose,
  double bottomInset,
});

/// The top of the sheet, and all that shows of it while closed.
class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.heading, required this.sheet, this.sort});

  final Widget heading;
  final Widget? sort;
  final _SheetControls sheet;

  static const _aboveRow = 16.0;
  static const _belowRow = 12.0;

  static double _rowHeight(TextScaler scaler) => math.max(48, scaler.scale(50));

  static double heightFor(TextScaler scaler) =>
      _aboveRow + _rowHeight(scaler) + _belowRow;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: _aboveRow,
          child: Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: BlocksColors.ink.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
        SizedBox(
          height: _rowHeight(MediaQuery.textScalerOf(context)),
          child: Row(
            children: [
              Expanded(child: heading),
              if (sheet.isShown) ?sort,
              IconButton(
                onPressed: sheet.isShown ? sheet.onClose : sheet.onOpen,
                tooltip: sheet.isShown ? 'Close sessions' : 'Show sessions',
                icon: Icon(
                  sheet.isShown
                      ? Icons.close_rounded
                      : Icons.keyboard_arrow_up_rounded,
                  color: BlocksColors.ink,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: _belowRow),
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
    this.sheet,
  });

  final WorkTimer timer;
  final DateTime now;
  final bool useTable;

  /// Null when the panel is always in view.
  final _SheetControls? sheet;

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
            child: _SheetHeader(heading: heading, sort: sort, sheet: sheet),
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
    this.color,
  });

  final TimerSession session;
  final DateTime now;
  final VoidCallback onTap;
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
            ],
          ),
        ),
      ),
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
  });

  final List<TimerSession> sessions;
  final DateTime now;
  final GlobalKey Function(TimerSession) rowKey;
  final Set<String?> highlightedIds;
  final Color highlight;
  final ValueChanged<TimerSession> onTap;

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
        0: MaxColumnWidth(FixedColumnWidth(120), FlexColumnWidth(3)),
        1: MaxColumnWidth(FixedColumnWidth(88), FlexColumnWidth(2)),
        2: MaxColumnWidth(FixedColumnWidth(88), FlexColumnWidth(2)),
        3: MaxColumnWidth(FixedColumnWidth(76), FlexColumnWidth(2)),
      },
      children: [
        TableRow(
          children: [
            header('Day'),
            header('Start'),
            header('End'),
            header('Length', align: TextAlign.end),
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
            ],
          ),
      ],
    );
  }
}
