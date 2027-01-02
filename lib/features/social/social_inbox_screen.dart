import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/services/social_hub_service.dart';
import '../../core/theme/app_tokens.dart';
import 'inbox.dart';
import 'player_profile_sheet.dart';
import 'social_direct_chat_screen.dart';

/// Unified social messaging hub:
/// 1. Chats (mutual followers + accepted DM threads, no code required)
/// 2. Requests (incoming 1-message DM requests with Accept/Decline + profile preview)
/// 3. Players (discover/search online & active players, follow, view profile, message)
class SocialInboxScreen extends StatefulWidget {
  const SocialInboxScreen({super.key, required this.user, required this.en});

  final DemoUser user;
  final bool en;

  @override
  State<SocialInboxScreen> createState() => _SocialInboxScreenState();
}

class _SocialInboxScreenState extends State<SocialInboxScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  final TextEditingController _searchCtrl = TextEditingController();

  List<DirectThreadSummary> _threads = const [];
  List<PlayerProfileData> _players = const [];
  bool _loadingInbox = true;
  bool _loadingPlayers = true;
  Timer? _debounce;
  StreamSubscription<Map<String, dynamic>>? _sub;

  String t(String tr, String en) => widget.en ? en : tr;

  @override
  void initState() {
    super.initState();
    unawaited(SocialHubService.instance.start());
    _refreshInbox();
    _searchPlayers('');
    _sub = SocialHubService.instance.events.listen((_) {
      if (mounted) unawaited(_refreshInbox(silent: true));
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _debounce?.cancel();
    _tabs.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshInbox({bool silent = false}) async {
    if (!silent) setState(() => _loadingInbox = true);
    try {
      final list = await SocialHubService.instance.fetchInbox();
      if (mounted) {
        setState(() {
          _threads = list;
          _loadingInbox = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingInbox = false);
    }
  }

  Future<void> _searchPlayers(String query) async {
    setState(() => _loadingPlayers = true);
    try {
      final list = await SocialHubService.instance.searchPlayers(query);
      if (mounted) {
        setState(() {
          _players = list;
          _loadingPlayers = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingPlayers = false);
    }
  }

  void _openChat(DirectThreadSummary th) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SocialDirectChatScreen(
          peerPlayerId: th.peerPlayer,
          peerName: th.peerName,
          peerAvatar: th.peerAvatar,
          initialThreadId: th.threadId,
          en: widget.en,
        ),
      ),
    );
    if (mounted) unawaited(_refreshInbox(silent: true));
  }

  void _openProfile(String playerId, {String? name, String? avatar}) async {
    await PlayerProfileSheet.show(
      context,
      playerId: playerId,
      initialName: name,
      initialAvatar: avatar,
      en: widget.en,
    );
    if (mounted) {
      unawaited(_refreshInbox(silent: true));
      unawaited(_searchPlayers(_searchCtrl.text.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final activeChats = _threads
        .where((th) => !th.isIncomingRequest && th.status != 'declined')
        .toList();
    final incomingRequests = _threads
        .where((th) => th.isIncomingRequest)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(t('Mesajlar & Oyuncular', 'Messages & Players')),
        actions: [
          IconButton(
            tooltip: t('Şifreli DM Kodu', 'Encrypted DM Code'),
            icon: const Icon(Icons.vpn_key_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => Inbox(user: widget.user, en: widget.en),
                ),
              );
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: t('Sohbetler (${activeChats.length})', 'Chats (${activeChats.length})')),
            Tab(
              text: incomingRequests.isEmpty
                  ? t('İstekler', 'Requests')
                  : t('İstekler (${incomingRequests.length})', 'Requests (${incomingRequests.length})'),
            ),
            Tab(text: t('Oyuncu Bul', 'Find Players')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildThreadList(activeChats, c, isRequestTab: false),
          _buildThreadList(incomingRequests, c, isRequestTab: true),
          _buildPlayersTab(c),
        ],
      ),
    );
  }

  Widget _buildThreadList(
    List<DirectThreadSummary> items,
    QuiZappColors c, {
    required bool isRequestTab,
  }) {
    if (_loadingInbox) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isRequestTab
                    ? Icons.mark_chat_unread_outlined
                    : Icons.forum_outlined,
                size: 46,
                color: c.textSecondary,
              ),
              const SizedBox(height: 12),
              Text(
                isRequestTab
                    ? t('Bekleyen mesaj isteği yok.', 'No pending message requests.')
                    : t(
                        'Henüz sohbet yok. "Oyuncu Bul" sekmesinden takipleşip kodsuz DM başlatabilirsin!',
                        'No chats yet. Follow players in "Find Players" to message without codes!',
                      ),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _refreshInbox,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final th = items[i];
          final online = SocialHubService.instance.isOnline(th.peerPlayer);
          return Material(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: c.border),
              ),
              leading: GestureDetector(
                onTap: () => _openProfile(
                  th.peerPlayer,
                  name: th.peerName,
                  avatar: th.peerAvatar,
                ),
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundImage: AssetImage(th.peerAvatar),
                    ),
                    if (online)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: c.correct,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.surface, width: 2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      th.peerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (th.isMutual) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.verified_rounded, size: 15, color: c.brand),
                  ] else if (th.isOutgoingRequest) ...[
                    const SizedBox(width: 6),
                    Text(
                      t('• Onay bekliyor', '• Pending'),
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.amber.shade700,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                th.lastBody.isEmpty ? th.peerLeague : th.lastBody,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: th.unreadCount > 0
                  ? CircleAvatar(
                      radius: 12,
                      backgroundColor: c.brand,
                      child: Text(
                        '${th.unreadCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  : const Icon(Icons.chevron_right_rounded),
              onTap: () => _openChat(th),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPlayersTab(QuiZappColors c) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: t('Kullanıcı adı ara…', 'Search username…'),
              filled: true,
              fillColor: c.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.border),
              ),
            ),
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 280), () {
                if (mounted) _searchPlayers(v.trim());
              });
            },
          ),
        ),
        Expanded(
          child: _loadingPlayers
              ? const Center(child: CircularProgressIndicator())
              : _players.isEmpty
              ? Center(
                  child: Text(
                    t('Oyuncu bulunamadı.', 'No players found.'),
                    style: TextStyle(color: c.textSecondary),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
                  itemCount: _players.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final p = _players[i];
                    final online = SocialHubService.instance.isOnline(p.playerId);
                    return Material(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(16),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: c.border),
                        ),
                        leading: Stack(
                          children: [
                            CircleAvatar(
                              radius: 21,
                              backgroundImage: AssetImage(p.avatarAsset),
                            ),
                            if (online)
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  width: 11,
                                  height: 11,
                                  decoration: BoxDecoration(
                                    color: c.correct,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: c.surface,
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        title: Text(
                          p.username,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          '${p.league} • ${p.totalPoints} ${t("Puan", "Pts")}${p.isMutual ? " • ${t("Karşılıklı", "Mutual")}" : p.iFollow ? " • ${t("Takipte", "Following")}" : ""}',
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: () async {
                            await SocialHubService.instance.toggleFollow(
                              p.playerId,
                              !p.iFollow,
                            );
                            if (mounted) {
                              unawaited(_searchPlayers(_searchCtrl.text.trim()));
                            }
                          },
                          child: Text(
                            p.isMutual
                                ? t('Karşılıklı', 'Mutual')
                                : p.iFollow
                                ? t('Takipte', 'Following')
                                : t('Takip Et', 'Follow'),
                          ),
                        ),
                        onTap: () => _openProfile(
                          p.playerId,
                          name: p.username,
                          avatar: p.avatarAsset,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
