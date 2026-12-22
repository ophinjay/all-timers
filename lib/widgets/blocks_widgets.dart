import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../theme.dart';

/// A solid black pill, the main action on most screens.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 56,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: isLoading ? null : onPressed,
      icon: isLoading
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: BlocksColors.surface,
              ),
            )
          : (icon == null ? null : Icon(icon, size: 20)),
      label: Text(label),
      style: FilledButton.styleFrom(
        minimumSize: Size(0, height),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        backgroundColor: BlocksColors.ink,
        foregroundColor: BlocksColors.surface,
        disabledBackgroundColor: BlocksColors.ink.withValues(alpha: 0.45),
        disabledForegroundColor: BlocksColors.surface,
        textStyle: BlocksType.body(16, 20, weight: FontWeight.w700),
        shape: const StadiumBorder(),
      ),
    );
  }
}

/// A white pill with a black outline, for actions beside or below the main one.
class OutlinedPillButton extends StatelessWidget {
  const OutlinedPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 56,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final color = onPressed == null
        ? BlocksColors.ink.withValues(alpha: 0.45)
        : BlocksColors.ink;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: icon == null ? null : Icon(icon, size: 22),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        minimumSize: Size(0, height),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        backgroundColor: BlocksColors.surface,
        foregroundColor: BlocksColors.ink,
        disabledForegroundColor: color,
        side: BorderSide(color: color, width: 2),
        shape: const StadiumBorder(),
        textStyle: BlocksType.body(16, 20, weight: FontWeight.w700),
      ),
    );
  }
}

/// A round start or pause button.
class TimerToggleButton extends StatelessWidget {
  const TimerToggleButton({
    super.key,
    required this.isRunning,
    required this.isBusy,
    required this.timerName,
    required this.onPressed,
    this.size = 56,
  });

  final bool isRunning;
  final bool isBusy;
  final String timerName;
  final VoidCallback onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final label = '${isRunning ? 'Pause' : 'Start'} $timerName';
    return SizedBox.square(
      dimension: size,
      child: IconButton(
        onPressed: isBusy ? null : onPressed,
        tooltip: label,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          backgroundColor: BlocksColors.ink,
          foregroundColor: BlocksColors.surface,
          disabledBackgroundColor: BlocksColors.ink,
          disabledForegroundColor: BlocksColors.surface,
        ),
        icon: isBusy
            ? SizedBox.square(
                dimension: size * 0.36,
                child: const CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: BlocksColors.surface,
                ),
              )
            : Icon(
                isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: size * 0.5,
              ),
      ),
    );
  }
}

/// The name of a timer or project, with a badge once the timer, or the project's
/// task, has expired.
class NameWithBadge extends StatelessWidget {
  const NameWithBadge({
    super.key,
    required this.name,
    required this.isExpired,
    required this.style,
    this.badge = 'Expired',
  });

  final String name;
  final bool isExpired;
  final String badge;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        if (isExpired) ...[const SizedBox(width: 8), ExpiredBadge(badge)],
      ],
    );
  }
}

/// Marks something whose end time has passed.
class ExpiredBadge extends StatelessWidget {
  const ExpiredBadge(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 2, 9, 2),
      decoration: BoxDecoration(
        color: BlocksColors.ink,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.alarm_rounded,
            size: 14,
            color: BlocksColors.surface,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: BlocksType.body(
              12,
              16,
              weight: FontWeight.w800,
              color: BlocksColors.surface,
            ),
          ),
        ],
      ),
    );
  }
}

/// A 24-hour bar showing when sessions happened today.
class TodayStrip extends StatelessWidget {
  const TodayStrip({
    super.key,
    required this.bars,
    this.height = 14,
    this.onHoverBar,
    this.selectedSessionId,
    this.selectedColor = BlocksColors.ink,
  });

  final List<TodayBar> bars;
  final double height;

  /// Called with a bar's session when the pointer enters it, and null on exit.
  final ValueChanged<String?>? onHoverBar;

  /// This session's bar is drawn in [selectedColor], on top of the others.
  final String? selectedSessionId;
  final Color selectedColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Today',
          style: BlocksType.body(
            13,
            18,
            weight: FontWeight.w700,
            color: BlocksColors.textMuted,
          ),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: SizedBox(
            height: height,
            child: LayoutBuilder(
              builder: (context, constraints) => Stack(
                children: [
                  const Positioned.fill(
                    child: ColoredBox(color: BlocksColors.track),
                  ),
                  for (final bar in [
                    ...bars.where((bar) => bar.sessionId != selectedSessionId),
                    ...bars.where((bar) => bar.sessionId == selectedSessionId),
                  ])
                    Positioned(
                      left: bar.start * constraints.maxWidth,
                      // Wide enough to see and to hover, however short the session.
                      width: math.max(bar.width * constraints.maxWidth, 6),
                      top: 0,
                      bottom: 0,
                      child: MouseRegion(
                        key: ValueKey('today-bar-${bar.sessionId}'),
                        onEnter: (_) => onHoverBar?.call(bar.sessionId),
                        onExit: (_) => onHoverBar?.call(null),
                        child: ColoredBox(
                          color: bar.sessionId == selectedSessionId
                              ? selectedColor
                              : BlocksColors.ink,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
