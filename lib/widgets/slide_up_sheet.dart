import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

void slideSheet(AnimationController animation, {required bool open}) =>
    animation.animateTo(open ? 1 : 0, curve: Curves.easeOutCubic);

/// Keeps a list in a tab at the bottom of the page, which slides up over it
/// when tapped or swiped.
///
/// It's part of the page rather than a route of its own, so that it can follow
/// a finger both ways, and so the page's keyboard shortcuts still work.
class SlideUpSheet extends StatefulWidget {
  const SlideUpSheet({
    super.key,
    required this.animation,
    required this.closeLabel,
    required this.panelBuilder,
    required this.child,
  });

  final AnimationController animation;

  /// For the barrier over the page, when the sheet is open.
  final String closeLabel;

  /// The sheet's contents, starting with a [SheetHeader].
  final Widget Function(BuildContext context, SheetControls sheet) panelBuilder;
  final Widget child;

  @override
  State<SlideUpSheet> createState() => _SlideUpSheetState();
}

class _SlideUpSheetState extends State<SlideUpSheet> {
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

  void _open() => slideSheet(_animation, open: true);
  void _close() => slideSheet(_animation, open: false);

  void _dragBy(double distance) => _animation.value -= distance / _travel;

  void _settle(double velocity) => slideSheet(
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
        SheetHeader.heightFor(MediaQuery.textScalerOf(context)) + bottomInset;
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
                      semanticsLabel: widget.closeLabel,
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
                          child: widget.panelBuilder(context, (
                            isShown: _isShown,
                            onOpen: _open,
                            onClose: _close,
                            bottomInset: bottomInset,
                          )),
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
typedef SheetControls = ({
  bool isShown,
  VoidCallback onOpen,
  VoidCallback onClose,
  double bottomInset,
});

/// The top of the sheet, and all that shows of it while closed.
class SheetHeader extends StatelessWidget {
  const SheetHeader({
    super.key,
    required this.heading,
    required this.sheet,
    required this.showLabel,
    required this.closeLabel,
    this.sort,
  });

  final Widget heading;
  final String showLabel;
  final String closeLabel;
  final Widget? sort;
  final SheetControls sheet;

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
                tooltip: sheet.isShown ? closeLabel : showLabel,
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
