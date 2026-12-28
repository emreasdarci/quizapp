import '../../core/widgets/motion.dart';
import '../../core/services/studio.dart';
import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/services/rewarded_ad_service.dart';
import '../../core/theme/app_tokens.dart';

/// Mac sonu: kazanan, RP / jeton, lig ilerlemesi ve rahatsiz etmeyen 2x jeton butonu.
class MatchResultSheet extends StatefulWidget {
  const MatchResultSheet({super.key, required this.result});
  final DemoMatchResult result;

  static Future<void> show(BuildContext context, DemoMatchResult result) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: QuiZappColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => MatchResultSheet(result: result),
    );
  }

  @override
  State<MatchResultSheet> createState() => _MatchResultSheetState();
}

class _MatchResultSheetState extends State<MatchResultSheet> {
  String? _message;
  bool _busyAd = false;

  Future<void> _claim2x(String lang) async {
    if (_busyAd) return;
    final isEn = lang == 'en';
    if (DemoBackend.instance.remainingAdsToday <= 0) {
      setState(
        () => _message = isEn
            ? 'Daily rewarded ad limit reached (5/5).'
            : 'Günlük ödüllü reklam limitine ulaşıldı (5/5).',
      );
      return;
    }

    setState(() {
      _busyAd = true;
      if (!RewardedAdService.instance.isReady) {
        _message = isEn ? 'Loading ad...' : 'Reklam yükleniyor...';
      }
    });

    final outcome = await RewardedAdService.instance.showForReward();
    if (!mounted) return;
    setState(() => _busyAd = false);

    if (outcome != AdWatchOutcome.rewarded) {
      setState(
        () => _message = outcome == AdWatchOutcome.dismissed
            ? (isEn
                  ? 'Watch the full ad to double your coins.'
                  : 'Jetonu ikiye katlamak için reklamı tamamlamalısın.')
            : (isEn
                  ? 'Ad is not ready right now. Try again shortly.'
                  : 'Reklam şu an hazır değil. Biraz sonra tekrar dene.'),
      );
      return;
    }

    try {
      final extra = DemoBackend.instance.claimMatch2xReward(
        widget.result.roomId,
      );
      Studio.instance.play(Cue.reward);
      setState(
        () => _message = isEn
            ? 'Doubled! +$extra coins'
            : '2x uygulandı! +$extra jeton',
      );
    } on DemoFunctionsException catch (e) {
      setState(
        () => _message = isEn
            ? (e.code == 'resource-exhausted'
                  ? 'Daily rewarded ad limit reached (5/5).'
                  : 'Reward already claimed.')
            : e.message,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final backend = DemoBackend.instance;
    final lang = backend.language;
    final r = widget.result;
    final user = backend.currentUser!;
    final leagueIdx = DemoBackend.leagues.indexOf(r.newLeague);
    final isMax = leagueIdx >= DemoBackend.leagues.length - 1;
    final floor = DemoBackend.leagueThresholds[leagueIdx];
    final ceil = isMax ? floor : DemoBackend.leagueThresholds[leagueIdx + 1];
    final progress = isMax
        ? 1.0
        : ((r.newRankPoints - floor) / (ceil - floor)).clamp(0.0, 1.0);
    final doubled = backend.isMatchDoubled(r.roomId);
    final adsLeft = backend.remainingAdsToday;
    final won = r.placement == 1;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Flourish(
              accent: Accent.pulse,
              delay: 130,
              child: Icon(
                won ? Icons.emoji_events_rounded : Icons.military_tech_rounded,
                size: 56,
                color: c.gold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              won
                  ? (lang == 'en' ? 'You won!' : 'Kazanan Sensin!')
                  : (lang == 'en'
                        ? 'Winner: ${r.winnerName}'
                        : 'Kazanan: ${r.winnerName}'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 33,
                fontFamily: 'Barlow',
                fontWeight: FontWeight.w800,
                color: c.textPrimary,
              ),
            ),
            Text(
              '${lang == 'en' ? 'Placement' : 'Sıralaman'}: ${r.placement}/${r.totalPlayers} • ${r.score} ${lang == 'en' ? 'pts' : 'puan'}',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _stat('+${r.rpDelta} RP', c.brand, c),
                const SizedBox(width: 10),
                _stat(
                  '+${r.coinsEarned + (doubled ? r.coinsEarned : 0)} 🪙',
                  c.gold,
                  c,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  r.newLeague,
                  style: TextStyle(fontWeight: FontWeight.w800, color: c.brand),
                ),

                Text(
                  isMax
                      ? '${r.newRankPoints} RP • MAX'
                      : '${r.newRankPoints} / $ceil RP → ${DemoBackend.leagues[leagueIdx + 1]}',
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: c.surfaceMuted,
                color: c.brand,
              ),
            ),
            if (r.promoted) ...[
              const SizedBox(height: 10),
              Text(
                lang == 'en'
                    ? '🎉 Promoted: ${r.previousLeague} → ${r.newLeague}'
                    : '🎉 Lig atladın: ${r.previousLeague} → ${r.newLeague}',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w800, color: c.gold),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              '${lang == 'en' ? 'Balance' : 'Bakiye'}: 🪙 ${user.coins}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
            const SizedBox(height: 14),
            if (!doubled && adsLeft > 0)
              OutlinedButton.icon(
                key: const Key('claim_2x_button'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.gold,
                  side: BorderSide(color: c.gold.withValues(alpha: 0.6)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: _busyAd ? null : () => _claim2x(lang),
                icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                label: Text(
                  lang == 'en'
                      ? 'Watch ad · Double coins ($adsLeft left today)'
                      : 'Reklam izle · Jetonu ikiye katla (bugün $adsLeft hak)',
                ),
              )
            else if (!doubled)
              Text(
                lang == 'en'
                    ? 'Daily bonus limit reached — 2x returns tomorrow.'
                    : 'Günlük bonus limiti doldu — 2x yarın yenilenir.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: c.textSecondary),
              ),
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(
                _message!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: c.correctDark,
                ),
              ),
            ],
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(lang == 'en' ? 'Continue' : 'Devam Et'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String text, Color color, QuiZappColors c) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: c.textPrimary,
          ),
        ),
      ),
    );
  }
}
