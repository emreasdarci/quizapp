import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/haptics.dart';

/// Compact 4-tile tactile Joker bar matching QuiZapp's Light & Soft Dark system.
/// Includes a subtle "Claim 25 bonus coins" trigger whenever coins are low.
class JokerBarWidget extends StatelessWidget {
  const JokerBarWidget({
    super.key,
    required this.lang,
    required this.coins,
    required this.usedJokers,
    required this.enabled,
    required this.onUseJoker,
    required this.onWatchAd,
  });

  final String lang;
  final int coins;
  final Set<String> usedJokers;
  final bool enabled;
  final ValueChanged<String> onUseJoker;
  final VoidCallback onWatchAd;

  static const List<String> order = [
    'fifty_fifty',
    'double_dip',
    'skip_keep_streak',
    'audience_hint',
  ];

  static String label(String type, String lang) {
    final isEn = lang == 'en';
    switch (type) {
      case 'fifty_fifty':
        return '50/50';
      case 'double_dip':
        return isEn ? '2x Try' : 'Çift Şans';
      case 'skip_keep_streak':
        return isEn ? 'Skip' : 'Pas Geç';
      default:
        return isEn ? 'Stats' : 'İstatistik';
    }
  }

  static IconData icon(String type) {
    switch (type) {
      case 'fifty_fifty':
        return Icons.filter_2_rounded;
      case 'double_dip':
        return Icons.looks_two_rounded;
      case 'skip_keep_streak':
        return Icons.fast_forward_rounded;
      default:
        return Icons.bar_chart_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final isEn = lang == 'en';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < order.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _JokerTile(
                  key: ValueKey('joker_${order[i]}'),
                  icon: icon(order[i]),
                  label: label(order[i], lang),
                  cost: DemoBackend.jokerCosts[order[i]]!,
                  used: usedJokers.contains(order[i]),
                  affordable: coins >= DemoBackend.jokerCosts[order[i]]!,
                  enabled: enabled,
                  onTap: () {
                    AppHaptics.joker();
                    if (coins < DemoBackend.jokerCosts[order[i]]!) {
                      onWatchAd();
                    } else {
                      onUseJoker(order[i]);
                    }
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        InkWell(
          onTap: () {
            AppHaptics.tap();
            onWatchAd();
          },
          borderRadius: BorderRadius.circular(AppTokens.rPill),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              runSpacing: 2,
              children: [
                Text(
                  isEn ? 'Need coins?' : 'Jetonun az mı?',
                  style: TextStyle(
                    fontSize: 12,
                    color: c.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Icon(
                  Icons.play_circle_outline_rounded,
                  size: 16,
                  color: c.brand,
                ),
                Text(
                  isEn ? 'Watch ad · +25 coins' : 'Reklam izle · +25 jeton',
                  style: TextStyle(
                    fontSize: 12,
                    color: c.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _JokerTile extends StatelessWidget {
  const _JokerTile({
    super.key,
    required this.icon,
    required this.label,
    required this.cost,
    required this.used,
    required this.affordable,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int cost;
  final bool used;
  final bool affordable;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final active = enabled && !used;

    return Material(
      color: used ? c.surfaceMuted : c.surface,
      borderRadius: BorderRadius.circular(AppTokens.rMd),
      child: InkWell(
        onTap: active ? onTap : null,
        borderRadius: BorderRadius.circular(AppTokens.rMd),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.rMd),
            border: Border.all(
              color: !active
                  ? c.border
                  : (affordable ? c.border : c.gold.withValues(alpha: 0.6)),
              width: 1.4,
            ),
          ),
          child: Opacity(
            opacity: active ? 1.0 : 0.48,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: used ? c.textSecondary : c.textPrimary,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.monetization_on_rounded,
                      size: 12,
                      color: c.gold,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      '$cost',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: affordable ? c.textSecondary : c.gold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
