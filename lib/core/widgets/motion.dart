import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/studio.dart';

bool moves(BuildContext context) =>
    Studio.instance.motion && !MediaQuery.disableAnimationsOf(context);

Duration beat(BuildContext context, int ms) =>
    moves(context) ? Duration(milliseconds: ms) : Duration.zero;

class SceneTransition extends PageTransitionsBuilder {
  const SceneTransition();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final eased = moves(context)
        ? animation.drive(CurveTween(curve: Curves.easeOutCubic))
        : kAlwaysCompleteAnimation;
    return FadeTransition(
      opacity: eased,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(.035, .016),
          end: Offset.zero,
        ).animate(eased),
        child: child,
      ),
    );
  }
}

enum Accent { enter, shake, celebrate, pulse }

class Flourish extends StatelessWidget {
  const Flourish({
    super.key,
    required this.child,
    this.accent = Accent.enter,
    this.delay = 0,
  });
  final Widget child;
  final Accent accent;
  final int delay;

  @override
  Widget build(BuildContext context) {
    final enabled = moves(context);
    final duration = accent == Accent.celebrate ? 460 : 300;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: enabled ? 0 : 1, end: 1),
      duration: beat(context, duration + delay),
      child: child,
      builder: (_, value, content) {
        final t = !enabled
            ? 1.0
            : ((value * (duration + delay) - delay) / duration).clamp(0.0, 1.0);
        final bump = enabled ? math.sin(t * math.pi) : 0.0;
        switch (accent) {
          case Accent.shake:
            return Transform.translate(
              offset: Offset(6 * math.sin(t * 6 * math.pi) * (1 - t), 0),
              child: content,
            );
          case Accent.pulse:
            return Transform.scale(scale: 1 + .12 * bump, child: content);
          case Accent.celebrate:
            return Transform.scale(
              scale: 1 + .022 * bump,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFFF5A623).withValues(alpha: .34 * bump),
                      const Color(0xFF6F5AF6).withValues(alpha: .22 * bump),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(
                        0xFFF5A623,
                      ).withValues(alpha: .28 * bump),
                      blurRadius: 16 * bump,
                    ),
                  ],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: content,
              ),
            );
          case Accent.enter:
            final eased = Curves.easeOutCubic.transform(t);
            return Transform.translate(
              offset: Offset(0, 12 * (1 - eased)),
              child: Opacity(opacity: eased, child: content),
            );
        }
      },
    );
  }
}

class Press extends StatefulWidget {
  const Press({super.key, required this.child});
  final Widget child;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool down = false;
  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => setState(() => down = true),
    onPointerCancel: (_) => setState(() => down = false),
    onPointerUp: (_) => setState(() => down = false),
    child: AnimatedScale(
      scale: down && moves(context) ? .965 : 1,
      duration: beat(context, 95),
      child: widget.child,
    ),
  );
}
