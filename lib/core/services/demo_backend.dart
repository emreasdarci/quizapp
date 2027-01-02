import 'dart:async';
import 'ota_content_service.dart';
import 'play_mode.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'message_moderation_service.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/services.dart';

class DemoAvatar {
  const DemoAvatar({
    required this.id,
    required this.name,
    required this.show,
    required this.group,
    required this.assetPath,
  });

  final String id;
  final String name;
  final String show;
  final String group; // "turkish" | "foreign" | "cartoon_anime"
  final String assetPath;
}

class DemoUser {
  static const List<String> defaultFavoriteShowIds = [];

  DemoUser({
    required this.uid,
    required this.username,
    required this.email,
    this.avatarAsset = 'assets/images/avatars/av_002.jpg',
    this.needsProfileSetup = false,
    this.language = 'tr',
    this.coins = 50,
    this.points = 0,
    this.totalAnswered = 0,
    this.totalCorrect = 0,
    this.isBanned = false,
    this.rankPoints = 0,
    this.league = 'Figüran',
    this.dailyAdCount = 0,
    this.lastAdDate = '',
    this.isPartnerOrganizer = false,
    this.partnerName,
    List<String>? favoriteShowIds,
  }) : favoriteShowIds = List<String>.from(
         favoriteShowIds ?? defaultFavoriteShowIds,
       );

  final String uid;
  String username;
  bool needsProfileSetup;
  final String email;
  String avatarAsset;
  String language;
  int coins;
  int points;
  int totalAnswered;
  int totalCorrect;
  bool isBanned;
  int rankPoints;
  String league;
  int dailyAdCount;
  String lastAdDate; // yyyy-MM-dd
  bool isPartnerOrganizer;
  String? partnerName;
  List<String> favoriteShowIds;
}

/// Cloud Functions v2 HttpsError benzeri hata (code: failed-precondition, resource-exhausted...).
class DemoFunctionsException implements Exception {
  const DemoFunctionsException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => message;
}

class DemoJokerResult {
  const DemoJokerResult({
    required this.jokerType,
    required this.cost,
    required this.remainingCoins,
    this.eliminatedIndices,
    this.percentages,
  });
  final String jokerType;
  final int cost;
  final int remainingCoins;

  /// Yalnizca fifty_fifty: 2 YANLIS sik indeksi (correctIndex ASLA donmez).
  final List<int>? eliminatedIndices;

  /// Yalnizca audience_hint: toplami 100 olan 4 yuzde.
  final List<int>? percentages;
}

class DemoRoomPlayer {
  DemoRoomPlayer({
    required this.uid,
    required this.username,
    this.isReady = false,
    this.isOnline = true,
  });
  final String uid;
  final String username;
  bool isReady;
  bool isOnline;
}

class DemoCustomRoom {
  DemoCustomRoom({
    required this.roomId,
    required this.roomCode,
    required this.mode,
    required this.categoryKey,
    required this.showId,
    required this.questionCount,
    required this.jokersEnabled,
    required this.hostUid,
  });
  final String roomId;
  final String roomCode;
  final String mode; // '1v1_duel' | 'party_room'
  final String? categoryKey;
  final String? showId;
  final int questionCount;
  final bool jokersEnabled;
  final String hostUid;
  String status = 'waiting'; // 'waiting' | 'playing'
  final List<DemoRoomPlayer> players = [];
  int get maxPlayers => mode == '1v1_duel' ? 2 : 12;
  bool get allReady =>
      players.length >= 2 && players.every((p) => p.isReady || !p.isOnline);
}

class DemoLeaderboardEntry {
  const DemoLeaderboardEntry({
    required this.uid,
    required this.username,
    required this.rankPoints,
    required this.league,
    required this.isMe,
  });
  final String uid;
  final String username;
  final int rankPoints;
  final String league;
  final bool isMe;
}

class DemoMatchResult {
  const DemoMatchResult({
    required this.roomId,
    required this.placement,
    required this.totalPlayers,
    required this.score,
    required this.rpDelta,
    required this.coinsEarned,
    required this.newRankPoints,
    required this.previousLeague,
    required this.newLeague,
    required this.winnerName,
  });
  final String roomId;
  final int placement;
  final int totalPlayers;
  final int score;
  final int rpDelta;
  final int coinsEarned;
  final int newRankPoints;
  final String previousLeague;
  final String newLeague;
  final String winnerName;
  bool get promoted => previousLeague != newLeague;
}

class DemoCategory {
  const DemoCategory({
    required this.id,
    required this.kind,
    required this.nameTr,
    required this.nameEn,
    required this.icon,
    required this.coverAsset,
  });

  final String id;
  final String kind; // "collection" | "genre"
  final String nameTr;
  final String nameEn;
  final String icon;
  final String coverAsset;
}

class DemoShow {
  const DemoShow({
    required this.id,
    required this.type,
    required this.categoryId,
    required this.collections,
    required this.genres,
    required this.allCategoryKeys,
    required this.titleTr,
    required this.titleEn,
    required this.year,
    required this.coverAsset,
    this.imdbRank,
  });

  final String id;
  final String type;
  final String categoryId;
  final List<String> collections;
  final List<String> genres;
  final List<String> allCategoryKeys;
  final String titleTr;
  final String titleEn;
  final String year;
  final String coverAsset;
  final int? imdbRank;
}

class DemoQuestion {
  const DemoQuestion({
    required this.id,
    required this.categoryId,
    required this.showId,
    required this.allCategoryKeys,
    required this.textTr,
    required this.textEn,
    required this.optionsTr,
    required this.optionsEn,
    required this.explanationTr,
    required this.explanationEn,
    this.imageAsset,
    this.audioAsset,
    this.questionType = 'classic',
  });

  final String id;
  final String categoryId;
  final String showId;
  final List<String> allCategoryKeys;
  final String textTr;
  final String textEn;
  final List<String> optionsTr;
  final List<String> optionsEn;
  final String explanationTr;
  final String explanationEn;
  final String? imageAsset;
  final String? audioAsset;
  final String questionType; // 'visual_clue' | 'quote' | 'classic'
}

class DemoAuditLog {
  const DemoAuditLog({
    required this.id,
    required this.uid,
    required this.action,
    required this.platform,
    required this.timestamp,
  });

  final String id;
  final String uid;
  final String action;
  final String platform;
  final DateTime timestamp;
}

class DemoChatMessage {
  const DemoChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.displayText,
    required this.isFlagged,
    required this.createdAt,
  });

  final String id;
  final String senderId;
  final String senderName;
  final String displayText;
  final bool isFlagged;
  final DateTime createdAt;
}

class DemoPlayer {
  DemoPlayer({
    required this.uid,
    required this.username,
    this.score = 0,
    this.streak = 0,
    this.isOnline = true,
  });

  final String uid;
  final String username;
  int score;
  int streak;
  bool isOnline;
}

class DemoSocialEvent {
  DemoSocialEvent({
    required this.id,
    required this.title,
    required this.eventType,
    required this.scheduledAtLabel,
    required this.startsAt,
    required this.endsAt,
    required this.inviteCode,
    required this.hostName,
    required this.customQuestions,
    this.poolType,
    this.poolKey,
    this.poolTitle,
    this.usesCustomQuestions = true,
    this.hostIsPartner = false,
    this.participantsCount = 1,
  });

  final String id;
  final String title;
  final String eventType;
  final String scheduledAtLabel;
  final DateTime startsAt;
  final DateTime endsAt;
  final String inviteCode;
  final String hostName;
  final List<DemoQuestion> customQuestions;
  final String? poolType; // 'category' | 'show'
  final String? poolKey;
  final String? poolTitle;
  final bool usesCustomQuestions;
  final bool hostIsPartner;
  int participantsCount;

  /// Etkinlik bitiminden 5 gun sonra otomatik kapatilip silinir.
  DateTime get deleteAfter => endsAt.add(const Duration(days: 5));

  bool get upcoming => DateTime.now().isBefore(startsAt);
  bool get isEntryClosed => !DateTime.now().isBefore(endsAt);

  bool get isReadyForDeletion => DateTime.now().isAfter(deleteAfter);

  int get daysLeftUntilDeletion {
    final diff = deleteAfter.difference(DateTime.now());
    if (diff.isNegative) return 0;
    return diff.inDays + 1;
  }
}

/// Sunucu tarafi Cloud Functions v2 + Firestore + RTDB akisini yerel web onizlemesi icin simule eder.
class DemoBackend {
  DemoBackend._();
  static final DemoBackend instance = DemoBackend._();

  DemoUser? currentUser;
  String language = 'tr';

  final List<DemoAuditLog> auditLogs = [];
  final List<Map<String, dynamic>> reports = [];
  final Set<String> mutedUids = {};

  /// Kullanicinin dogru bildigi sorular (bir daha gosterilmez!)
  final Set<String> solvedQuestionIds = {};

  /// Kullanicilarin olusturdugu ozel sosyal etkinlikler (sirket, lise bulusmasi vb.)
  final List<DemoSocialEvent> events = [];

  List<DemoCategory> categories = [];
  List<DemoShow> shows = [];
  List<DemoQuestion> questions = [];
  List<DemoAvatar> avatars = [];
  final Map<String, int> _questionSecrets = {};
  final Map<String, List<DemoQuestion>> _questionsByShow = {};
  final Map<String, List<DemoQuestion>> _questionsByCategory = {};

  void updateUserAvatar(String assetPath) {
    if (currentUser != null) {
      currentUser!.avatarAsset = assetPath;
      saveLocal();
    }
  }

  List<String> _normalizeFavoriteShowIds(List<String> showIds) {
    final validShowIds = shows.map((s) => s.id).toSet();
    final normalized = <String>[];
    final seen = <String>{};
    for (final rawId in showIds) {
      final id = rawId.trim();
      if (id.isEmpty || seen.contains(id)) continue;
      if (validShowIds.isNotEmpty && !validShowIds.contains(id)) continue;
      seen.add(id);
      normalized.add(id);
      if (normalized.length == 4) break;
    }
    return normalized;
  }

  void completeProfile({
    required String username,
    required String avatar,
    required List<String> favorites,
  }) {
    final user = currentUser!;
    user.username = username.trim();
    user.avatarAsset = avatar;
    user.favoriteShowIds = _normalizeFavoriteShowIds(favorites);
    user.needsProfileSetup = false;
    saveLocal();
  }

  void updateFavoriteShows(List<String> showIds) {
    if (currentUser == null) return;
    currentUser!.favoriteShowIds = _normalizeFavoriteShowIds(showIds);
    saveLocal();
  }

  List<DemoShow> get favoriteShows {
    if (shows.isEmpty) return const [];
    final showById = {for (final s in shows) s.id: s};

    List<DemoShow> resolveIds(List<String> ids) {
      final result = <DemoShow>[];
      final seen = <String>{};
      for (final id in ids) {
        if (seen.contains(id)) continue;
        final show = showById[id];
        if (show == null) continue;
        seen.add(id);
        result.add(show);
        if (result.length == 4) break;
      }
      return result;
    }

    final userIds = currentUser?.favoriteShowIds ?? const <String>[];
    if (userIds.isEmpty) return const [];
    return resolveIds(userIds);
  }

  static String eventKey(String uid) => 'local.events.$uid';
  final _owned = <String>{};
  void _dropOwned() {
    for (final ev in events.where((e) => _owned.contains(e.id))) {
      for (final q in ev.customQuestions) {
        _questionSecrets.remove(q.id);
      }
    }
    events.removeWhere((e) => _owned.contains(e.id));
    _owned.clear();
  }

  static const int customQuestionMinRp = 2000; // Yıldız ligi ve üzeri
  static const int maxEventQuestions = 50;

  bool get canAuthorCustomEventQuestions {
    final u = currentUser;
    if (u == null) return false;
    return u.isPartnerOrganizer || u.rankPoints >= customQuestionMinRp;
  }

  void updatePartnerStatus({required bool isPartner, String? partnerName}) {
    final u = currentUser;
    if (u == null) return;
    u.isPartnerOrganizer = isPartner;
    u.partnerName = (partnerName != null && partnerName.trim().isNotEmpty)
        ? partnerName.trim()
        : null;
    saveLocal();
  }

  Future<bool> saveEvents() async {
    final user = currentUser;
    if (user == null) return false;
    final data = jsonEncode([
      for (final ev in events.where((e) => _owned.contains(e.id)))
        {
          'title': ev.title,
          'type': ev.eventType,
          'start': ev.startsAt.millisecondsSinceEpoch,
          'code': ev.inviteCode,
          'minutes': ev.endsAt.difference(ev.startsAt).inMinutes,
          'poolType': ev.poolType,
          'poolKey': ev.poolKey,
          'poolTitle': ev.poolTitle,
          'usesCustomQuestions': ev.usesCustomQuestions,
          'hostIsPartner': ev.hostIsPartner,
          'questions': [
            for (final q in ev.customQuestions)
              [q.textTr, q.optionsTr, _questionSecrets[q.id]],
          ],
        },
    ]);
    final prefs = await SharedPreferences.getInstance();
    if (user != currentUser) return false;
    return prefs.setString(eventKey(user.uid), data);
  }

  Future<void> restoreEvents() async {
    final user = currentUser;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (user != currentUser || _owned.isNotEmpty) return;
    final rows =
        jsonDecode(prefs.getString(eventKey(user.uid)) ?? '[]') as List;
    for (final row in rows.reversed) {
      final start = DateTime.fromMillisecondsSinceEpoch(row['start']);
      final savedQs = (row['questions'] as List?) ?? const [];
      createCustomEvent(
        title: row['title'],
        eventType: row['type'],
        startsAt: start,
        scheduledAtLabel: start.toString().substring(0, 16),
        savedCode: row['code'],
        durationMinutes: row['minutes'],
        poolType: row['poolType'] as String?,
        poolKey: row['poolKey'] as String?,
        poolTitle: row['poolTitle'] as String?,
        usesCustomQuestions: row['usesCustomQuestions'] != false,
        enforcePermission: false,
        draftQuestions: [
          for (final q in savedQs)
            (
              text: q[0] as String,
              options: List<String>.from(q[1]),
              correctIndex: q[2] as int,
            ),
        ],
      );
    }
    purgeExpiredEvents();
    if (rows.length != _owned.length) await saveEvents();
  }

  void _seedDefaultEvents() {
    if (events.isNotEmpty) return;

    final companyQs = <DemoQuestion>[
      const DemoQuestion(
        id: 'ev_sirket_q1',
        categoryId: 'event',
        showId: 'ev_sirket',
        allCategoryKeys: ['event'],
        textTr:
            'Ofis kültürünü en iyi yansıtan "The Office (ABD)" dizisindeki kağıt şirketinin adı nedir?',
        textEn: 'What is the name of the paper company in "The Office (US)"?',
        optionsTr: [
          'Dunder Mifflin',
          'Wernham Hogg',
          'Sterling Cooper',
          'Pied Piper',
        ],
        optionsEn: [
          'Dunder Mifflin',
          'Wernham Hogg',
          'Sterling Cooper',
          'Pied Piper',
        ],
        explanationTr:
            'Scranton şubesinin bağlı olduğu efsane kağıt şirketi Dunder Mifflin\'dir.',
        explanationEn: 'The iconic paper company is Dunder Mifflin.',
      ),
      const DemoQuestion(
        id: 'ev_sirket_q2',
        categoryId: 'event',
        showId: 'ev_sirket',
        allCategoryKeys: ['event'],
        textTr:
            '💬 Replik: G.O.R.A. filminde Arif\'in saydığı 4. absürt element nedir?',
        textEn:
            '💬 Quote: What is the 4th absurd element Arif lists in G.O.R.A.?',
        optionsTr: ['Tahta', 'Plastik', 'Rüzgâr', 'Cam'],
        optionsEn: ['Wood (Tahta)', 'Plastic', 'Wind', 'Glass'],
        explanationTr: 'Ateş, su, toprak, tahta!',
        explanationEn: 'Fire, water, earth, wood!',
        questionType: 'quote',
      ),
    ];
    _questionSecrets['ev_sirket_q1'] = 0;
    _questionSecrets['ev_sirket_q2'] = 0;

    final reunionQs = <DemoQuestion>[
      const DemoQuestion(
        id: 'ev_lise_q1',
        categoryId: 'event',
        showId: 'ev_lise',
        allCategoryKeys: ['event'],
        textTr:
            '💬 Replik: "Okul sadece dört yanı duvarlarla çevrili yer değildir!" sözü Hababam Sınıfı\'nda kime aittir?',
        textEn:
            '💬 Quote: Who delivers the famous school speech in Hababam Sınıfı?',
        optionsTr: ['Mahmut Hoca', 'Badi Ekrem', 'İnek Şaban', 'Güdük Necmi'],
        optionsEn: ['Mahmut Hoca', 'Badi Ekrem', 'İnek Şaban', 'Güdük Necmi'],
        explanationTr:
            'Münir Özkul\'un canlandırdığı Mahmut Hoca\'nın unutulmaz repliğidir.',
        explanationEn: 'It is Mahmut Hoca\'s unforgettable speech.',
        questionType: 'quote',
      ),
      const DemoQuestion(
        id: 'ev_lise_q2',
        categoryId: 'event',
        showId: 'ev_lise',
        allCategoryKeys: ['event'],
        textTr:
            '90\'lar çocuklarının sabah çizgi filmi Şirinler\'in yaratıcısı kimdir?',
        textEn: 'Who created the classic childhood cartoon The Smurfs?',
        optionsTr: ['Peyo', 'Morris', 'Jim Davis', 'Hanna-Barbera'],
        optionsEn: ['Peyo', 'Morris', 'Jim Davis', 'Hanna-Barbera'],
        explanationTr:
            'Şirinler, Belçikalı çizer Peyo tarafından yaratılmıştır.',
        explanationEn: 'The Smurfs were created by Belgian comics artist Peyo.',
      ),
    ];
    _questionSecrets['ev_lise_q1'] = 0;
    _questionSecrets['ev_lise_q2'] = 0;

    final now = DateTime.now();
    events.addAll([
      DemoSocialEvent(
        id: 'ev_sirket',
        title: 'Cuma Akşamı Şirket Quiz Gecesi',
        eventType: 'Şirket Etkinliği',
        scheduledAtLabel: 'Şimdi Aktif • +2 Saat',
        startsAt: now.subtract(const Duration(minutes: 10)),
        endsAt: now.add(const Duration(hours: 2)),
        inviteCode: 'SIRKET26',
        hostName: 'İK & Ekip Kültürü',
        customQuestions: companyQs,
        participantsCount: 24,
      ),
      DemoSocialEvent(
        id: 'ev_lise',
        title: '2014 Lise Buluşması • Nostalji Gecesi',
        eventType: 'Lise Buluşması',
        scheduledAtLabel: 'Yarın • 21:00',
        startsAt: now.add(const Duration(hours: 18)),
        endsAt: now.add(const Duration(hours: 20)),
        inviteCode: 'LISE14',
        hostName: '12-A Mezunları',
        customQuestions: reunionQs,
        participantsCount: 18,
      ),
      DemoSocialEvent(
        id: 'ev_expired_demo',
        title: 'Geçen Haftaki Mezuniyet Quiz\'i',
        eventType: 'Lise Buluşması',
        scheduledAtLabel: '2 gün önce sona erdi',
        startsAt: now.subtract(const Duration(days: 2, hours: 2)),
        endsAt: now.subtract(const Duration(days: 2)),
        inviteCode: 'ESKI26',
        hostName: '2018 Mezunları',
        customQuestions: reunionQs,
        participantsCount: 31,
      ),
    ]);
    purgeExpiredEvents();
  }

  /// Bitisinden 5 gun gecmis etkinlikleri ve cevap anahtarlarini otomatik siler.
  void purgeExpiredEvents() {
    final toRemove = events.where((e) => e.isReadyForDeletion).toList();
    for (final ev in toRemove) {
      for (final q in ev.customQuestions) {
        _questionSecrets.remove(q.id);
      }
      events.remove(ev);
      _owned.remove(ev.id);
    }
  }

  DemoSocialEvent? findEventByCode(String code) {
    purgeExpiredEvents();
    final norm = code.trim().toUpperCase();
    for (final e in events) {
      if (e.inviteCode.toUpperCase() == norm) return e;
    }
    return null;
  }

  DemoSocialEvent? findEventById(String id) {
    purgeExpiredEvents();
    for (final e in events) {
      if (e.id == id) return e;
    }
    return null;
  }

  DemoSocialEvent createCustomEvent({
    required String title,
    required String eventType,
    required String scheduledAtLabel,
    int durationMinutes = 60,
    DateTime? startsAt,
    String? savedCode,
    String? poolType,
    String? poolKey,
    String? poolTitle,
    bool usesCustomQuestions = true,
    int readyQuestionCount = 10,
    bool enforcePermission = true,
    required List<({String text, List<String> options, int correctIndex})>
    draftQuestions,
  }) {
    purgeExpiredEvents();
    final now = DateTime.now();
    final start = startsAt ?? now;
    if (currentUser == null || title.trim().isEmpty || durationMinutes < 1) {
      throw const DemoFunctionsException(
        'invalid-argument',
        'Etkinlik bilgileri geçersiz.',
      );
    }
    if (usesCustomQuestions) {
      if (enforcePermission && !canAuthorCustomEventQuestions) {
        throw const DemoFunctionsException(
          'permission-denied',
          'Özel soru üretebilmek için Anlaşmalı Kurum onayı veya Yıldız ligi (2000+ RP) gerekir.',
        );
      }
      if (draftQuestions.isEmpty ||
          draftQuestions.length > maxEventQuestions ||
          draftQuestions.any(
            (d) =>
                d.text.trim().isEmpty ||
                d.correctIndex < 0 ||
                d.correctIndex > 3 ||
                d.options.length != 4 ||
                d.options.any((o) => o.trim().isEmpty) ||
                d.options.map((o) => o.trim().toLowerCase()).toSet().length !=
                    4,
          )) {
        throw const DemoFunctionsException(
          'invalid-argument',
          'Etkinlik soruları geçersiz.',
        );
      }
    } else if (poolKey == null || poolKey.trim().isEmpty) {
      throw const DemoFunctionsException(
        'invalid-argument',
        'Hazır soru havuzu için bir yapım veya kategori seçin.',
      );
    }
    String code;
    do {
      code = _newRoomCode();
    } while (events.any((ev) => ev.inviteCode == code));
    if (savedCode != null && !events.any((ev) => ev.inviteCode == savedCode)) {
      code = savedCode;
    }
    final id = 'ev_${now.microsecondsSinceEpoch}_$code';
    final built = <DemoQuestion>[];
    final cleanPoolKey = poolKey?.trim();
    final catKeys = [
      if (cleanPoolKey != null && cleanPoolKey.isNotEmpty) cleanPoolKey,
      'event',
    ];

    if (usesCustomQuestions) {
      for (var i = 0; i < draftQuestions.length; i++) {
        final d = draftQuestions[i];
        final qId = '${id}_q$i';
        built.add(
          DemoQuestion(
            id: qId,
            categoryId: cleanPoolKey ?? 'event',
            showId: id,
            allCategoryKeys: List.unmodifiable(catKeys),
            textTr: d.text,
            textEn: d.text,
            optionsTr: List.unmodifiable(d.options),
            optionsEn: List.unmodifiable(d.options),
            explanationTr:
                'Etkinlik organizatörü tarafından belirlenen cevap anahtarı.',
            explanationEn: 'Answer key defined by the event organizer.',
          ),
        );
        _questionSecrets[qId] = d.correctIndex;
      }
    } else {
      final roomKey = poolType == 'show'
          ? 'ROOM-$cleanPoolKey'
          : 'CAT_$cleanPoolKey';
      final pulled = questionsForRoom(
        roomKey,
        limit: readyQuestionCount.clamp(1, maxEventQuestions),
      );
      if (pulled.isEmpty) {
        throw const DemoFunctionsException(
          'failed-precondition',
          'Seçili yapım/kategori için yeterli soru bulunamadı.',
        );
      }
      for (var i = 0; i < pulled.length; i++) {
        final src = pulled[i];
        final qId = '${id}_q$i';
        built.add(
          DemoQuestion(
            id: qId,
            categoryId: cleanPoolKey ?? src.categoryId,
            showId: id,
            allCategoryKeys: List.unmodifiable(catKeys),
            textTr: src.textTr,
            textEn: src.textEn,
            optionsTr: List.unmodifiable(src.optionsTr),
            optionsEn: List.unmodifiable(src.optionsEn),
            explanationTr: src.explanationTr,
            explanationEn: src.explanationEn,
            imageAsset: src.imageAsset,
            audioAsset: src.audioAsset,
            questionType: src.questionType,
          ),
        );
        _questionSecrets[qId] = getRevealCorrectIndex(src.id);
      }
    }

    final ev = DemoSocialEvent(
      id: id,
      title: title,
      eventType: eventType,
      scheduledAtLabel: scheduledAtLabel,
      startsAt: start,
      endsAt: start.add(Duration(minutes: durationMinutes)),
      inviteCode: code,
      hostName:
          (currentUser?.isPartnerOrganizer == true &&
              currentUser?.partnerName != null)
          ? currentUser!.partnerName!
          : (currentUser?.username ?? 'Organizatör'),
      customQuestions: built,
      poolType: poolType,
      poolKey: cleanPoolKey,
      poolTitle: poolTitle,
      usesCustomQuestions: usesCustomQuestions,
      hostIsPartner: currentUser?.isPartnerOrganizer == true,
      participantsCount: 1,
    );
    _owned.add(ev.id);
    events.insert(0, ev);
    return ev;
  }

  Set<String> bundledAssets = <String>{};
  int packVersion = 1;

  Future<void> loadPack() async {
    bundledAssets = (await AssetManifest.loadFromAssetBundle(
      rootBundle,
    )).listAssets().toSet();
    final bundledRaw = await rootBundle.loadString('assets/data/quiz_pack.json');
    final bundledData = jsonDecode(bundledRaw) as Map<String, dynamic>;
    final bundledVer = (bundledData['packVersion'] as num?)?.toInt() ?? 1;

    final cached = await OtaContentService.instance.loadNewerCachedPack(
      bundledVersion: bundledVer,
    );
    if (cached != null) {
      final applied = await applyPackJsonString(
        cached.rawJson,
        packVersion: cached.version,
      );
      if (!applied) {
        _applyDecodedPack(bundledData, packVersion: bundledVer);
        OtaContentService.instance.activeVersion = bundledVer;
      }
    } else {
      _applyDecodedPack(bundledData, packVersion: bundledVer);
      OtaContentService.instance.activeVersion = bundledVer;
    }

    final avRaw = await rootBundle.loadString('assets/data/avatars.json');
    final avList = jsonDecode(avRaw) as List<dynamic>;
    avatars = avList.map((a) {
      final m = a as Map<String, dynamic>;
      return DemoAvatar(
        id: m['id'] as String,
        name: m['name'] as String,
        show: m['show'] as String,
        group: m['group'] as String,
        assetPath: m['assetPath'] as String,
      );
    }).toList();

    events.clear();
    _owned.clear();
    if (networkPreview) _seedDefaultEvents();
  }

  Future<bool> applyPackJsonString(String raw, {int? packVersion}) async {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return false;
      final cats = decoded['categories'];
      final sh = decoded['shows'];
      final qs = decoded['questions'];
      final secs = decoded['question_secrets'];
      if (cats is! List ||
          sh is! List ||
          qs is! List ||
          secs is! List ||
          cats.isEmpty ||
          sh.isEmpty ||
          qs.isEmpty ||
          secs.isEmpty) {
        return false;
      }
      final ver =
          packVersion ?? (decoded['packVersion'] as num?)?.toInt() ?? this.packVersion;
      _applyDecodedPack(decoded, packVersion: ver);
      return true;
    } catch (_) {
      return false;
    }
  }

  void _applyDecodedPack(
    Map<String, dynamic> data, {
    required int packVersion,
  }) {
    final assets = bundledAssets;
    final nextCategories = (data['categories'] as List<dynamic>).map((c) {
      final m = c as Map<String, dynamic>;
      final name = m['name'] as Map<String, dynamic>;
      return DemoCategory(
        id: m['id'] as String,
        kind: (m['kind'] as String?) ?? 'collection',
        nameTr: name['tr'] as String,
        nameEn: name['en'] as String,
        icon: (m['icon'] as String?) ?? '🎬',
        coverAsset:
            (m['coverAsset'] as String?) ??
            'assets/images/covers/cat_imdb_movies.jpg',
      );
    }).toList();

    final nextShows = (data['shows'] as List<dynamic>).map((s) {
      final m = s as Map<String, dynamic>;
      final title = m['title'] as Map<String, dynamic>;
      final collections =
          ((m['collections'] as List<dynamic>?) ?? [m['categoryId']])
              .map((e) => e.toString())
              .toList();
      final genres = ((m['genres'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList();
      final allKeys =
          ((m['allCategoryKeys'] as List<dynamic>?) ??
                  [...collections, ...genres])
              .map((e) => e.toString())
              .toList();
      return DemoShow(
        id: m['id'] as String,
        type: (m['type'] as String?) ?? 'series',
        categoryId: m['categoryId'] as String,
        collections: collections,
        genres: genres,
        allCategoryKeys: allKeys,
        titleTr: title['tr'] as String,
        titleEn: title['en'] as String,
        year: (m['year'] as String?) ?? '',
        coverAsset:
            (m['coverAsset'] as String?) ??
            'assets/images/covers/movie_001.jpg',
        imdbRank: (m['imdbRank'] as num?)?.toInt(),
      );
    }).toList();

    final nextQuestions = (data['questions'] as List<dynamic>).map((q) {
      final m = q as Map<String, dynamic>;
      final text = m['text'] as Map<String, dynamic>;
      final exp = (m['explanation'] as Map<String, dynamic>?) ?? const {};
      final opts = m['options'] as List<dynamic>;
      final allKeys =
          ((m['allCategoryKeys'] as List<dynamic>?) ?? [m['categoryId']])
              .map((e) => e.toString())
              .toList();
      final rawImageAsset = (m['imageAsset'] as String?)?.trim();
      final imageAsset = (rawImageAsset != null && rawImageAsset.isNotEmpty)
          ? rawImageAsset
          : null;
      final rawType = (m['questionType'] as String?)?.trim();
      final textTr = text['tr'] as String;
      final textEn = text['en'] as String;
      final String questionType;
      final requested = m['audioAsset'] as String?;
      final local = "assets/audio/questions/${m['id']}.wav";
      final audio = assets.contains(requested)
          ? requested
          : assets.contains(local)
          ? local
          : null;
      if (rawType == 'audio_clue') {
        questionType = 'audio_clue';
      } else if (rawType == 'visual_clue' ||
          rawType == 'quote' ||
          rawType == 'classic') {
        questionType = rawType!;
      } else if (imageAsset != null) {
        questionType = 'visual_clue';
      } else if (textTr.trimLeft().startsWith('💬') ||
          textEn.trimLeft().startsWith('💬')) {
        questionType = 'quote';
      } else {
        questionType = 'classic';
      }
      return DemoQuestion(
        id: m['id'] as String,
        categoryId: m['categoryId'] as String,
        showId: m['showId'] as String,
        allCategoryKeys: allKeys,
        textTr: textTr,
        textEn: textEn,
        optionsTr: opts
            .map((o) => (o as Map<String, dynamic>)['tr'] as String)
            .toList(),
        optionsEn: opts
            .map((o) => (o as Map<String, dynamic>)['en'] as String)
            .toList(),
        explanationTr: (exp['tr'] as String?) ?? '',
        explanationEn: (exp['en'] as String?) ?? '',
        imageAsset: imageAsset,
        audioAsset: audio,
        questionType: questionType,
      );
    }).toList();

    final preservedEventSecrets = <String, int>{};
    for (final ev in events) {
      for (final q in ev.customQuestions) {
        final idx = _questionSecrets[q.id];
        if (idx != null) preservedEventSecrets[q.id] = idx;
      }
    }

    final nextSecrets = <String, int>{...preservedEventSecrets};
    for (final sec in (data['question_secrets'] as List<dynamic>)) {
      final m = sec as Map<String, dynamic>;
      nextSecrets[m['questionId'] as String] = (m['correctIndex'] as num)
          .toInt();
    }

    categories = nextCategories;
    shows = nextShows;
    questions = nextQuestions;
    this.packVersion = packVersion;

    _questionsByShow.clear();
    _questionsByCategory.clear();
    for (final q in questions) {
      (_questionsByShow[q.showId.toLowerCase()] ??= []).add(q);
      for (final key in q.allCategoryKeys) {
        (_questionsByCategory[key.toLowerCase()] ??= []).add(q);
      }
    }

    _questionSecrets
      ..clear()
      ..addAll(nextSecrets);
  }

  int questionCountForShow(String showId) =>
      _questionsByShow[showId.toLowerCase()]?.length ?? 0;

  int solvedCountForShow(String showId) {
    final list = _questionsByShow[showId.toLowerCase()];
    if (list == null) return 0;
    var count = 0;
    for (final q in list) {
      if (solvedQuestionIds.contains(q.id)) count++;
    }
    return count;
  }

  bool hasVisualCluesForShow(String showId) {
    final list = _questionsByShow[showId.toLowerCase()];
    if (list == null) return false;
    return list.any(
      (q) => q.questionType == 'visual_clue' || q.imageAsset != null,
    );
  }

  int visualClueCountForShow(String showId) {
    final list = _questionsByShow[showId.toLowerCase()];
    if (list == null) return 0;
    var count = 0;
    for (final q in list) {
      if (q.questionType == 'visual_clue' || q.imageAsset != null) count++;
    }
    return count;
  }

  void resetProgressForRoom(String roomId) {
    final lower = roomId.toLowerCase();
    if (lower.startsWith('cat_')) {
      final catKey = lower.substring(4);
      final list = _questionsByCategory[catKey];
      if (list != null) {
        solvedQuestionIds.removeAll(list.map((q) => q.id));
        saveLocal();
      }
      return;
    }
    final raw = roomId
        .replaceFirst(RegExp(r'^ROOM[-_]?', caseSensitive: false), '')
        .toLowerCase();
    final list = _questionsByShow[raw];
    if (list != null) {
      solvedQuestionIds.removeAll(list.map((q) => q.id));
      saveLocal();
    }
  }

  List<DemoQuestion> _selectPrioritizedRound(
    List<DemoQuestion> pool, {
    int limit = 10,
  }) {
    if (pool.isEmpty || limit <= 0) return const [];
    final remaining = pool.toList()..shuffle();
    final selected = <DemoQuestion>[];
    final seen = <String>{};
    final usedFormats = <String>{};
    String format(DemoQuestion q) =>
        q.id.startsWith('bank_') ? q.id.split('_')[1] : q.questionType;

    bool credit(DemoQuestion q) => q.id.startsWith('stage_k_');
    bool scene(DemoQuestion q) =>
        q.id.startsWith('stage_s_') || q.id.startsWith('stage_v_');

    void take(bool Function(DemoQuestion) matches) {
      if (selected.length >= limit) return;
      var i = remaining.indexWhere(
        (q) => !seen.contains(q.showId) && matches(q),
      );
      if (i < 0) {
        i = remaining.indexWhere(
          (q) => matches(q) && !usedFormats.contains(format(q)),
        );
      }
      if (i < 0) i = remaining.indexWhere(matches);
      if (i < 0) return;
      final next = remaining.removeAt(i);
      selected.add(next);
      seen.add(next.showId);
      usedFormats.add(format(next));
    }

    take((q) => q.id.startsWith('stage_v_'));
    if (selected.isEmpty) take(scene);
    take((q) => q.questionType == 'visual_clue');
    take(scene);
    if (limit >= 4) take(credit);
    take((q) => q.questionType == 'audio_clue');
    while (selected.length < limit && remaining.isNotEmpty) {
      final count = selected.length;
      take((q) => !credit(q));
      if (selected.length == count) take(credit);
    }
    return selected;
  }

  /// Her quiz en fazla 10 sorudan olusur; kullanicinin daha once dogru bildigi sorular tekrar gosterilmez.
  List<DemoQuestion> questionsForRoom(String roomId, {int limit = 10}) {
    final lower = roomId.toLowerCase();

    // Ozel sosyal etkinlik odasi: EVENT_<eventId>
    if (lower.startsWith('event_')) {
      final evId = roomId.substring(6);
      final ev = findEventById(evId);
      if (ev == null || ev.upcoming || ev.isEntryClosed) return const [];
      return ev.customQuestions.take(limit).toList();
    }

    // Kategori geneli karisik mod: CAT_<categoryKey>
    if (lower.startsWith('cat_')) {
      final catKey = lower.substring(4);
      final catQuestions = _questionsByCategory[catKey] ?? const [];
      final pool = catQuestions
          .where((q) => !solvedQuestionIds.contains(q.id))
          .toList();
      return _selectPrioritizedRound(pool, limit: limit);
    }

    // Tekil yapim modu: ROOM-<showId>
    final raw = roomId
        .replaceFirst(RegExp(r'^ROOM[-_]?', caseSensitive: false), '')
        .toLowerCase();
    final showQuestions = _questionsByShow[raw];
    if (showQuestions != null && showQuestions.isNotEmpty) {
      final unsolved = showQuestions
          .where((q) => !solvedQuestionIds.contains(q.id))
          .toList();
      if (unsolved.isNotEmpty) {
        return _selectPrioritizedRound(unsolved, limit: limit);
      }
      // Eger bu yapimin tum sorulari zaten dogru cozulduyse bos liste don (UI bunu kutlar)
      return const [];
    }

    final mixed = questions
        .where((q) => !solvedQuestionIds.contains(q.id))
        .toList();
    return _selectPrioritizedRound(mixed, limit: limit);
  }

  DateTime? _lastChatTime;
  static const _profileKey = 'quiz.local.v1';
  static const _activeSessionKey = 'quiz.active_session.v1';
  SharedPreferences? _storage;
  String _key(String uid) => uid == 'local' ? _profileKey : '$_profileKey.$uid';
  String? get localName => nameFor('local');
  String? nameFor(String uid) {
    try {
      final raw = _storage?.getString(_key(uid));
      return raw == null ? null : jsonDecode(raw)['name'] as String;
    } catch (_) {
      return null;
    }
  }

  Future<void> initStorage() async {
    _storage = await SharedPreferences.getInstance();
  }

  bool restoreActiveSession() {
    final prefs = _storage;
    if (prefs == null) return false;
    final raw = prefs.getString(_activeSessionKey);
    if (raw == null || raw.isEmpty) return false;
    try {
      final data = jsonDecode(raw) as Map;
      final uid = data['uid'] as String?;
      final email = (data['email'] as String?) ?? '';
      if (uid == null || uid.isEmpty) return false;
      return resumeLocal(uid: uid, email: email);
    } catch (_) {
      return false;
    }
  }

  Future<void> clearActiveSession() async {
    final prefs = _storage ?? await SharedPreferences.getInstance();
    await prefs.remove(_activeSessionKey);
  }

  void _saveActiveSession(DemoUser user) {
    final prefs = _storage;
    if (prefs == null) return;
    unawaited(
      prefs.setString(
        _activeSessionKey,
        jsonEncode({'uid': user.uid, 'email': user.email}),
      ),
    );
  }

  bool resumeLocal({String uid = 'local', String email = ''}) {
    final name = nameFor(uid);
    if (name == null) return false;
    try {
      final data = jsonDecode(_storage!.getString(_key(uid))!) as Map;
      final solved = List<String>.from(data['solved']);
      final user = DemoUser(
        uid: uid,
        username: name,
        email: email,
        language: language,
        needsProfileSetup: data['needsProfileSetup'] == true,
        avatarAsset: data['avatar'],
        coins: data['coins'],
        points: data['points'],
        totalAnswered: data['answered'],
        totalCorrect: data['correct'],
        rankPoints: data['rp'],
        league: leagueForRp(data['rp']),
        dailyAdCount: data['bonus'],
        lastAdDate: data['day'],
        isPartnerOrganizer: data['isPartner'] == true,
        partnerName: data['partnerName'] as String?,
        favoriteShowIds: _normalizeFavoriteShowIds(
          List<String>.from(data['favorites']),
        ),
      );
      endSession();
      currentUser = user;
      solvedQuestionIds.addAll(solved);
      _saveActiveSession(user);
      return true;
    } catch (_) {
      return false;
    }
  }

  void saveLocal() {
    final u = currentUser;
    final prefs = _storage;
    if (u == null || prefs == null) return;
    final json = jsonEncode({
      'needsProfileSetup': u.needsProfileSetup,
      'name': u.username,
      'avatar': u.avatarAsset,
      'coins': u.coins,
      'points': u.points,
      'answered': u.totalAnswered,
      'correct': u.totalCorrect,
      'rp': u.rankPoints,
      'bonus': u.dailyAdCount,
      'day': u.lastAdDate,
      'isPartner': u.isPartnerOrganizer,
      'partnerName': u.partnerName,
      'favorites': u.favoriteShowIds,
      'solved': solvedQuestionIds.toList(),
    });
    unawaited(prefs.setString(_key(u.uid), json));
    _saveActiveSession(u);
  }

  Future<bool> removeLocal(String uid) async {
    final prefs = _storage ?? await SharedPreferences.getInstance();
    final activeRaw = prefs.getString(_activeSessionKey);
    if (activeRaw != null) {
      try {
        final activeData = jsonDecode(activeRaw) as Map;
        if (activeData['uid'] == uid) {
          await prefs.remove(_activeSessionKey);
        }
      } catch (_) {}
    }
    if (!await prefs.remove(eventKey(uid))) return false;
    if (!await prefs.remove('profile.links.$uid')) return false;
    if (!await prefs.remove(_key(uid))) return false;
    if (currentUser?.uid == uid) endSession();
    return true;
  }

  void endSession() {
    _dropOwned();
    solvedQuestionIds.clear();
    _customRooms.clear();
    _matchResults.clear();
    _doubledMatches.clear();
    _jokersUsed.clear();
    mutedUids.clear();
    reports.clear();
    auditLogs.clear();
    _lastChatTime = null;
    currentUser = null;
  }

  void signIn({
    required String username,
    required String email,
    required String action,
    String? accountId,
    List<String>? favoriteShowIds,
    String? avatarAsset,
  }) {
    endSession();
    final uid =
        accountId ?? (email.isEmpty ? 'local' : 'usr_${email.hashCode.abs()}');
    final normalizedFavorites = favoriteShowIds != null
        ? _normalizeFavoriteShowIds(favoriteShowIds)
        : null;
    currentUser = DemoUser(
      uid: uid,
      needsProfileSetup: action == 'online',
      username: username.isEmpty ? 'Sinefil' : username,
      email: email,
      avatarAsset: (avatarAsset != null && avatarAsset.isNotEmpty)
          ? avatarAsset
          : 'assets/images/avatars/av_002.jpg',
      language: language,
      favoriteShowIds:
          (normalizedFavorites != null && normalizedFavorites.isNotEmpty)
          ? normalizedFavorites
          : null,
    );
    saveLocal();
    auditLogs.insert(
      0,
      DemoAuditLog(
        id: 'log_${DateTime.now().millisecondsSinceEpoch}',
        uid: uid,
        action: action,
        platform: 'local',
        timestamp: DateTime.now(),
      ),
    );
  }

  ({bool isCorrect, int earnedPoints, int correctIndex}) submitAnswer({
    required String questionId,
    required int selectedIndex,
    required int remainingMs,
    required int durationMs,
    required int currentStreak,
  }) {
    final correctIndex = _questionSecrets[questionId] ?? 0;
    final isCorrect = selectedIndex == correctIndex;

    int earned = 0;
    if (isCorrect && remainingMs > 0) {
      final speedBonus = ((remainingMs / durationMs) * 100).round().clamp(
        0,
        100,
      );
      final streakBonus = (currentStreak * 20).clamp(0, 100);
      earned = 100 + speedBonus + streakBonus;
    }

    if (isCorrect) {
      solvedQuestionIds.add(questionId);
    }

    if (currentUser != null) {
      currentUser!.points += earned;
      currentUser!.totalAnswered += 1;
      if (isCorrect) currentUser!.totalCorrect += 1;
      saveLocal();
    }

    return (
      isCorrect: isCorrect,
      earnedPoints: earned,
      correctIndex: correctIndex,
    );
  }

  int getRevealCorrectIndex(String questionId) =>
      _questionSecrets[questionId] ?? 0;

  DemoChatMessage sendChatMessage(String rawText) {
    final sanitized = rawText.trim();
    final mod = MessageModerationService.instance;
    final verdict = mod.evaluate(sanitized);
    if (!verdict.allowed) {
      throw FormatException(mod.politeWarning(language, verdict));
    }
    if (sanitized.length > 500) {
      throw FormatException(
        language == 'en' ? 'Maximum 500 characters.' : 'En fazla 500 karakter.',
      );
    }
    final now = DateTime.now();
    if (_lastChatTime != null &&
        now.difference(_lastChatTime!).inMilliseconds < 2000) {
      throw FormatException(
        language == 'en'
            ? 'You are sending messages too fast (2s rate limit).'
            : 'Çok hızlı mesaj gönderiyorsunuz (2 sn rate-limit).',
      );
    }
    _lastChatTime = now;

    return DemoChatMessage(
      id: 'msg_${now.millisecondsSinceEpoch}',
      senderId: currentUser?.uid ?? 'guest',
      senderName: currentUser?.username ?? 'Player',
      displayText: sanitized,
      isFlagged: false,
      createdAt: now,
    );
  }

  // ---------------------------------------------------------------------------
  // Ekonomi / Joker / Ozel Oda / Lig simulasyonu (Cloud Functions v2 sozlesmesi)
  // ---------------------------------------------------------------------------
  static const int dailyAdLimit = 5;
  static const Map<String, int> jokerCosts = {
    'fifty_fifty': 20,
    'double_dip': 25,
    'skip_keep_streak': 30,
    'audience_hint': 15,
  };
  static const List<String> leagues = [
    'Figüran',
    'Yardımcı Oyuncu',
    'Başrol',
    'Yönetmen',
    'Yıldız',
    'Efsane',
  ];
  static const List<int> leagueThresholds = [0, 200, 500, 1000, 2000, 3500];

  static String leagueForRp(int rp) {
    var idx = 0;
    for (var i = 0; i < leagueThresholds.length; i++) {
      if (rp >= leagueThresholds[i]) idx = i;
    }
    return leagues[idx];
  }

  final Map<String, Set<String>> _jokersUsed = {}; // questionId -> jokerTypes
  final Map<String, DemoCustomRoom> _customRooms = {};
  final Map<String, DemoMatchResult> _matchResults = {};
  final Set<String> _doubledMatches = {};
  final math.Random _rng = math.Random();

  static String _today() {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  void _rollAdDay() {
    final u = currentUser;
    if (u == null) return;
    if (u.lastAdDate != _today()) {
      u.lastAdDate = _today();
      u.dailyAdCount = 0;
    }
  }

  int get remainingAdsToday {
    final u = currentUser;
    if (u == null) return 0;
    _rollAdDay();
    return (dailyAdLimit - u.dailyAdCount).clamp(0, dailyAdLimit);
  }

  bool jokerUsedFor(String questionId, String jokerType) =>
      _jokersUsed[questionId]?.contains(jokerType) ?? false;

  /// useJoker onCall: jeton transaction'i + ayni soruda tek kullanim.
  DemoJokerResult useJoker({
    required String questionId,
    required String jokerType,
  }) {
    final u = currentUser;
    if (u == null) {
      throw const DemoFunctionsException('unauthenticated', 'Oturum gerekli.');
    }
    final cost = jokerCosts[jokerType];
    if (cost == null) {
      throw const DemoFunctionsException('invalid-argument', 'Geçersiz joker.');
    }
    final used = _jokersUsed.putIfAbsent(questionId, () => <String>{});
    if (used.contains(jokerType)) {
      throw const DemoFunctionsException(
        'failed-precondition',
        'Bu joker bu soruda zaten kullanıldı.',
      );
    }
    if (u.coins < cost) {
      throw const DemoFunctionsException(
        'failed-precondition',
        'Yetersiz jeton.',
      );
    }
    u.coins -= cost;
    saveLocal();
    used.add(jokerType);
    final correct = _questionSecrets[questionId] ?? 0;
    List<int>? eliminated;
    List<int>? percentages;
    if (jokerType == 'fifty_fifty') {
      final wrong = [0, 1, 2, 3].where((i) => i != correct).toList()
        ..shuffle(_rng);
      eliminated = wrong.take(2).toList()..sort();
    } else if (jokerType == 'audience_hint') {
      final top = 40 + _rng.nextInt(31); // 40-70
      var rest = 100 - top;
      final others = <int>[];
      for (var i = 0; i < 2; i++) {
        final v = _rng.nextInt(rest + 1);
        others.add(v);
        rest -= v;
      }
      others.add(rest);
      percentages = List<int>.filled(4, 0);
      var k = 0;
      for (var i = 0; i < 4; i++) {
        percentages[i] = i == correct ? top : others[k++];
      }
    }
    auditLogs.insert(
      0,
      DemoAuditLog(
        id: 'joker_${DateTime.now().microsecondsSinceEpoch}',
        uid: u.uid,
        action: 'USE_JOKER $jokerType (-$cost coins)',
        platform: 'cloud_functions_v2',
        timestamp: DateTime.now(),
      ),
    );
    return DemoJokerResult(
      jokerType: jokerType,
      cost: cost,
      remainingCoins: u.coins,
      eliminatedIndices: eliminated,
      percentages: percentages,
    );
  }

  String _newRoomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    while (true) {
      final code = List.generate(
        6,
        (_) => chars[_rng.nextInt(chars.length)],
      ).join();
      if (!_customRooms.values.any((r) => r.roomCode == code)) return code;
    }
  }

  DemoCustomRoom createCustomRoom({
    required String mode,
    String? categoryKey,
    String? showId,
    int questionCount = 10,
    bool jokersEnabled = true,
  }) {
    final u = currentUser;
    if (u == null) {
      throw const DemoFunctionsException('unauthenticated', 'Oturum gerekli.');
    }
    if (mode != '1v1_duel' && mode != 'party_room') {
      throw const DemoFunctionsException('invalid-argument', 'Geçersiz mod.');
    }
    if (![5, 10, 15].contains(questionCount)) {
      throw const DemoFunctionsException(
        'invalid-argument',
        'Geçersiz soru sayısı.',
      );
    }
    if ((showId == null) == (categoryKey == null)) {
      throw const DemoFunctionsException(
        'invalid-argument',
        'Tek bir yapım veya kategori seçin.',
      );
    }
    final code = _newRoomCode();
    final room = DemoCustomRoom(
      roomId: 'CUSTOM_$code',
      roomCode: code,
      mode: mode,
      categoryKey: categoryKey,
      showId: showId,
      questionCount: questionCount,
      jokersEnabled: jokersEnabled,
      hostUid: u.uid,
    );
    room.players.add(DemoRoomPlayer(uid: u.uid, username: u.username));
    _customRooms[room.roomId] = room;
    return room;
  }

  bool hasLocalRoom(String code) =>
      _customRooms.values.any((r) => r.roomCode == code);
  DemoCustomRoom? customRoomById(String roomId) => _customRooms[roomId];

  DemoCustomRoom joinRoomByCode(String code) {
    final u = currentUser;
    if (u == null) {
      throw const DemoFunctionsException('unauthenticated', 'Oturum gerekli.');
    }
    final norm = code.trim().toUpperCase();
    DemoCustomRoom? room;
    for (final r in _customRooms.values) {
      if (r.roomCode == norm) room = r;
    }
    if (norm.length != 6 || room == null) {
      throw const DemoFunctionsException('not-found', 'Oda bulunamadı.');
    }
    if (room.status != 'waiting') {
      throw const DemoFunctionsException(
        'failed-precondition',
        'Maç zaten başladı.',
      );
    }
    if (room.players.any((p) => p.uid == u.uid)) return room;
    if (room.players.length >= room.maxPlayers) {
      throw const DemoFunctionsException('resource-exhausted', 'Oda dolu.');
    }
    room.players.add(DemoRoomPlayer(uid: u.uid, username: u.username));
    return room;
  }

  /// Demo: rakip/arkadas oyuncu ekler (gercekte baska cihazdan katilir).
  DemoRoomPlayer addSimulatedGuest(String roomId) {
    final room = _customRooms[roomId]!;
    final p = DemoRoomPlayer(
      uid: 'guest_${room.players.length}',
      username: [
        'Heisenberg_99',
        'CinemaLover',
        'DiziKurdu',
        'FilmBuff',
      ][room.players.length % 4],
    );
    if (room.players.length < room.maxPlayers) room.players.add(p);
    return p;
  }

  /// togglePlayerReady / setPlayerReady. Herkes hazirsa status='playing'.
  DemoCustomRoom togglePlayerReady(String roomId, {String? uid, bool? ready}) {
    final room = _customRooms[roomId];
    if (room == null) {
      throw const DemoFunctionsException('not-found', 'Oda bulunamadı.');
    }
    if (room.status != 'waiting') return room;
    final target = uid ?? currentUser?.uid;
    final p = room.players.firstWhere(
      (e) => e.uid == target,
      orElse: () => throw const DemoFunctionsException(
        'permission-denied',
        'Odada değilsin.',
      ),
    );
    p.isReady = ready ?? !p.isReady;
    if (room.allReady) room.status = 'playing';
    return room;
  }

  /// Maç sonu: RP + jeton + lig (roomId basina idempotent).
  DemoMatchResult finalizeMatchAndRank({
    required String roomId,
    required int score,
    required int placement,
    required int totalPlayers,
    required String winnerName,
  }) {
    final u = currentUser;
    if (u == null) {
      throw const DemoFunctionsException('unauthenticated', 'Oturum gerekli.');
    }
    final existing = _matchResults[roomId];
    if (existing != null) return existing;
    final prevLeague = u.league;
    var rp = placement == 1 ? 30 : (placement == 2 ? 15 : 5);
    rp += (score / 50).floor().clamp(0, 30);
    if (totalPlayers <= 1) rp = (score / 50).floor().clamp(0, 20);
    final coins =
        (placement == 1 ? 15 : 8) + (score / 100).floor().clamp(0, 15);
    u.rankPoints += rp;
    u.coins += coins;
    u.league = leagueForRp(u.rankPoints);
    final res = DemoMatchResult(
      roomId: roomId,
      placement: placement,
      totalPlayers: totalPlayers,
      score: score,
      rpDelta: rp,
      coinsEarned: coins,
      newRankPoints: u.rankPoints,
      previousLeague: prevLeague,
      newLeague: u.league,
      winnerName: winnerName,
    );
    _matchResults[roomId] = res;
    saveLocal();
    return res;
  }

  /// Maç sonu 2x odul (reklam SSV dogrulamali + gunluk limit + tek sefer).
  int claimMatch2xReward(String roomId) {
    final u = currentUser;
    final res = _matchResults[roomId];
    if (u == null || res == null) {
      throw const DemoFunctionsException(
        'failed-precondition',
        'Maç sonucu bulunamadı.',
      );
    }
    if (_doubledMatches.contains(roomId)) {
      throw const DemoFunctionsException(
        'already-exists',
        '2x ödül zaten alındı.',
      );
    }
    _rollAdDay();
    if (u.dailyAdCount >= dailyAdLimit) {
      throw const DemoFunctionsException(
        'resource-exhausted',
        'Günlük bonus limitine ulaşıldı.',
      );
    }
    u.dailyAdCount += 1;
    u.coins += res.coinsEarned;
    _doubledMatches.add(roomId);
    saveLocal();
    return res.coinsEarned;
  }

  bool isMatchDoubled(String roomId) => _doubledMatches.contains(roomId);

  List<DemoLeaderboardEntry> getLeaderboard({required bool weekly}) {
    final u = currentUser;
    const names = [
      'Heisenberg_99',
      'CinemaLover',
      'DiziKurdu',
      'FilmBuff',
      'KaptanKirk',
      'SinefilAda',
      'NetflixNomad',
      'YesilcamAski',
      'GOT_Fan',
      'NolanFan',
      'BreakingBad',
      'AnimeOtaku',
      'MaviJeans',
      'SherlockTR',
      'Efsane_Mert',
    ];
    final entries = <DemoLeaderboardEntry>[];
    for (var i = 0; i < names.length; i++) {
      final base = weekly ? 520 - i * 33 : 4200 - i * 270;
      final rp = (base + (i * 7919) % 40).clamp(0, 99999);
      entries.add(
        DemoLeaderboardEntry(
          uid: 'seed_$i',
          username: names[i],
          rankPoints: rp,
          league: leagueForRp(weekly ? rp * 3 : rp),
          isMe: false,
        ),
      );
    }
    if (u != null) {
      entries.add(
        DemoLeaderboardEntry(
          uid: u.uid,
          username: u.username,
          rankPoints: u.rankPoints,
          league: u.league,
          isMe: true,
        ),
      );
    }
    entries.sort((a, b) => b.rankPoints.compareTo(a.rankPoints));
    return entries;
  }

  /// Reklam odulu (SSV): gunluk limite uyar. Basarili ise true.
  bool grantServerVerifiedAdReward(int amount) {
    if (currentUser == null) return false;
    _rollAdDay();
    if (currentUser!.dailyAdCount >= dailyAdLimit) return false;
    currentUser!.dailyAdCount += 1;
    currentUser!.coins += amount;
    saveLocal();
    auditLogs.insert(
      0,
      DemoAuditLog(
        id: 'ssv_${DateTime.now().millisecondsSinceEpoch}',
        uid: currentUser!.uid,
        action: 'ADMOB_SSV_REWARD (+$amount coins)',
        platform: 'admob_ssv',
        timestamp: DateTime.now(),
      ),
    );
    return true;
  }

  void deleteAccount() => endSession();
}
