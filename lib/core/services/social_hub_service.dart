import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase/supabase.dart';
import 'demo_backend.dart';
import 'play_mode.dart';

class PlayerProfileData {
  const PlayerProfileData({
    required this.playerId,
    required this.username,
    required this.avatarAsset,
    required this.league,
    this.totalPoints = 0,
    this.matchesPlayed = 0,
    this.wins = 0,
    this.favoriteShowIds = const [],
    this.socialLinks = const {},
    this.allowRandomInvites = true,
    this.followers = 0,
    this.following = 0,
    this.iFollow = false,
    this.followsMe = false,
    this.isMutual = false,
    this.isBlocked = false,
    this.isSelf = false,
    this.dmStatus = 'none',
    this.myPendingCount = 0,
    this.threadId,
  });

  final String playerId;
  final String username;
  final String avatarAsset;
  final String league;
  final int totalPoints;
  final int matchesPlayed;
  final int wins;
  final List<String> favoriteShowIds;
  final Map<String, String> socialLinks;
  final bool allowRandomInvites;
  final int followers;
  final int following;
  final bool iFollow;
  final bool followsMe;
  final bool isMutual;
  final bool isBlocked;
  final bool isSelf;
  final String dmStatus;
  final int myPendingCount;
  final String? threadId;

  factory PlayerProfileData.fromJson(Map<String, dynamic> j) {
    final rawLinks = j['socialLinks'];
    final links = <String, String>{};
    if (rawLinks is Map) {
      for (final e in rawLinks.entries) {
        if (e.value is String && (e.value as String).isNotEmpty) {
          links[e.key.toString()] = e.value as String;
        }
      }
    }
    return PlayerProfileData(
      playerId: (j['player'] ?? '').toString(),
      username: (j['username'] ?? 'Oyuncu').toString(),
      avatarAsset: (j['avatarAsset'] ?? 'assets/images/avatars/av_01.png')
          .toString(),
      league: (j['league'] ?? 'Başrol').toString(),
      totalPoints: (j['totalPoints'] as num?)?.toInt() ?? 0,
      matchesPlayed: (j['matchesPlayed'] as num?)?.toInt() ?? 0,
      wins: (j['wins'] as num?)?.toInt() ?? 0,
      favoriteShowIds: ((j['favoriteShowIds'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      socialLinks: links,
      allowRandomInvites: j['allowRandomInvites'] != false,
      followers: (j['followers'] as num?)?.toInt() ?? 0,
      following: (j['following'] as num?)?.toInt() ?? 0,
      iFollow: j['iFollow'] == true,
      followsMe: j['followsMe'] == true,
      isMutual: j['isMutual'] == true,
      isBlocked: j['isBlocked'] == true,
      isSelf: j['isSelf'] == true,
      dmStatus: (j['dmStatus'] ?? 'none').toString(),
      myPendingCount: (j['myPendingCount'] as num?)?.toInt() ?? 0,
      threadId: j['threadId']?.toString(),
    );
  }
}

class OnlinePeer {
  const OnlinePeer({
    required this.playerId,
    required this.username,
    required this.avatarAsset,
    required this.league,
    required this.status,
    required this.allowRandomInvites,
    required this.favoriteShowIds,
    this.poolKey,
  });

  final String playerId;
  final String username;
  final String avatarAsset;
  final String league;
  final String status; // 'idle' | 'searching' | 'in_match'
  final bool allowRandomInvites;
  final List<String> favoriteShowIds;
  final String? poolKey;
}

class MatchInvite {
  const MatchInvite({
    required this.inviteId,
    required this.roomCode,
    required this.poolKey,
    required this.title,
    required this.senderId,
    required this.senderName,
    required this.senderAvatar,
    required this.expiresAt,
  });

  final String inviteId;
  final String roomCode;
  final String poolKey;
  final String title;
  final String senderId;
  final String senderName;
  final String senderAvatar;
  final DateTime expiresAt;
}

class DirectThreadSummary {
  const DirectThreadSummary({
    required this.threadId,
    required this.peerPlayer,
    required this.peerName,
    required this.peerAvatar,
    required this.peerLeague,
    required this.status,
    required this.requester,
    required this.isIncomingRequest,
    required this.isOutgoingRequest,
    required this.isMutual,
    required this.lastBody,
    required this.lastAt,
    required this.unreadCount,
  });

  final String threadId;
  final String peerPlayer;
  final String peerName;
  final String peerAvatar;
  final String peerLeague;
  final String status;
  final String requester;
  final bool isIncomingRequest;
  final bool isOutgoingRequest;
  final bool isMutual;
  final String lastBody;
  final DateTime lastAt;
  final int unreadCount;

  factory DirectThreadSummary.fromJson(Map<String, dynamic> j) =>
      DirectThreadSummary(
        threadId: (j['threadId'] ?? '').toString(),
        peerPlayer: (j['peerPlayer'] ?? '').toString(),
        peerName: (j['peerName'] ?? 'Oyuncu').toString(),
        peerAvatar: (j['peerAvatar'] ?? 'assets/images/avatars/av_01.png')
            .toString(),
        peerLeague: (j['peerLeague'] ?? 'Başrol').toString(),
        status: (j['status'] ?? 'pending').toString(),
        requester: (j['requester'] ?? '').toString(),
        isIncomingRequest: j['isIncomingRequest'] == true,
        isOutgoingRequest: j['isOutgoingRequest'] == true,
        isMutual: j['isMutual'] == true,
        lastBody: (j['lastBody'] ?? '').toString(),
        lastAt:
            DateTime.tryParse((j['lastAt'] ?? '').toString()) ?? DateTime.now(),
        unreadCount: (j['unreadCount'] as num?)?.toInt() ?? 0,
      );
}

class DirectMessageItem {
  const DirectMessageItem({
    required this.id,
    required this.sender,
    required this.isMine,
    required this.body,
    required this.createdAt,
  });

  final int id;
  final String sender;
  final bool isMine;
  final String body;
  final DateTime createdAt;

  factory DirectMessageItem.fromJson(Map<String, dynamic> j) =>
      DirectMessageItem(
        id: (j['id'] as num?)?.toInt() ?? 0,
        sender: (j['sender'] ?? '').toString(),
        isMine: j['isMine'] == true,
        body: (j['body'] ?? '').toString(),
        createdAt:
            DateTime.tryParse((j['createdAt'] ?? '').toString()) ??
            DateTime.now(),
      );
}

class DirectThreadDetail {
  const DirectThreadDetail({
    required this.threadId,
    required this.peerPlayer,
    required this.status,
    required this.requester,
    required this.isMutual,
    required this.canSend,
    required this.messages,
  });

  final String threadId;
  final String peerPlayer;
  final String status;
  final String requester;
  final bool isMutual;
  final bool canSend;
  final List<DirectMessageItem> messages;

  factory DirectThreadDetail.fromJson(Map<String, dynamic> j) =>
      DirectThreadDetail(
        threadId: (j['threadId'] ?? '').toString(),
        peerPlayer: (j['peerPlayer'] ?? '').toString(),
        status: (j['status'] ?? 'pending').toString(),
        requester: (j['requester'] ?? '').toString(),
        isMutual: j['isMutual'] == true,
        canSend: j['canSend'] == true,
        messages: ((j['messages'] as List?) ?? const [])
            .map((e) => DirectMessageItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// Manages online presence (`lobby:online`), player profiles, follow graph,
/// smart DM requests, and random/direct duel invitations via Supabase.
class SocialHubService extends ChangeNotifier {
  SocialHubService._();
  static final SocialHubService instance = SocialHubService._();

  static const _prefAllowInvites = 'allow_random_duel_invites';

  String? myPlayerId;
  int myFollowers = 0;
  int myFollowing = 0;
  bool allowRandomInvites = true;
  String _presenceStatus = 'idle';
  String? _presencePoolKey;

  RealtimeChannel? _lobbyChannel;
  RealtimeChannel? _userChannel;
  bool _started = false;
  Timer? _inviteExpiryTimer;

  final List<OnlinePeer> _onlinePeers = [];
  List<OnlinePeer> get onlinePeers => List.unmodifiable(_onlinePeers);

  final ValueNotifier<MatchInvite?> incomingInvite = ValueNotifier(null);
  final ValueNotifier<int> socialTick = ValueNotifier(0);

  final StreamController<Map<String, dynamic>> _events =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get events => _events.stream;

  Future<void> start() async {
    if (!accountsEnabled || !signedInOnline) return;
    final user = DemoBackend.instance.currentUser;
    if (user == null || user.needsProfileSetup || user.uid != accounts.auth.currentUser?.id) return;

    final prefs = await SharedPreferences.getInstance();
    allowRandomInvites = prefs.getBool(_prefAllowInvites) ?? true;

    await syncMyProfile();
    if (myPlayerId == null || myPlayerId!.isEmpty) return;

    if (_started) {
      await _trackPresence();
      return;
    }
    _started = true;

    final token = accounts.auth.currentSession?.accessToken;
    if (token != null) {
      await accounts.realtime.setAuth(token);
    }

    _subscribeUserChannel(myPlayerId!);
    _subscribeLobbyChannel();
  }

  Future<void> stop() async {
    _started = false;
    _inviteExpiryTimer?.cancel();
    _inviteExpiryTimer = null;
    incomingInvite.value = null;
    _onlinePeers.clear();
    final l = _lobbyChannel;
    _lobbyChannel = null;
    if (l != null) unawaited(accounts.removeChannel(l));
    final u = _userChannel;
    _userChannel = null;
    if (u != null) unawaited(accounts.removeChannel(u));
    myPlayerId = null;
    notifyListeners();
  }

  Future<void> syncMyProfile({
    bool? allowRandomInvites,
    Map<String, String>? socialLinks,
  }) async {
    if (!accountsEnabled || !signedInOnline) return;
    final user = DemoBackend.instance.currentUser;
    if (user == null || user.needsProfileSetup || user.uid != accounts.auth.currentUser?.id) return;

    if (allowRandomInvites != null) {
      this.allowRandomInvites = allowRandomInvites;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefAllowInvites, allowRandomInvites);
    }

    try {
      final raw = await accounts.rpc(
        'quiz_profile_upsert',
        params: {
          'p_username': user.username,
          'p_avatar_asset': user.avatarAsset,
          'p_league': user.league,
          'p_total_points': user.points,
          'p_matches_played': user.totalAnswered,
          'p_wins': user.totalCorrect,
          'p_favorite_show_ids': user.favoriteShowIds,
          'p_social_links': socialLinks ?? const <String, String>{},
          'p_allow_random_invites': this.allowRandomInvites,
        },
      );
      if (raw is Map) {
        myPlayerId = raw['player']?.toString();
        myFollowers = (raw['followers'] as num?)?.toInt() ?? myFollowers;
        myFollowing = (raw['following'] as num?)?.toInt() ?? myFollowing;
        if (raw.containsKey('isPartner')) {
          DemoBackend.instance.updatePartnerStatus(
            isPartner: raw['isPartner'] == true,
            partnerName: raw['partnerName']?.toString(),
          );
        }
        notifyListeners();
      }
      if (_started) {
        await _trackPresence();
      }
    } catch (_) {
      // Non-fatal offline/unverified sync
    }
  }

  void _subscribeUserChannel(String playerId) {
    final old = _userChannel;
    if (old != null) unawaited(accounts.removeChannel(old));
    final ch = accounts.channel(
      'user:$playerId',
      opts: const RealtimeChannelConfig(private: true),
    );
    _userChannel = ch;
    ch.onBroadcast(
      event: 'social',
      callback: (payload) {
        final data = Map<String, dynamic>.from(payload);
        final inner = data['payload'] is Map
            ? Map<String, dynamic>.from(data['payload'] as Map)
            : data;
        final type = (inner['type'] ?? '').toString();
        if (type == 'quick_chat' || type == 'reaction') {
          _privateRoomMessages.add(inner);
          return;
        }
        _events.add(inner);
        socialTick.value++;
        if (type == 'match_invite') {
          _handleIncomingInvite(inner);
        }
      },
    );
    ch.subscribe();
  }

  void _handleIncomingInvite(Map<String, dynamic> data) {
    if (_presenceStatus == 'in_match') return;
    final expires =
        DateTime.tryParse((data['expiresAt'] ?? '').toString()) ??
        DateTime.now().add(const Duration(seconds: 14));
    final inv = MatchInvite(
      inviteId: (data['inviteId'] ?? '').toString(),
      roomCode: (data['roomCode'] ?? '').toString(),
      poolKey: (data['poolKey'] ?? '').toString(),
      title: (data['title'] ?? '').toString(),
      senderId: (data['sender'] ?? '').toString(),
      senderName: (data['senderName'] ?? 'Oyuncu').toString(),
      senderAvatar: (data['senderAvatar'] ?? 'assets/images/avatars/av_01.png')
          .toString(),
      expiresAt: expires,
    );
    if (inv.inviteId.isEmpty || inv.roomCode.isEmpty) return;
    incomingInvite.value = inv;
    _inviteExpiryTimer?.cancel();
    final left = expires.difference(DateTime.now());
    _inviteExpiryTimer = Timer(
      left.isNegative ? const Duration(seconds: 1) : left,
      () {
        if (incomingInvite.value?.inviteId == inv.inviteId) {
          incomingInvite.value = null;
        }
      },
    );
  }

  void dismissIncomingInvite() {
    _inviteExpiryTimer?.cancel();
    incomingInvite.value = null;
  }

  void _subscribeLobbyChannel() {
    final old = _lobbyChannel;
    if (old != null) unawaited(accounts.removeChannel(old));
    final ch = accounts.channel(
      'lobby:online',
      opts: const RealtimeChannelConfig(private: true),
    );
    _lobbyChannel = ch;
    ch.onPresenceSync((_) => _rebuildOnlinePeers());
    ch.onPresenceJoin((_) => _rebuildOnlinePeers());
    ch.onPresenceLeave((_) => _rebuildOnlinePeers());
    ch.subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        unawaited(_trackPresence());
      }
    });
  }

  Future<void> setPresenceStatus(String status, {String? poolKey}) async {
    _presenceStatus = status;
    _presencePoolKey = poolKey;
    if (_started) {
      await _trackPresence();
    }
  }

  Future<void> _trackPresence() async {
    final ch = _lobbyChannel;
    final user = DemoBackend.instance.currentUser;
    if (ch == null || user == null || myPlayerId == null) return;
    try {
      await ch.track({
        'player': myPlayerId,
        'username': user.username,
        'avatarAsset': user.avatarAsset,
        'league': user.league,
        'status': _presenceStatus,
        'poolKey': _presencePoolKey ?? '',
        'allowRandomInvites': allowRandomInvites,
        'favoriteShowIds': user.favoriteShowIds,
      });
    } catch (_) {}
  }

  void _rebuildOnlinePeers() {
    final ch = _lobbyChannel;
    if (ch == null) return;
    final seen = <String, OnlinePeer>{};
    for (final state in ch.presenceState()) {
      for (final p in state.presences) {
        final m = p.payload;
        final pid = (m['player'] ?? '').toString();
        if (pid.isEmpty || pid == myPlayerId) continue;
        seen[pid] = OnlinePeer(
          playerId: pid,
          username: (m['username'] ?? 'Oyuncu').toString(),
          avatarAsset: (m['avatarAsset'] ?? 'assets/images/avatars/av_01.png')
              .toString(),
          league: (m['league'] ?? 'Başrol').toString(),
          status: (m['status'] ?? 'idle').toString(),
          allowRandomInvites: m['allowRandomInvites'] != false,
          favoriteShowIds: ((m['favoriteShowIds'] as List?) ?? const [])
              .map((e) => e.toString())
              .toList(),
          poolKey: (m['poolKey'] ?? '').toString(),
        );
      }
    }
    _onlinePeers
      ..clear()
      ..addAll(seen.values);
    notifyListeners();
  }

  /// Returns online players who are NOT currently in a match (`idle`),
  /// prioritizing players who favorited the requested show/category.
  List<OnlinePeer> idleCandidates({String? poolKey}) {
    final list = _onlinePeers
        .where((p) => p.status == 'idle' && p.allowRandomInvites)
        .toList();
    if (poolKey != null && poolKey.isNotEmpty) {
      list.sort((a, b) {
        final af = a.favoriteShowIds.contains(poolKey) ? 0 : 1;
        final bf = b.favoriteShowIds.contains(poolKey) ? 0 : 1;
        return af.compareTo(bf);
      });
    }
    return list;
  }

  bool isOnline(String playerId) =>
      _onlinePeers.any((p) => p.playerId == playerId);

  Future<PlayerProfileData> fetchProfile(String targetPlayerId) async {
    final raw = await accounts.rpc(
      'quiz_profile_get',
      params: {'p_target': targetPlayerId},
    );
    return PlayerProfileData.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  Future<List<PlayerProfileData>> searchPlayers(
    String query, {
    int limit = 30,
  }) async {
    final raw = await accounts.rpc(
      'quiz_players_search',
      params: {'p_query': query, 'p_limit': limit},
    );
    if (raw is! List) return const [];
    return raw
        .map((e) => PlayerProfileData.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<Map<String, dynamic>> toggleFollow(
    String targetPlayerId,
    bool follow,
  ) async {
    final raw = await accounts.rpc(
      'quiz_follow_toggle',
      params: {'p_target': targetPlayerId, 'p_follow': follow},
    );
    socialTick.value++;
    return Map<String, dynamic>.from(raw as Map);
  }

  Future<List<DirectThreadSummary>> fetchInbox() async {
    final raw = await accounts.rpc('quiz_direct_inbox');
    if (raw is! List) return const [];
    return raw
        .map((e) => DirectThreadSummary.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<DirectThreadDetail> fetchMessages(String threadId) async {
    final raw = await accounts.rpc(
      'quiz_direct_messages',
      params: {'p_thread_id': threadId, 'p_limit': 100},
    );
    return DirectThreadDetail.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  Future<Map<String, dynamic>> sendDirectMessage(
    String targetPlayerId,
    String body,
  ) async {
    final raw = await accounts.rpc(
      'quiz_direct_send',
      params: {'p_target': targetPlayerId, 'p_body': body},
    );
    socialTick.value++;
    return Map<String, dynamic>.from(raw as Map);
  }

  Future<Map<String, dynamic>> respondToRequest(
    String threadId,
    bool accept,
  ) async {
    final raw = await accounts.rpc(
      'quiz_direct_respond',
      params: {'p_thread_id': threadId, 'p_accept': accept},
    );
    socialTick.value++;
    return Map<String, dynamic>.from(raw as Map);
  }

  Future<void> sendMatchInvite({
    required String targetPlayerId,
    required String roomCode,
    required String poolKey,
    required String title,
  }) async {
    await accounts.rpc(
      'quiz_match_invite_send',
      params: {
        'p_target': targetPlayerId,
        'p_room_code': roomCode,
        'p_pool_key': poolKey,
        'p_title': title,
      },
    );
  }

  Future<void> respondToMatchInvite(String inviteId, bool accept) async {
    dismissIncomingInvite();
    await accounts.rpc(
      'quiz_match_invite_respond',
      params: {'p_invite_id': inviteId, 'p_accept': accept},
    );
  }

  final _privateRoomMessages = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get privateRoomMessages => _privateRoomMessages.stream;

  final _blockedPlayers = StreamController<String>.broadcast();
  Stream<String> get blockedPlayers => _blockedPlayers.stream;

  Future<void> moderatePlayer(String targetPlayerId, {String? evidence}) async {
    await accounts.rpc(
      'quiz_moderate',
      params: {'other': targetPlayerId, 'evidence': evidence},
    );
    if (evidence == null) _blockedPlayers.add(targetPlayerId);
    socialTick.value++;
  }
}
