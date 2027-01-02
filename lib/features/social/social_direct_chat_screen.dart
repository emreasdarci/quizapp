import 'chat_safety.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/services/message_moderation_service.dart';
import '../../core/services/social_hub_service.dart';
import '../../core/theme/app_tokens.dart';
import 'chat_thread.dart';
import 'player_profile_sheet.dart';

/// Smart Supabase DM chat screen:
/// - Mutual followers can chat immediately without exchanging DM codes.
/// - Non-mutual users may send 1 request message; a 2nd message is blocked until
///   the recipient accepts (or they follow each other mutually).
/// - Tapping the peer's header opens their full `PlayerProfileSheet`.
class SocialDirectChatScreen extends StatefulWidget {
  const SocialDirectChatScreen({
    super.key,
    required this.peerPlayerId,
    required this.peerName,
    required this.peerAvatar,
    required this.en,
    this.initialThreadId,
  });

  final String peerPlayerId;
  final String peerName;
  final String peerAvatar;
  final bool en;
  final String? initialThreadId;

  @override
  State<SocialDirectChatScreen> createState() => _SocialDirectChatScreenState();
}

class _SocialDirectChatScreenState extends State<SocialDirectChatScreen> {
  String? _threadId;
  PlayerProfileData? _peer;
  DirectThreadDetail? _detail;
  bool _loading = true;
  bool _responding = false;
  bool _moderating = false;
  int _revision = 0;

  Future<void> _moderate(
    ChatSafetyAction action, [
    SocialChatMessage? message,
  ]) async {
    if (_moderating) return;
    setState(() => _moderating = true);
    final success = await moderateChat(
      context,
      action: action,
      player: widget.peerPlayerId,
      name: _peer?.username ?? widget.peerName,
      en: widget.en,
      message: message?.text,
      messageId: message?.id,
      threadId: _threadId,
    );
    if (!mounted) return;
    if (success && action == ChatSafetyAction.block) {
      _revision++;
      Navigator.of(context).pop();
    } else {
      setState(() => _moderating = false);
    }
  }

  StreamSubscription<Map<String, dynamic>>? _sub;

  String t(String tr, String en) => widget.en ? en : tr;

  @override
  void initState() {
    super.initState();
    _threadId = widget.initialThreadId;
    _load();
    _sub = SocialHubService.instance.events.listen((ev) {
      final type = (ev['type'] ?? '').toString();
      if (type == 'dm_message' ||
          type == 'dm_status' ||
          type == 'follow_update') {
        final tid = ev['threadId']?.toString();
        final sender = ev['sender']?.toString() ?? ev['from']?.toString();
        if (tid == _threadId || sender == widget.peerPlayerId) {
          unawaited(_load(silent: true));
        }
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    final revision = ++_revision;
    if (!silent) setState(() => _loading = true);
    try {
      final prof = await SocialHubService.instance.fetchProfile(
        widget.peerPlayerId,
      );
      final tid = _threadId ?? prof.threadId;
      DirectThreadDetail? detail;
      if (!prof.isBlocked && tid != null && tid.isNotEmpty) {
        detail = await SocialHubService.instance.fetchMessages(tid);
      }
      if (!mounted || revision != _revision) return;
      setState(() {
        _peer = prof;
        _threadId = tid;
        _detail = detail;
        _loading = false;
      });
    } catch (_) {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  Future<void> _openPeerProfile() async {
    await PlayerProfileSheet.show(
      context,
      playerId: widget.peerPlayerId,
      initialName: _peer?.username ?? widget.peerName,
      initialAvatar: _peer?.avatarAsset ?? widget.peerAvatar,
      en: widget.en,
      fromChat: true,
    );
    if (mounted) unawaited(_load(silent: true));
  }

  Future<void> _send(String text) async {
    if (_moderating || _peer?.isBlocked != false) return;
    final clean = text.trim();
    if (clean.isEmpty) return;
    final mod = MessageModerationService.instance.evaluate(clean);
    if (!mod.allowed) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'Mesaj topluluk kurallarına uygun değil.',
                'Message violates community guidelines.',
              ),
            ),
          ),
        );
      }
      return;
    }
    try {
      final res = await SocialHubService.instance.sendDirectMessage(
        widget.peerPlayerId,
        clean,
      );
      _threadId = res['threadId']?.toString() ?? _threadId;
      await _load(silent: true);
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('blocked') && mounted) unawaited(_load(silent: true));
      final friendly = msg.contains('request_pending')
          ? t(
              'Karşı taraf mesaj isteğini kabul etmeden 2. mesajı gönderemezsin.',
              'Wait for the recipient to accept your request before sending a 2nd message.',
            )
          : msg.contains('request_declined')
          ? t(
              'Bu mesaj isteği reddedildi. Karşılıklı takipleşmeden mesaj atamazsın.',
              'This message request was declined. Mutual follow is required to message.',
            )
          : msg.contains('blocked')
          ? t(
              'Bu kullanıcıya mesaj gönderemezsin.',
              'Cannot message this user.',
            )
          : t('Mesaj gönderilemedi.', 'Could not send message.');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendly)));
      }
    }
  }

  Future<void> _respond(bool accept) async {
    final tid = _threadId;
    if (tid == null || _responding) return;
    setState(() => _responding = true);
    try {
      await SocialHubService.instance.respondToRequest(tid, accept);
      await _load(silent: true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('İşlem başarısız.', 'Action failed.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _responding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final peerName = _peer?.username ?? widget.peerName;
    final peerAvatar = _peer?.avatarAsset ?? widget.peerAvatar;
    final isMutual = _detail?.isMutual ?? _peer?.isMutual ?? false;
    final status = _detail?.status ?? _peer?.dmStatus ?? 'none';
    final myPid = SocialHubService.instance.myPlayerId;
    final isIncomingPending =
        _detail != null &&
        !isMutual &&
        _detail!.status == 'pending' &&
        _detail!.requester != myPid;
    final isOutgoingPending =
        _detail != null &&
        !isMutual &&
        _detail!.status == 'pending' &&
        _detail!.requester == myPid &&
        !_detail!.canSend;
    final isDeclinedOut =
        !isMutual &&
        (_detail?.status == 'declined' && _detail?.requester == myPid ||
            status == 'declined_out');
    final isBlocked = _peer?.isBlocked == true;

    final canSend =
        _peer != null &&
        !_moderating &&
        !isBlocked &&
        !isOutgoingPending &&
        !isDeclinedOut &&
        (_detail?.canSend ?? true);

    final msgs = [
      for (final m in _detail?.messages ?? const <DirectMessageItem>[])
        SocialChatMessage(
          id: '${m.id}',
          senderId: m.sender,
          senderName: m.isMine ? '' : peerName,
          text: m.body,
          isMine: m.isMine,
          at: m.createdAt,
        ),
    ];

    Widget? banner;
    if (_peer == null) {
      banner = TextButton(
        onPressed: () => _load(),
        child: Text(
          t('Sohbet yüklenemedi. Tekrar dene.', 'Chat unavailable. Try again.'),
        ),
      );
    } else if (isBlocked) {
      banner = _NoticeBanner(
        icon: Icons.block_rounded,
        color: AppTokens.wrong,
        text: t('Bu kullanıcı engelli.', 'This user is blocked.'),
      );
    } else if (isMutual) {
      banner = _NoticeBanner(
        icon: Icons.verified_rounded,
        color: c.correct,
        text: t(
          'Karşılıklı takip • DM koda gerek kalmadan aktif',
          'Mutual follow • Direct messages active without code',
        ),
      );
    } else if (isOutgoingPending) {
      banner = _NoticeBanner(
        icon: Icons.hourglass_top_rounded,
        color: Colors.amber.shade700,
        text: t(
          'Mesaj isteğin gönderildi. Karşı taraf onaylamadan 2. mesajı gönderemezsin.',
          'Request sent. You cannot send a 2nd message until they accept.',
        ),
      );
    } else if (isDeclinedOut) {
      banner = _NoticeBanner(
        icon: Icons.do_not_disturb_on_rounded,
        color: AppTokens.wrong,
        text: t(
          'Mesaj isteği reddedildi. Karşılıklı takipleşince sohbet tekrar açılır.',
          'Message request declined. Follow each other mutually to unlock chat.',
        ),
      );
    } else if (status == 'none' || status == 'pending_out') {
      banner = _NoticeBanner(
        icon: Icons.mark_chat_unread_outlined,
        color: c.brand,
        text: t(
          'Takipleşmiyorsunuz: 1 mesaj isteği gönderebilirsin; onaylanmadan 2. mesaj gitmez.',
          'Not mutual followers: you can send 1 request message until accepted.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: _openPeerProfile,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: c.surfaceMuted,
                  backgroundImage: AssetImage(peerAvatar),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        peerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        t('Profili görüntüle ›', 'View profile ›'),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: c.brand,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (!isBlocked) ChatSafetyMenu(en: widget.en, onSelected: _moderate),
          IconButton(
            tooltip: t('Profil', 'Profile'),
            icon: const Icon(Icons.person_outline_rounded),
            onPressed: _openPeerProfile,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Column(
                children: [
                  if (!isBlocked && isIncomingPending)
                    Container(
                      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: c.brand.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            t(
                              '$peerName sana mesaj isteği gönderdi. Kabul edersen sohbet devam eder.',
                              '$peerName sent you a message request. Accept to continue chatting.',
                            ),
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _responding
                                      ? null
                                      : () => _respond(false),
                                  child: Text(t('Reddet', 'Decline')),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton(
                                  onPressed: _responding
                                      ? null
                                      : () => _respond(true),
                                  child: Text(t('Kabul Et', 'Accept')),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: ChatThread(
                      en: widget.en,
                      inputKey: 'social_dm_${widget.peerPlayerId}',
                      messages: msgs,
                      onReport: (message) =>
                          _moderate(ChatSafetyAction.report, message),
                      emptyTitle: peerName,
                      avatar: GestureDetector(
                        onTap: _openPeerProfile,
                        child: CircleAvatar(
                          radius: 36,
                          backgroundImage: AssetImage(peerAvatar),
                        ),
                      ),
                      disabled: !canSend,
                      notice: banner,
                      onSend: _send,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
