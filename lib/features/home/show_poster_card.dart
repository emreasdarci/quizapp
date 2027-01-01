import '../../core/widgets/cover_image.dart';
import '../../core/widgets/motion.dart';
import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/haptics.dart';

class ShowPosterCard extends StatelessWidget {
  const ShowPosterCard({
    super.key,
    required this.show,
    required this.questionCount,
    required this.lang,
    required this.onTap,
    this.subtitle,
  });

  final DemoShow show;
  final int questionCount;
  final String lang;
  final VoidCallback onTap;
  final String? subtitle;

  String _genreLabel(String lang) {
    if (subtitle != null && subtitle!.isNotEmpty) return subtitle!;
    final isEn = lang == 'en';
    final typeLabel = show.type == 'movie'
        ? (isEn ? 'Movie' : 'Film')
        : (isEn ? 'Series' : 'Dizi');
    if (show.collections.contains('nostalgic_cartoons')) {
      return isEn ? 'Cartoon • $typeLabel' : 'Çizgi Film • $typeLabel';
    }
    if (show.collections.contains('imdb_top_100_movies') ||
        show.collections.contains('imdb_top_100_shows')) {
      return 'IMDb Top 100 • $typeLabel';
    }
    if (show.collections.contains('turkish_tv_series')) {
      return isEn ? 'Turkish • $typeLabel' : 'Türk Dizisi';
    }
    if (show.collections.contains('korean_wave')) {
      return isEn ? 'K-Drama • $typeLabel' : 'K-Drama • $typeLabel';
    }
    return typeLabel;
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final isEn = lang == 'en';
    final title = isEn ? show.titleEn : show.titleTr;

    final solved = DemoBackend.instance.solvedCountForShow(show.id);
    return Press(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CoverImage(
                      show.coverAsset,
                      fit: BoxFit.cover,
                      cacheWidth: 540,
                      errorBuilder: (_, _, _) =>
                          const Center(child: Icon(Icons.movie_outlined)),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black87],
                          stops: [.58, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      right: 8,
                      bottom: 11,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$solved / $questionCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          Icon(
                            solved >= questionCount
                                ? Icons.check_circle
                                : Icons.play_circle_fill_rounded,
                            size: 24,
                            color: const Color(0xffF5A623),
                          ),
                        ],
                      ),
                    ),
                    if (solved > 0 && questionCount > 0)
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: LinearProgressIndicator(
                          value: solved / questionCount,
                          minHeight: 3,
                          color: const Color(0xffF5A623),
                          backgroundColor: Colors.white24,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                height: 1.18,
                fontWeight: FontWeight.w800,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              _genreLabel(lang),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: c.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
