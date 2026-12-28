import 'package:flutter/material.dart';
import '../../core/services/privacy_notice.dart';
import '../../core/services/rewarded_ad_service.dart';

class PrivacyLink extends StatelessWidget {
  const PrivacyLink({super.key, required this.en});
  final bool en;
  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      onPressed: () => showPrivacy(context, en),
      icon: const Icon(Icons.privacy_tip_outlined, size: 18),
      label: Text(noticeTitle(en)),
    ),
  );
}

void showPrivacy(BuildContext context, bool en) {
  showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(noticeTitle(en), style: Theme.of(ctx).textTheme.headlineSmall),
            const SizedBox(height: 8),
            const SelectableText('$operatorName · $supportEmail · $websiteDomain'),
            Text(
              'QuiZapp · $noticeVersion',
              style: Theme.of(ctx).textTheme.labelMedium,
            ),
            const Divider(height: 24),
            for (final (title, body) in privacySections(en)) ...[
              Text(
                title,
                style: Theme.of(
                  ctx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(body, style: const TextStyle(height: 1.45)),
              const SizedBox(height: 18),
            ],
            ListenableBuilder(
              listenable: RewardedAdService.instance,
              builder: (context, _) {
                if (!RewardedAdService.instance.privacyOptionsRequired) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        RewardedAdService.instance.showPrivacyOptionsForm(),
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: Text(
                      en ? 'Ad privacy preferences' : 'Reklam izin tercihleri',
                    ),
                  ),
                );
              },
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(en ? 'Close' : 'Kapat'),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<Map<String, String>?> chooseRoomSharing(
  BuildContext context,
  bool en,
  Map<String, String> handles,
) {
  final chosen = <String, String>{};
  return showDialog<Map<String, String>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text(
          en
              ? 'Consent to share profiles'
              : 'Sosyal hesap paylaşımı için açık rıza',
        ),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              en
                  ? 'I consent to $operatorName displaying only the handles I select through the game server to current and future players in this room so they can find me.'
                  : 'Seçtiğim kullanıcı adlarının, bana ulaşabilmeleri için yalnızca bu odaya katılan ve sonradan katılacak oyunculara oyun sunucusu üzerinden $operatorName tarafından gösterilmesine açık rıza veriyorum.',
            ),
            for (final entry in handles.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.key),
                subtitle: Text('@${entry.value}'),
                value: chosen.containsKey(entry.key),
                onChanged: (v) => update(() {
                  if (v == true) {
                    chosen[entry.key] = entry.value;
                  } else {
                    chosen.remove(entry.key);
                  }
                }),
              ),
            Text(
              en
                  ? 'Sharing is optional. Withdraw with the unlink icon or leave the room. Copies already made may remain.'
                  : 'Paylaşmadan da oynayabilirsin. Bağlantıyı kes simgesinden rızanı geri alabilir veya odadan çıkabilirsin. Alınmış kopyalar kalabilir.',
            ),
            const SizedBox(height: 8),
            Text(roomConsentVersion, style: Theme.of(ctx).textTheme.labelSmall),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(en ? 'Do not share' : 'Paylaşma'),
          ),
          TextButton(
            onPressed: chosen.isEmpty ? null : () => Navigator.pop(ctx, chosen),
            child: Text(en ? 'I consent' : 'Açık rıza veriyorum'),
          ),
        ],
      ),
    ),
  );
}
