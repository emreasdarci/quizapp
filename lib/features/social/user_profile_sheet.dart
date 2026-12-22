import 'package:flutter/material.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/tactile_button.dart';
import 'active_players_bar.dart';

/// Social user profile modal sheet displaying favorites, top category,
/// detailed rank breakdown, "Sinefil Uyumu (%)", Duel Invite, DM, Report/Block.
class UserProfileSheet extends StatelessWidget {
  const UserProfileSheet({
    super.key,
    required this.player,
    required this.lang,
    required this.onInviteDuel,
    required this.onSendMessage,
    required this.onReport,
    required this.onBlock,
  });

  final ActivePlayerSummary player;
  final String lang;
  final VoidCallback onInviteDuel;
  final VoidCallback onSendMessage;
  final VoidCallback onReport;
  final VoidCallback onBlock;

  static Future<void> show(
    BuildContext context, {
    required ActivePlayerSummary player,
    required String lang,
    required VoidCallback onInviteDuel,
    required VoidCallback onSendMessage,
    required VoidCallback onReport,
    required VoidCallback onBlock,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: QuiZappColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => UserProfileSheet(
        player: player,
        lang: lang,
        onInviteDuel: onInviteDuel,
        onSendMessage: onSendMessage,
        onReport: onReport,
        onBlock: onBlock,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final isEn = lang == 'en';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header: Avatar, Name, League, Cinephile Match Badge
            Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: c.surfaceMuted,
                  backgroundImage: AssetImage(player.avatarAsset),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        player.username,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        player.league,
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: c.brandSoft,
                    borderRadius: BorderRadius.circular(AppTokens.rPill),
                  ),
                  child: Text(
                    isEn
                        ? '${player.compatibilityPercent}% Match'
                        : '%${player.compatibilityPercent} Uyum',
                    style: TextStyle(
                      color: c.brand,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Top Category & Detailed Rank Row
            Row(
              children: [
                Expanded(
                  child: _InfoCard(
                    label: isEn ? 'Top Category' : 'En Yüksek Kategori',
                    value: player.topCategory,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _InfoCard(
                    label: isEn ? 'Category Rank' : 'Kategori Sıralaması',
                    value: '#${player.categoryRank}',
                  ),
                ),
              ],
            ),

            if (player.favoriteShows.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                isEn ? 'Favorite Shows' : 'Favori Yapımlar',
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final s in player.favoriteShows)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: c.surfaceMuted,
                        borderRadius: BorderRadius.circular(AppTokens.rPill),
                        border: Border.all(color: c.border),
                      ),
                      child: Text(
                        s,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 18),

            // Primary Actions: Duel Invite + Message
            Row(
              children: [
                Expanded(
                  child: TactileButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      onInviteDuel();
                    },
                    backgroundColor: c.brand,
                    lipColor: c.brandDark,
                    borderColor: c.brandDark,
                    lipHeight: 3.0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: Text(
                        isEn ? 'Duel Invite' : 'Düello Daveti',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TactileButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      onSendMessage();
                    },
                    backgroundColor: c.surface,
                    lipColor: c.brand,
                    borderColor: c.brand,
                    lipHeight: 3.0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: Text(
                        isEn ? 'Message' : 'Mesaj At',
                        style: TextStyle(
                          color: c.brand,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Secondary Safety Actions: Report / Block
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: () {
                    AppHaptics.tap();
                    Navigator.of(context).pop();
                    onReport();
                  },
                  icon: Icon(Icons.flag_outlined, size: 17, color: c.textSecondary),
                  label: Text(
                    isEn ? 'Report' : 'Bildir',
                    style: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 16),
                TextButton.icon(
                  onPressed: () {
                    AppHaptics.wrong();
                    Navigator.of(context).pop();
                    onBlock();
                  },
                  icon: Icon(Icons.block_rounded, size: 17, color: c.wrong),
                  label: Text(
                    isEn ? 'Block' : 'Engelle',
                    style: TextStyle(color: c.wrong, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(AppTokens.rMd),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
