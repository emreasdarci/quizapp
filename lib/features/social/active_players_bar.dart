import 'package:flutter/material.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/tactile_button.dart';

class ActivePlayerSummary {
  const ActivePlayerSummary({
    required this.uid,
    required this.username,
    required this.avatarAsset,
    this.league = 'Başrol',
    this.compatibilityPercent = 82,
    this.favoriteShows = const [],
    this.topCategory = 'Türk Dizileri',
    this.categoryRank = 14,
  });

  final String uid;
  final String username;
  final String avatarAsset;
  final String league;
  final int compatibilityPercent;
  final List<String> favoriteShows;
  final String topCategory;
  final int categoryRank;
}

/// Shows live players currently active in a category/show plus "Rastgele Rakip Bul".
class ActivePlayersBar extends StatelessWidget {
  const ActivePlayersBar({
    super.key,
    required this.players,
    required this.lang,
    required this.onFindRandomMatch,
    required this.onTapPlayer,
  });

  final List<ActivePlayerSummary> players;
  final String lang;
  final VoidCallback onFindRandomMatch;
  final ValueChanged<ActivePlayerSummary> onTapPlayer;

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final isEn = lang == 'en';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTokens.rLg),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: c.correct,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isEn
                      ? '${players.length} players active now'
                      : 'Şu an ${players.length} kişi aktif',
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 46,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: players.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final p = players[i];
                return InkWell(
                  onTap: () {
                    AppHaptics.tap();
                    onTapPlayer(p);
                  },
                  borderRadius: BorderRadius.circular(AppTokens.rPill),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
                    decoration: BoxDecoration(
                      color: c.surfaceMuted,
                      borderRadius: BorderRadius.circular(AppTokens.rPill),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          children: [
                            CircleAvatar(
                              radius: 17,
                              backgroundImage: AssetImage(p.avatarAsset),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: c.correct,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: c.surface, width: 1.5),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 7),
                        Text(
                          p.username,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          TactileButton(
            key: const ValueKey('find_random_match_button'),
            onPressed: onFindRandomMatch,
            backgroundColor: c.brand,
            lipColor: c.brandDark,
            borderColor: c.brandDark,
            lipHeight: 3.0,
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.shuffle_rounded, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Text(
                  isEn ? 'Find Random Opponent' : 'Rastgele Rakip Bul',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
