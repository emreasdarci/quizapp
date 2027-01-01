import '../../core/widgets/cover_image.dart';
import '../../core/widgets/motion.dart';
import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/haptics.dart';

class CategoryCard extends StatelessWidget {
  const CategoryCard({
    super.key,
    required this.category,
    required this.showCount,
    required this.lang,
    required this.onTap,
  });

  final DemoCategory category;
  final int showCount;
  final String lang;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final en = lang == 'en';
    final name = en ? category.nameEn : category.nameTr;
    return Press(
      child: InkWell(
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppTokens.rLg),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CoverImage(
                category.coverAsset,
                fit: BoxFit.cover,
                cacheWidth: 520,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: AppTokens.darkSurface),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0xe8111113),
                      Color(0xff111113),
                    ],
                    stops: [0, .67, 1],
                  ),
                ),
              ),
              Positioned(
                left: 13,
                right: 10,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'Barlow',
                        height: 1.02,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            en ? '$showCount titles' : '$showCount yapım',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          color: Color(0xffF5A623),
                          size: 17,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
