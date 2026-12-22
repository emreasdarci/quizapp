import 'package:flutter/material.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/projection.dart';
import 'marquee.dart';

class CinemaFrame extends StatefulWidget {
  const CinemaFrame({super.key, required this.height, required this.en});
  final double height;
  final bool en;
  @override
  State<CinemaFrame> createState() => _CinemaFrameState();
}

class _CinemaFrameState extends State<CinemaFrame> {
  final page = PageController();
  static const images = ['movie_047', 'show_101', 'movie_016'];
  int index = 0;
  @override
  void dispose() {
    page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final titles = widget.en
        ? ['Cinema Paradiso', 'Dark', 'The Matrix']
        : ['Cennet Sineması', 'Dark', 'Matrix'];
    return SizedBox(
      height: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: page,
            itemCount: images.length,
            onPageChanged: (i) => setState(() => index = i),
            itemBuilder: (_, i) => AnimatedBuilder(
              animation: page,
              child: Image.asset(
                'assets/images/covers/${images[i]}.jpg',
                fit: BoxFit.cover,
                cacheWidth: 1200,
              ),
              builder: (context, child) {
                final offset =
                    page.hasClients &&
                        page.position.hasContentDimensions &&
                        moves(context)
                    ? ((page.page ?? 0) - i).clamp(-1.0, 1.0)
                    : 0.0;
                return ClipRect(
                  child: Transform.scale(
                    scale: 1 + offset.abs() * .27,
                    child: FractionalTranslation(
                      translation: Offset(offset * .10, 0),
                      child: child,
                    ),
                  ),
                );
              },
            ),
          ),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xA5111113),
                    Colors.transparent,
                    Colors.transparent,
                    charcoal,
                  ],
                  stops: [0, .24, .53, 1],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 18,
            left: 23,
            right: 23,
            child: IgnorePointer(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      titles[index],
                      style: const TextStyle(
                        color: stock,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  for (int i = 0; i < images.length; i++)
                    AnimatedContainer(
                      duration: beat(context, 230),
                      margin: const EdgeInsets.only(left: 5),
                      width: i == index ? 26 : 7,
                      height: 5,
                      decoration: BoxDecoration(
                        color: i == index ? amber : Colors.white54,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
