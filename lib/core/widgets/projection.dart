import 'package:flutter/material.dart';
import '../services/studio.dart';
import 'motion.dart';

const ink = Color(0xff111113);
const stock = Color(0xffF4F4F7);

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 36});
  final double size;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .23),
    child: Image.asset(
      'assets/images/logo/quizapp_logo.png',
      width: size,
      height: size,
      semanticLabel: 'QuiZapp',
      fit: BoxFit.contain,
    ),
  );
}

class Projection extends StatefulWidget {
  const Projection({super.key, required this.child});
  final Widget child;
  @override
  State<Projection> createState() => _ProjectionState();
}

class _ProjectionState extends State<Projection>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1320),
  );
  bool started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!moves(context)) {
      controller.value = 1;
      started = true;
    }
    if (!started) {
      started = true;
      controller.forward();
      Studio.instance.play(Cue.scene);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    child: widget.child,
    builder: (context, child) {
      final done = controller.isCompleted;
      final t = controller.value;
      final arrival = const Interval(
        0,
        .54,
        curve: Curves.easeOutCubic,
      ).transform(t);
      final title = const Interval(
        .19,
        .58,
        curve: Curves.easeOutCubic,
      ).transform(t);
      final opening = const Interval(
        .65,
        1,
        curve: Curves.easeInOutCubic,
      ).transform(t);
      return Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            excluding: !done,
            child: AbsorbPointer(absorbing: !done, child: child),
          ),
          if (!done)
            Semantics(
              button: true,
              label: 'QuiZapp',
              child: GestureDetector(
                key: const ValueKey('projection'),
                behavior: HitTestBehavior.opaque,
                onTap: () => controller.value = 1,
                child: Opacity(
                  opacity:
                      1 -
                      const Interval(
                        .81,
                        1,
                        curve: Curves.easeOut,
                      ).transform(t),
                  child: ColoredBox(
                    color: ink,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Transform.scale(
                            scale: .68 + .32 * arrival + .06 * opening,
                            child: Opacity(
                              opacity:
                                  arrival *
                                  (1 - const Interval(.62, .81).transform(t)),
                              child: const BrandMark(size: 184),
                            ),
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: 142,
                            height: 8,
                            child: Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                Container(
                                  width: 138 * title,
                                  height: 2,
                                  color: const Color(0xff6F5AF6),
                                ),
                                Align(
                                  alignment: Alignment(2 * title - 1, 0),
                                  child: const DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(0xffF5A623),
                                    ),
                                    child: SizedBox.square(dimension: 8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class StudioTitle extends StatelessWidget {
  const StudioTitle(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const BrandMark(),
        const SizedBox(width: 10),
        Flexible(
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}
