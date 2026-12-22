import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../format.dart';
import '../theme.dart';

/// An expired timer's time before and after it expired.
class ExpirySplit extends StatelessWidget {
  const ExpirySplit({super.key, required this.timer, required this.now});

  final WorkTimer timer;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Row(
        children: [
          Expanded(
            child: _ExpiryTime(
              label: 'Before expiry',
              time: timer.beforeExpiryAt(now),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ExpiryTime(
              label: 'After expiry',
              time: timer.afterExpiryAt(now),
            ),
          ),
        ],
      ),
    );
  }
}

/// One side of an expired timer's total.
class _ExpiryTime extends StatelessWidget {
  const _ExpiryTime({required this.label, required this.time});

  final String label;
  final Duration time;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: BlocksColors.surface.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BlocksType.body(13, 18, weight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(clock(time), style: BlocksType.clock(26, 32)),
            ),
          ],
        ),
      ),
    );
  }
}
