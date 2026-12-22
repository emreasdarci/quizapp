import 'package:flutter/material.dart';
import '../utils/haptics.dart';

/// One-handed horizontal swipe navigation wrapper:
/// - Swipe Right (left -> right): Go back (`Navigator.maybePop`) or custom `onSwipeRight`.
/// - Swipe Left (right -> left): Go forward (`onSwipeLeft`, e.g., next question or next category).
class SwipeNavRegion extends StatefulWidget {
  const SwipeNavRegion({
    super.key,
    required this.child,
    this.onSwipeRight,
    this.onSwipeLeft,
    this.enableBackOnSwipeRight = true,
    this.velocityThreshold = 300,
  });

  final Widget child;
  final VoidCallback? onSwipeRight;
  final VoidCallback? onSwipeLeft;
  final bool enableBackOnSwipeRight;
  final double velocityThreshold;

  @override
  State<SwipeNavRegion> createState() => _SwipeNavRegionState();
}

class _SwipeNavRegionState extends State<SwipeNavRegion> {
  double distance = 0;
  void _handleDragEnd(BuildContext context, DragEndDetails details) {
    final vx = details.primaryVelocity ?? 0;
    final threshold = (MediaQuery.sizeOf(context).width * .22).clamp(
      58.0,
      110.0,
    );
    final direction = vx.abs() > widget.velocityThreshold
        ? vx
        : distance.abs() >= threshold
        ? distance
        : 0;
    if (direction > 0 &&
        (widget.onSwipeRight != null || widget.enableBackOnSwipeRight)) {
      AppHaptics.tap();
      if (widget.onSwipeRight != null) {
        widget.onSwipeRight!();
      } else {
        Navigator.of(context).maybePop();
      }
    } else if (direction < 0 && widget.onSwipeLeft != null) {
      AppHaptics.tap();
      widget.onSwipeLeft!();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => distance = 0,
      onHorizontalDragUpdate: (d) => distance += d.delta.dx,
      onHorizontalDragEnd: (details) => _handleDragEnd(context, details),
      child: widget.child,
    );
  }
}
