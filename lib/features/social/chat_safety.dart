import 'package:flutter/material.dart';
import '../../core/services/social_hub_service.dart';

enum ChatSafetyAction { report, block }

class ChatSafetyMenu extends StatelessWidget {
  const ChatSafetyMenu({
    super.key,
    required this.en,
    required this.onSelected,
    this.compact = false,
  });
  final bool en, compact;
  final ValueChanged<ChatSafetyAction> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<ChatSafetyAction>(
    tooltip: en ? 'Chat safety' : 'Sohbet güvenliği',
    icon: Icon(Icons.more_vert, size: compact ? 18 : 24),
    padding: EdgeInsets.zero,
    onSelected: onSelected,
    itemBuilder: (_) => [
      PopupMenuItem(
        value: ChatSafetyAction.report,
        child: Row(
          children: [
            const Icon(Icons.flag_outlined),
            const SizedBox(width: 10),
            Flexible(child: Text(en ? 'Report user' : 'Kullanıcıyı bildir')),
          ],
        ),
      ),
      PopupMenuItem(
        value: ChatSafetyAction.block,
        child: Row(
          children: [
            const Icon(Icons.block_rounded),
            const SizedBox(width: 10),
            Flexible(child: Text(en ? 'Block messages' : 'Mesajları engelle')),
          ],
        ),
      ),
    ],
  );
}

/// Keeps the menu outside the message so stickers and short replies stay compact.
class MatchMessageSafety extends StatelessWidget {
  const MatchMessageSafety({
    super.key,
    required this.en,
    required this.child,
    required this.onSelected,
  });

  final bool en;
  final Widget child;
  final ValueChanged<ChatSafetyAction> onSelected;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Flexible(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () => onSelected(ChatSafetyAction.report),
          child: child,
        ),
      ),
      ChatSafetyMenu(en: en, compact: true, onSelected: onSelected),
    ],
  );
}

Future<bool> moderateChat(
  BuildContext context, {
  required ChatSafetyAction action,
  required String player,
  required String name,
  required bool en,
  Future<void> Function(String, {String? evidence})? submit,
  String? message,
  String? messageId,
  String? threadId,
  String? roomCode,
}) async {
  String t(String tr, String english) => en ? english : tr;
  final block = action == ChatSafetyAction.block;
  final reasons = [
    t('Taciz veya hakaret', 'Harassment or abuse'),
    t('Spam veya dolandırıcılık', 'Spam or scam'),
    t('Uygunsuz içerik', 'Inappropriate content'),
    t('Diğer', 'Other'),
  ];
  String? reason;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        scrollable: true,
        title: Text(
          block
              ? t('Mesajları engelle?', 'Block messages?')
              : t('Kullanıcıyı bildir', 'Report user'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (block && roomCode != null)
              Text(
                t(
                  'Maç devam eder. Bu oyuncunun mesajları ve tepkileri gizlenir. Birbirinize özel mesaj veya düello daveti gönderemezsiniz.',
                  'The match continues. This player’s messages and reactions will be hidden. Neither of you can send direct messages or duel invites.',
                ),
              )
            else if (block)
              Text(
                t(
                  'Birbirinize özel mesaj veya düello daveti gönderemezsiniz.',
                  'Neither of you will be able to send direct messages or duel invites.',
                ),
              )
            else ...[
              if (message != null) ...[
                Text(
                  t(
                    'Bu mesaj inceleme için paylaşılacak:',
                    'This message will be shared for review:',
                  ),
                ),
                const SizedBox(height: 6),
                SelectableText(message),
                const Divider(),
              ] else
                Text(
                  t(
                    'Bildirim nedenini seç. Sohbet geçmişin paylaşılmaz.',
                    'Choose a reason. Your chat history will not be shared.',
                  ),
                ),
              for (final r in reasons)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(r),
                  leading: Icon(
                    reason == r
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                  ),
                  onTap: () => refresh(() => reason = r),
                ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('Vazgeç', 'Cancel')),
          ),
          FilledButton(
            onPressed: block || reason != null
                ? () => Navigator.pop(ctx, true)
                : null,
            child: Text(block ? t('Engelle', 'Block') : t('Bildir', 'Report')),
          ),
        ],
      ),
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  final evidence = [
    reason,
    if (threadId != null) 'thread=$threadId',
    if (roomCode != null) 'room=$roomCode',
    if (messageId != null) 'message=$messageId',
    message,
  ].whereType<String>().join(' • ');
  try {
    await (submit ?? SocialHubService.instance.moderatePlayer)(
      player,
      evidence: block ? null : String.fromCharCodes(evidence.runes.take(2000)),
    );
    if (context.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            block
                ? t('Mesajlar engellendi.', 'Messages blocked.')
                : t('Bildirimin alındı.', 'Report received.'),
          ),
        ),
      );
    }
    return true;
  } catch (_) {
    if (context.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            t(
              'İşlem tamamlanamadı. Tekrar dene.',
              'Could not complete the action. Try again.',
            ),
          ),
        ),
      );
    }
    return false;
  }
}
