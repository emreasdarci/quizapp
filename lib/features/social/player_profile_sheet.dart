import 'chat_safety.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/services/handles.dart';
import '../../core/services/social_hub_service.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/cover_image.dart';
import 'live_room.dart';
import 'social_direct_chat_screen.dart';

/// Live player profile modal opened from chats, live rooms, search, or inbox.
/// Shows stats, followers/following, favorite shows, social links, follow toggle,
/// smart DM button, duel invite, and report/block.
class PlayerProfileSheet extends StatefulWidget {
  const PlayerProfileSheet({
    super.key,
    required this.playerId,
    required this.en,
    this.initialName,
    this.initialAvatar,
    this.fromChat = false,
  });

  final String playerId;
  final bool en;
  final String? initialName;
  final String? initialAvatar;
  final bool fromChat;

  static Future<void> show(
    BuildContext context, {
    required String playerId,
    required bool en,
    String? initialName,
    String? initialAvatar,
    bool fromChat = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: QuiZappColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => PlayerProfileSheet(
        playerId: playerId,
        en: en,
        initialName: initialName,
        initialAvatar: initialAvatar,
        fromChat: fromChat,
      ),
    );
  }

  @override
  State<PlayerProfileSheet> createState() => _PlayerProfileSheetState();
}

class _PlayerProfileSheetState extends State<PlayerProfileSheet> {
  PlayerProfileData? _profile;
  bool _loading = true;
  bool _busyFollow = false;
  String? _error;

  String t(String tr, String en) => widget.en ? en : tr;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await SocialHubService.instance.fetchProfile(widget.playerId);
      if (mounted) {
        setState(() {
          _profile = p;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = t('Profil yüklenemedi.', 'Could not load profile.');
        });
      }
    }
  }

  Future<void> _toggleFollow() async {
    final p = _profile;
    if (p == null || _busyFollow || p.isSelf || p.isBlocked) return;
    setState(() => _busyFollow = true);
    try {
      await SocialHubService.instance.toggleFollow(p.playerId, !p.iFollow);
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('İşlem tamamlanamadı.', 'Action failed.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busyFollow = false);
    }
  }

  Future<void> _openDm() async {
    final p = _profile;
    if (p == null || p.isSelf || p.isBlocked) return;
    if (widget.fromChat) {
      Navigator.of(context).pop();
      return;
    }
    final nav = Navigator.of(context);
    nav.pop();
    await nav.push(
      MaterialPageRoute(
        builder: (_) => SocialDirectChatScreen(
          peerPlayerId: p.playerId,
          peerName: p.username,
          peerAvatar: p.avatarAsset,
          initialThreadId: p.threadId,
          en: widget.en,
        ),
      ),
    );
  }

  Future<void> _inviteDuel() async {
    final p = _profile;
    if (p == null || p.isSelf || p.isBlocked) return;
    final b = DemoBackend.instance;
    final favShow = p.favoriteShowIds
        .map((id) => b.shows.where((s) => s.id == id).firstOrNull)
        .nonNulls
        .firstOrNull;
    final poolKey = favShow?.id ?? 'turkish_tv_series';
    final title = favShow != null
        ? (widget.en ? favShow.titleEn : favShow.titleTr)
        : (widget.en ? 'Turkish Series' : 'Türk Dizileri');
    final nav = Navigator.of(context);
    final rootContext = nav.context;
    nav.pop();
    await openLive(rootContext, {
      'op': 'matchmake',
      'pool': poolKey,
      'count': 10,
      'title': title,
      'party': false,
      'targetPlayerId': p.playerId,
      'targetName': p.username,
    });
  }

  Future<void> _moderate(ChatSafetyAction action) async {
    final p = _profile;
    if (p == null || p.isSelf) return;
    final done = await moderateChat(
      context,
      action: action,
      player: p.playerId,
      name: p.username,
      en: widget.en,
    );
    if (mounted && done && action == ChatSafetyAction.block) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final p = _profile;
    final online = SocialHubService.instance.isOnline(widget.playerId);
    final backend = DemoBackend.instance;

    if (_loading && p == null) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null && p == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: TextStyle(color: c.textSecondary)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _load,
              child: Text(t('Tekrar dene', 'Retry')),
            ),
          ],
        ),
      );
    }

    final prof = p!;
    final favShows = prof.favoriteShowIds
        .map((id) => backend.shows.where((s) => s.id == id).firstOrNull)
        .nonNulls
        .toList();

    final followLabel = prof.isMutual
        ? t('Karşılıklı ✓', 'Mutual ✓')
        : prof.iFollow
        ? t('Takip Ediliyor', 'Following')
        : prof.followsMe
        ? t('Geri Takip Et', 'Follow Back')
        : t('Takip Et', 'Follow');

    final dmLabel = prof.isMutual || prof.dmStatus == 'accepted'
        ? t('Mesaj Gönder', 'Message')
        : prof.dmStatus == 'pending_out'
        ? t('İstek Bekliyor', 'Request Sent')
        : prof.dmStatus == 'pending_in'
        ? t('İsteği Gör', 'View Request')
        : t('Mesaj İsteği', 'Message Request');

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: c.surfaceMuted,
                    backgroundImage: AssetImage(prof.avatarAsset),
                  ),
                  if (online)
                    Positioned(
                      right: 1,
                      bottom: 1,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: c.correct,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.surface, width: 2.5),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            prof.username,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        if (prof.isMutual) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: c.brandSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              t('Karşılıklı', 'Mutual'),
                              style: TextStyle(
                                color: c.brand,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${prof.league} • ${online ? t("Çevrimiçi", "Online") : t("Çevrimdışı", "Offline")}',
                      style: TextStyle(
                        color: online ? c.correct : c.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (!prof.isSelf && !prof.isBlocked)
                ChatSafetyMenu(en: widget.en, onSelected: _moderate),
            ],
          ),
          const SizedBox(height: 16),

          // Stats & Follow Counts
          Row(
            children: [
              _StatBox(
                label: t('Takipçi', 'Followers'),
                value: '${prof.followers}',
              ),
              const SizedBox(width: 8),
              _StatBox(
                label: t('Takip', 'Following'),
                value: '${prof.following}',
              ),
              const SizedBox(width: 8),
              _StatBox(
                label: t('Puan', 'Points'),
                value: '${prof.totalPoints}',
              ),
              const SizedBox(width: 8),
              _StatBox(
                label: t('Doğru', 'Correct'),
                value: '${prof.wins}/${prof.matchesPlayed}',
              ),
            ],
          ),

          if (!prof.isSelf && !prof.isBlocked) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: prof.iFollow ? c.surfaceMuted : c.brand,
                      foregroundColor: prof.iFollow
                          ? c.textPrimary
                          : Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: _busyFollow ? null : _toggleFollow,
                    icon: Icon(
                      prof.iFollow
                          ? Icons.how_to_reg_rounded
                          : Icons.person_add_alt_1_rounded,
                      size: 18,
                    ),
                    label: Text(
                      followLabel,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: _openDm,
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 18,
                    ),
                    label: Text(
                      dmLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (prof.allowRandomInvites || prof.isMutual)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
                onPressed: _inviteDuel,
                icon: const Icon(Icons.bolt_rounded, size: 18),
                label: Text(
                  t('Canlı Düelloya Davet Et', 'Invite to Live Duel'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
          ],

          if (prof.isBlocked)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                t(
                  'Bu kullanıcıyla iletişim engelli.',
                  'Interaction is blocked.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTokens.wrong,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),

          if (favShows.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              t('Favori Yapımları', 'Favorite Titles'),
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 108,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: favShows.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final s = favShows[i];
                  return SizedBox(
                    width: 84,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: CoverImage(
                            s.coverAsset,
                            width: 84,
                            height: 82,
                            fit: BoxFit.cover,
                            cacheWidth: 220,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.en ? s.titleEn : s.titleTr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],

          if (prof.socialLinks.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              t('Sosyal Hesaplar', 'Social Links'),
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final e in prof.socialLinks.entries)
                  if (platforms.containsKey(e.key) && e.value.isNotEmpty)
                    Chip(
                      label: Text('${e.key}: @${e.value}'),
                      visualDensity: VisualDensity.compact,
                    ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: c.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
