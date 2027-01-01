import 'package:flutter/material.dart';
import 'cover_image.dart';

/// Illustrated backdrop with a dark text area for overlaid titles.
class ScreenPrint extends StatelessWidget {
  const ScreenPrint({
    super.key,
    required this.asset,
    required this.child,
    this.vertical = false,
    this.tint = const Color(0xffF5A623),
  });
  final String asset;
  final Widget child;
  final bool vertical;
  final Color tint;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(17),
    child: Stack(
      children: [
        Positioned.fill(
          child: CoverImage(
            asset,
            fit: BoxFit.cover,
            cacheWidth: 860,
            errorBuilder: (_, _, _) =>
                const ColoredBox(color: Color(0xff1A1A1E)),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: vertical ? Alignment.topCenter : Alignment.topRight,
                end: vertical ? Alignment.bottomCenter : Alignment.bottomLeft,
                colors: const [
                  Color(0x29111113),
                  Color(0xB0111113),
                  Color(0xFC111113),
                ],
                stops: const [0, .53, 1],
              ),
            ),
          ),
        ),
        DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white),
          child: child,
        ),
      ],
    ),
  );
}
