import 'chat_safety.dart';
import '../privacy/privacy.dart';
import '../../core/services/privacy_notice.dart' show roomConsentVersion;
import '../../core/services/play_mode.dart';
import '../../core/widgets/projection.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase/supabase.dart';
import '../../core/services/secure_chat.dart';
import '../../core/services/message_moderation_service.dart';
import 'chat_thread.dart';
import 'dm_client.dart';
import 'inbox.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/demo_backend.dart';
import '../../core/services/social_hub_service.dart';
import '../../core/services/studio.dart';
import '../../core/services/handles.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/tactile_button.dart';
import '../profile/social_links.dart';
import '../quiz_room/quiz_room_screen.dart';
import 'player_profile_sheet.dart';
import 'live_web.dart' if (dart.library.io) 'live_socket.dart';

typedef Packet = Map<String, dynamic>;
Future<void> openLive(BuildContext context, Packet request) async {
  final user = DemoBackend.instance.currentUser!;
  if (!networkPreview &&
      (!signedInOnline || accounts.auth.currentUser?.id != user.uid)) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          user.language == 'en'
              ? 'Sign in from the welcome screen to play online.'
              : 'Çevrimiçi oynamak için başlangıç ekranından giriş yap.',
        ),
      ),
    );
    return;
  }
  final links = await profileLinks(user.uid);
  final prefs = await SharedPreferences.getInstance();
  final server = networkPreview
      ? (prefs.getString('roomServer') ?? serverUrl)
      : serverUrl;
  if (!context.mounted || user != DemoBackend.instance.currentUser) return;
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => LiveRoom(request, server, links)),
  );
}

class LiveRoom extends StatefulWidget {
  const LiveRoom(
    this.request,
    this.server,
    this.links, {
    super.key,
    this.previewSeed,
    this.submitModeration,
  });
  final Packet request;
  final String server;
  final Map<String, String> links;
  final Packet? previewSeed;
  final Future<void> Function(String, {String? evidence})? submitModeration;
  @override
  State<LiveRoom> createState() => _LiveRoomState();
}

class _LiveRoomState extends State<LiveRoom> {
  ChatIdentity? identity;
  SecureChat? crypto;
  String? roster;
  bool viewing = false;
  String? unread;
  Future<void> incoming = Future.value();
  Completer<void>? pendingSend;
  int? pendingSeq;
  void resetSecurity() {
    crypto?.dispose();
    crypto = null;
    roster = null;
    if (pendingSend?.isCompleted == false) {
      pendingSend!.completeError(StateError('Disconnected'));
    }
    pendingSend = null;
    pendingSeq = null;
    recipient = null;
    chat.clear();
    unread = null;
  }

  void forget() {
    resetSecurity();
    identity?.dispose();
    identity = null;
    viewing = false;
  }

  late final address = TextEditingController(text: widget.server);
  late final nickname = TextEditingController(
    text: DemoBackend.instance.currentUser!.username,
  );
  final chat = <Packet>[];
  final quickChat = <Packet>[];
  final quickChatTick = ValueNotifier<int>(0);
  String? floatingBanner;
  Timer? _floatingTimer;
  int quickUnread = 0;
  bool _quickSheetOpen = false;
  int _invitedCount = 0;
  bool _matchTimedOut = false;
  Timer? _matchTimeoutTimer;
  // Post-match rematch voting & shared pool picker state
  final Set<String> _rematchWants = {};
  final Set<String> _rematchDeclines = {};
  final Map<String, ({String poolKey, String title})> _rematchPicks = {};
  bool _rematchLaunching = false;
  final muted = <String>{};
  final _blockedPlayers = <String>{};
  late final StreamSubscription<String> _blockSubscription;
  late final StreamSubscription<Packet> _roomSubscription;
  String? _bannerPlayer;
  bool busy = false, accepted = false;
  Map<String, String> shared = const {};
  final rosterView = ValueNotifier<List<Packet>>([]);
  Timer? withdrawing;
  bool get _isMatchmake => widget.request['op'] == 'matchmake';

  @override
  void initState() {
    super.initState();
    _blockSubscription = SocialHubService.instance.blockedPlayers.listen(
      _hideBlockedPlayer,
    );
    _roomSubscription = SocialHubService.instance.privateRoomMessages.listen(
      (event) {
        if (mounted &&
            _cloud &&
            event['roomCode'] == code &&
            event['target'] == me) {
          _onQuickChatEvent(event);
        }
      },
    );
    final seed = widget.previewSeed;
    if (seed != null) {
      accepted = true;
      _cloud = true;
      me = (seed['me'] as String?) ?? 'p1';
      code = (seed['code'] as String?) ?? 'M4X8Q2';
      state = Map<String, dynamic>.from(seed['state'] as Map);
      deadline = DateTime.now().add(const Duration(seconds: 11));
      floatingBanner = seed['floatingBanner'] as String?;
      quickUnread = (seed['quickUnread'] as num?)?.toInt() ?? 0;
      final msgs = seed['quickChat'] as List?;
      if (msgs != null) {
        for (final m in msgs) {
          quickChat.add(Map<String, dynamic>.from(m as Map));
        }
      }
      return;
    }
    if (_isMatchmake) {
      accepted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_connectCloud());
      });
    }
  }

  Future<void> toggleSharing(bool enable) async {
    final selection = enable
        ? await chooseRoomSharing(context, en, widget.links)
        : null;
    if (mounted && !busy) setState(() => shared = selection ?? const {});
  }

  void withdraw() {
    if (withdrawing != null) return;
    final reason = tr(
      'Paylaşımın durduğu doğrulanamadı. Odadan çıkıldı.',
      'Could not confirm withdrawal. Left the room.',
    );
    try {
      send({'op': 'unshare'});
      setState(
        () =>
            withdrawing = Timer(const Duration(seconds: 5), () => fail(reason)),
      );
    } catch (_) {
      fail(reason);
    }
  }

  dynamic socket;
  RealtimeChannel? _channel;
  Timer? _advanceTimer;
  Timer? _cloudSyncTimer;
  bool _cloud = false;
  int _cloudGen = 0;
  Packet? state;
  Timer? ticker;
  Timer? timeout;
  String? error;
  String code = '', me = '';
  Packet? recipient;
  int? pick;
  DateTime? deadline;
  bool get en => DemoBackend.instance.language == 'en';
  String tr(String a, String b) => en ? b : a;
  void _teardownCloud() {
    _cloudGen++;
    _advanceTimer?.cancel();
    _advanceTimer = null;
    _cloudSyncTimer?.cancel();
    _cloudSyncTimer = null;
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      unawaited(accounts.removeChannel(ch));
    }
    final leavingCode = code;
    final wasCloud = _cloud;
    _cloud = false;
    if (wasCloud && leavingCode.isNotEmpty && signedInOnline) {
      unawaited(
        accounts
            .rpc('quiz_room_leave', params: {'p_code': leavingCode})
            .then((_) {}, onError: (_) {}),
      );
    }
  }

  @override
  void dispose() {
    withdrawing?.cancel();
    _floatingTimer?.cancel();
    _matchTimeoutTimer?.cancel();
    _blockSubscription.cancel();
    _roomSubscription.cancel();
    quickChatTick.dispose();
    rosterView.dispose();
    ticker?.cancel();
    timeout?.cancel();
    socket?.close();
    _teardownCloud();
    unawaited(SocialHubService.instance.setPresenceStatus('idle'));
    address.dispose();
    nickname.dispose();
    forget();
    super.dispose();
  }

  void fail(String reason) {
    if (!mounted) return;
    final old = socket;
    socket = null;
    timeout?.cancel();
    ticker?.cancel();
    ticker = null;
    old?.close();
    _teardownCloud();
    forget();
    setState(() {
      withdrawing?.cancel();
      withdrawing = null;
      shared = const {};
      rosterView.value = [];
      state = null;
      busy = false;
      code = '';
      error = reason;
      chat.clear();
      recipient = null;

      muted.clear();
      quickChat.clear();
      quickUnread = 0;
      floatingBanner = null;
      _bannerPlayer = null;
      pick = null;
    });
  }

  void send(Packet msg) {
    if (_cloud) {
      unawaited(_sendCloud(msg, _cloudGen));
      return;
    }
    socket?.add(jsonEncode(msg));
  }

  Future<void> _pullCloudState(int gen) async {
    if (!_cloud || code.isEmpty || gen != _cloudGen) return;
    try {
      final res = await accounts.rpc('quiz_room_sync', params: {'p_code': code});
      if (!mounted || gen != _cloudGen) return;
      if (res is Map) receive(Map<String, dynamic>.from(res));
    } catch (_) {}
  }

  Future<void> _sendCloud(Packet msg, int gen) async {
    try {
      final op = msg['op'];
      dynamic res;
      switch (op) {
        case 'ready':
          res = await accounts.rpc('quiz_room_ready', params: {'p_code': code});
        case 'answer':
          res = await accounts.rpc(
            'quiz_room_answer',
            params: {
              'p_code': code,
              'p_round': msg['round'],
              'p_choice': msg['choice'],
            },
          );
        case 'verified':
          res = await accounts.rpc(
            'quiz_room_verify',
            params: {'p_code': code, 'p_epoch': msg['epoch']},
          );
        case 'mute':
          await accounts.rpc(
            'quiz_room_mute',
            params: {
              'p_code': code,
              'p_target_id': msg['id'],
              'p_mute': msg['value'] == true,
            },
          );
          return;
        case 'unshare':
          res = await accounts.rpc(
            'quiz_room_unshare',
            params: {'p_code': code},
          );
        case 'sealed':
          res = await accounts.rpc(
            'quiz_room_chat',
            params: {
              'p_code': code,
              'p_epoch': msg['epoch'],
              'p_seq': msg['seq'],
              'p_boxes': msg['boxes'],
              'p_to': msg['to'],
            },
          );
      }
      if (!mounted || gen != _cloudGen) return;
      if (res is Map) receive(Map<String, dynamic>.from(res));
    } catch (_) {
      if (!mounted || gen != _cloudGen) return;
      if (msg['op'] == 'sealed' && pendingSend?.isCompleted == false) {
        pendingSend!.completeError(
          FormatException(
            tr(
              'Teslim edilemedi. Katılımcıları kontrol et ve iki saniye bekle.',
              'Not delivered. Check participants and wait two seconds.',
            ),
          ),
        );
      }
    }
  }

  List<Map<String, dynamic>> _buildCloudQuestions(Packet req) {
    final custom = req['custom'];
    if (custom is List && custom.isNotEmpty) {
      final out = <Map<String, dynamic>>[];
      for (final raw in custom.take(DemoBackend.maxEventQuestions)) {
        final row = Map<String, dynamic>.from(raw as Map);
        final text = (row['text'] as String).trim();
        final opts = (row['opts'] as List)
            .cast<String>()
            .map((v) => v.trim())
            .toList();
        final key = (row['key'] as num).toInt();
        if (!MessageModerationService.instance.evaluate(text).allowed ||
            opts.any(
              (v) => !MessageModerationService.instance.evaluate(v).allowed,
            ) ||
            text.isEmpty ||
            text.length > 600 ||
            opts.length != 4 ||
            opts.any((o) => o.isEmpty || o.length > 240) ||
            opts.map((v) => v.toLowerCase()).toSet().length != 4 ||
            key < 0 ||
            key > 3) {
          throw const FormatException();
        }
        out.add({
          'text': {'tr': text, 'en': text},
          'opts': [
            for (final opt in opts) {'tr': opt, 'en': opt},
          ],
          'key': key,
        });
      }
      return out;
    }

    final poolKey = (req['pool'] as String?)?.trim() ?? '';
    final count = (req['count'] as num?)?.toInt() ?? 10;
    if (poolKey.isEmpty || count < 1 || count > DemoBackend.maxEventQuestions) {
      throw const FormatException();
    }
    final backend = DemoBackend.instance;
    final titles = <String, ({String tr, String en})>{
      for (final s in backend.shows) s.id: (tr: s.titleTr, en: s.titleEn),
    };
    final pool = <Map<String, dynamic>>[];
    for (final q in backend.questions) {
      if (!const ['text', 'classic', 'quote'].contains(q.questionType)) {
        continue;
      }
      if (q.showId != poolKey && !q.allCategoryKeys.contains(poolKey)) {
        continue;
      }
      final key = backend.getRevealCorrectIndex(q.id);
      final title = titles[q.showId];
      final prefixTr =
          poolKey == q.showId || title == null || q.textTr.contains(title.tr);
      final prefixEn =
          poolKey == q.showId || title == null || q.textEn.contains(title.en);
      pool.add({
        'text': {
          'tr': prefixTr ? q.textTr : '${title.tr}\n${q.textTr}',
          'en': prefixEn ? q.textEn : '${title.en}\n${q.textEn}',
        },
        'opts': [
          for (var i = 0; i < 4; i++)
            {'tr': q.optionsTr[i], 'en': q.optionsEn[i]},
        ],
        'key': key,
      });
    }
    if (pool.isEmpty) throw const FormatException();
    pool.shuffle(Random.secure());
    return pool.take(count).toList();
  }

  Future<void> _connectCloud() async {
    _cloudGen++;
    final gen = _cloudGen;
    setState(() {
      busy = true;
      error = null;
    });
    final lost = tr('Oda bağlantısı kesildi.', 'Connection closed.');
    try {
      final token = accounts.auth.currentSession?.accessToken;
      if (token == null) {
        setState(() {
          busy = false;
          error = tr('Lütfen yeniden giriş yap.', 'Please sign in again.');
        });
        return;
      }
      final nick = nickname.text.trim();
      if (!MessageModerationService.instance.evaluate(nick).allowed ||
          nick.length > 40) {
        setState(() {
          busy = false;
          error = tr(
            'Takma adını kontrol et.',
            'Please check your nickname.',
          );
        });
        return;
      }
      final fresh = await ChatIdentity.create();
      if (!mounted || gen != _cloudGen) {
        fresh.dispose();
        return;
      }
      identity = fresh;
      await accounts.realtime.setAuth(token);

      final isCreate = widget.request['op'] == 'create';
      final isMatchmake = _isMatchmake;
      final dynamic rawRes;
      bool matchedImmediately = false;
      if (isMatchmake) {
        final title = (widget.request['title'] as String? ?? '').trim();
        final poolKey = (widget.request['pool'] as String? ?? '').trim();
        final targetPlayerId = (widget.request['targetPlayerId'] as String?)
            ?.trim();
        if (title.isEmpty ||
            title.length > 150 ||
            !MessageModerationService.instance.evaluate(title).allowed) {
          throw const FormatException();
        }
        final questions = _buildCloudQuestions(widget.request);
        unawaited(
          SocialHubService.instance.setPresenceStatus(
            'searching',
            poolKey: poolKey,
          ),
        );
        if (targetPlayerId != null && targetPlayerId.isNotEmpty) {
          rawRes = await accounts.rpc(
            'quiz_room_create',
            params: {
              'p_title': title,
              'p_party': false,
              'p_questions': questions,
              'p_name': nick,
              'p_key': identity!.publicKey,
              'p_links': shared,
              'p_link_consent': shared.isNotEmpty ? roomConsentVersion : null,
            },
          );
        } else {
          rawRes = await accounts.rpc(
            'quiz_match_find_or_open',
            params: {
              'p_pool_key': poolKey,
              'p_title': title,
              'p_questions': questions,
              'p_name': nick,
              'p_key': identity!.publicKey,
              'p_links': shared,
              'p_link_consent': shared.isNotEmpty ? roomConsentVersion : null,
            },
          );
          if (rawRes is Map && rawRes['matched'] == true) {
            matchedImmediately = true;
          }
        }
      } else if (isCreate) {
        final title = (widget.request['title'] as String? ?? '').trim();
        if (title.isEmpty ||
            title.length > 150 ||
            !MessageModerationService.instance.evaluate(title).allowed) {
          throw const FormatException();
        }
        final questions = _buildCloudQuestions(widget.request);
        rawRes = await accounts.rpc(
          'quiz_room_create',
          params: {
            'p_title': title,
            'p_party': widget.request['party'] == true,
            'p_questions': questions,
            'p_name': nick,
            'p_key': identity!.publicKey,
            'p_links': shared,
            'p_link_consent': shared.isNotEmpty ? roomConsentVersion : null,
          },
        );
      } else {
        rawRes = await accounts.rpc(
          'quiz_room_join',
          params: {
            'p_code': (widget.request['code'] as String? ?? '').trim().toUpperCase(),
            'p_name': nick,
            'p_key': identity!.publicKey,
            'p_links': shared,
            'p_link_consent': shared.isNotEmpty ? roomConsentVersion : null,
          },
        );
      }
      if (!mounted || gen != _cloudGen) return;
      final joined = Map<String, dynamic>.from(rawRes as Map);
      me = joined['id'] as String;
      code = joined['code'] as String;
      _cloud = true;

      final channel = accounts.channel(
        'room:$code',
        opts: const RealtimeChannelConfig(private: true),
      );
      _channel = channel;
      final subscribed = Completer<void>();
      channel
          .onBroadcast(
            event: 'room_state',
            callback: (raw) {
              if (!mounted || gen != _cloudGen || _channel != channel) return;
              final payload = unwrapRealtimePayload(raw);
              if (payload != null) receive(payload);
            },
          )
          .onBroadcast(
            event: 'room_chat',
            callback: (raw) {
              if (!mounted || gen != _cloudGen || _channel != channel) return;
              final payload = unwrapRealtimePayload(raw);
              if (payload != null && payload['target'] == me) {
                receive(payload);
              }
            },
          )
          .onBroadcast(
            event: 'room',
            callback: (raw) {
              if (!mounted || gen != _cloudGen || _channel != channel) return;
              final payload = unwrapRealtimePayload(raw);
              if (payload != null) _onQuickChatEvent(payload);
            },
          )
          .subscribe((status, [err]) {
            if (!mounted || gen != _cloudGen || _channel != channel) return;
            if (status == RealtimeSubscribeStatus.subscribed) {
              if (!subscribed.isCompleted) subscribed.complete();
            } else if (status == RealtimeSubscribeStatus.channelError ||
                status == RealtimeSubscribeStatus.timedOut ||
                status == RealtimeSubscribeStatus.closed) {
              if (!subscribed.isCompleted) {
                subscribed.completeError(err ?? StateError('Realtime error'));
              } else {
                fail(lost);
              }
            }
          });
      await subscribed.future.timeout(const Duration(seconds: 15));
      if (!mounted || gen != _cloudGen) return;

      final initialState = Map<String, dynamic>.from(joined['state'] as Map);
      receive(initialState);
      if (isMatchmake) {
        if (matchedImmediately) {
          send({'op': 'ready'});
        } else {
          unawaited(_dispatchMatchInvites());
        }
      }
      unawaited(_pullCloudState(gen));
      _cloudSyncTimer?.cancel();
      _cloudSyncTimer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (!mounted || gen != _cloudGen || !_cloud || code.isEmpty) return;
        final ph = state?['phase'];
        if (ph == 'finished' || ph == 'aborted') return;
        unawaited(_pullCloudState(gen));
      });
    } on FormatException {
      fail(
        tr(
          'Oda bilgileri geçersiz. İçeriği kontrol et.',
          'Invalid room content.',
        ),
      );
    } on PostgrestException catch (e) {
      final msg = e.message.toLowerCase();
      fail(
        msg.contains('room limit')
            ? tr(
                'Açık oda sınırına ulaşıldı. Bir süre sonra yeniden dene.',
                'Active room limit reached. Try again later.',
              )
            : tr(
                'Oda bulunamadı, dolu, başlamış veya erişime kapalı.',
                'Room not found, full, started or unavailable.',
              ),
      );
    } catch (_) {
      fail(
        tr(
          'Canlı odaya bağlanılamadı. İnternetini kontrol et.',
          'Could not join live room. Check your connection.',
        ),
      );
    }
  }

  Future<void> connect() async {
    if (busy || !accepted) return;

    final rawAddress = address.text.trim();
    if (rawAddress.isEmpty && accountsEnabled) {
      if (nickname.text.trim().isEmpty) {
        setState(
          () => error = tr(
            'Odadaki takma adını kontrol et.',
            'Check your room nickname.',
          ),
        );
        return;
      }
      if (!signedInOnline) {
        setState(
          () => error = tr('Lütfen yeniden giriş yap.', 'Please sign in again.'),
        );
        return;
      }
      await _connectCloud();
      return;
    }

    final uri = Uri.tryParse(rawAddress);
    if (uri == null ||
        uri.scheme != 'wss' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !['', '/', '/room'].contains(uri.path) ||
        nickname.text.trim().isEmpty) {
      setState(
        () => error = tr(
          'Sunucu adresini ve takma adını kontrol et.',
          'Check server address and nickname.',
        ),
      );
      return;
    }
    if (!networkPreview && (address.text != serverUrl || !signedInOnline)) {
      setState(
        () => error = tr('Lütfen yeniden giriş yap.', 'Please sign in again.'),
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final lost = tr('Oda bağlantısı kesildi.', 'Connection closed.');
    try {
      final fresh = await ChatIdentity.create();
      if (!mounted) {
        fresh.dispose();
        return;
      }
      identity = fresh;
      final dynamic pending = connectRoom(uri.replace(path: '/room'));
      bool expired = false;
      final dynamic ws = await pending
          .timeout(
            const Duration(seconds: 9),
            onTimeout: () {
              expired = true;
              throw TimeoutException('connection');
            },
          )
          .catchError((Object e) {
            if (expired) {
              pending.then((dynamic s) => s.close(), onError: (Object _) {});
            }
            throw e;
          });
      if (!mounted) {
        ws.close();
        return;
      }
      socket = ws;
      timeout = Timer(const Duration(seconds: 10), () => fail(lost));
      ws.listen(
        (dynamic raw) {
          if (!mounted || socket != ws) return;
          try {
            receive(jsonDecode(raw as String) as Packet);
          } catch (_) {
            fail(lost);
          }
        },
        onDone: () {
          if (socket == ws) fail(lost);
        },
        onError: (Object _) {
          if (socket == ws) fail(lost);
        },
      );
      send({
        ...widget.request,
        'terms': 1,
        if (!networkPreview)
          'access': accounts.auth.currentSession!.accessToken,
        'key': identity!.publicKey,
        'name': nickname.text.trim(),
        'links': shared,
        if (shared.isNotEmpty) 'linkConsent': roomConsentVersion,
      });
    } catch (_) {
      fail(
        tr(
          'Sunucuya bağlanılamadı. Adresi ve sertifikayı kontrol et.',
          'Could not connect. Check the address and certificate.',
        ),
      );
    }
  }

  void receive(Packet msg) {
    switch (msg['type']) {
      case 'joined':
        timeout?.cancel();
        me = msg['id'];
        code = msg['code'];
        final chosen = address.text.trim();
        SharedPreferences.getInstance().then(
          (p) => p.setString('roomServer', chosen),
        );
      case 'state':
        final old = state;
        final members = List<Packet>.from(msg['players']);
        rosterView.value = members;
        for (final member in members) {
          if (_blockedPlayers.contains(member['player'])) muted.add(member['id']);
        }
        final own = members.firstWhere((p) => p['id'] == me);
        if (shared.isNotEmpty && (own['links'] as Map).isEmpty) {
          withdrawing?.cancel();
          withdrawing = null;
          shared = const {};
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr(
                  'Sosyal hesap paylaşımı durduruldu.',
                  'Social sharing stopped.',
                ),
              ),
            ),
          );
        }
        final epoch = msg['epoch'] as int;
        final next = SecureChat.roster(code, epoch, members);
        if (roster != next) {
          resetSecurity();
          roster = next;
          if (members.length >= 2) prepare(next, epoch, members);
        }
        if (msg['phase'] == 'question' && old?['round'] != msg['round']) {
          pick = null;
        }
        if (msg['phase'] == 'reveal' && old?['phase'] != 'reveal') {
          Studio.instance.play(pick == msg['key'] ? Cue.correct : Cue.wrong);
        }
        _advanceTimer?.cancel();
        _advanceTimer = null;
        if (msg['phase'] == 'question') {
          _matchTimeoutTimer?.cancel();
          unawaited(SocialHubService.instance.setPresenceStatus('in_match'));
          final left = (msg['left'] as num?)?.toInt() ?? 0;
          deadline = DateTime.now().add(Duration(milliseconds: left));
          ticker ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
            if (mounted && state?['phase'] == 'question') setState(() {});
          });
          if (_cloud) {
            final gen = _cloudGen;
            _advanceTimer = Timer(
              Duration(milliseconds: left + 250),
              () => _pullCloudState(gen),
            );
          }
        } else if (msg['phase'] == 'finished' || msg['phase'] == 'aborted') {
          _matchTimeoutTimer?.cancel();
          unawaited(SocialHubService.instance.setPresenceStatus('idle'));
        } else if (msg['phase'] == 'reveal' && _cloud) {
          final gen = _cloudGen;
          _advanceTimer = Timer(
            const Duration(milliseconds: 3100),
            () => _pullCloudState(gen),
          );
        }
        setState(() => state = msg);
      case 'sealed':
        final current = crypto;
        if (current == null || !current.verified) return;
        incoming = incoming.then((_) => decrypt(current, msg));
      case 'accepted':
        if (msg['epoch'] == crypto?.epoch &&
            msg['seq'] == pendingSeq &&
            pendingSend?.isCompleted == false) {
          pendingSend!.complete();
        }
      case 'blocked':
      case 'unreachable':
        if (pendingSend?.isCompleted == false) {
          pendingSend!.completeError(
            FormatException(
              tr(
                'Teslim edilemedi. Katılımcıları kontrol et ve iki saniye bekle.',
                'Not delivered. Check participants and wait two seconds.',
              ),
            ),
          );
        }
      default:
        fail(
          tr(
            'Oda dolu, kapalı veya bilgiler geçersiz.',
            'Room full, closed or invalid request.',
          ),
        );
    }
  }

  Widget setup() => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      Text(
        tr('Canlı oturum', 'Live session'),
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 14),
      if (networkPreview)
        TextField(
          controller: address,
          enabled: !busy,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: tr('Güvendiğin oyun sunucusu', 'Trusted game server'),
            hintText: 'wss://live.quizapp.blog:8443',
          ),
        ),
      const SizedBox(height: 12),
      TextField(
        controller: nickname,
        maxLength: 40,
        enabled: !busy,
        decoration: InputDecoration(
          labelText: tr('Odadaki adın', 'Room nickname'),
        ),
      ),
      Text(
        address.text.trim().isEmpty
            ? tr(
                'Odadakiler adını, oyuncu kodunu, puanını ve paylaştığın soruları görür. Oda verisi ve şifreli sohbet Supabase üzerinden iletilir; oda en fazla 2 saat sürer. Bildirmek veya engellemek için oyuncuya dokun. Destek: $supportEmail',
                'Players see your name, player ID, score and shared questions. Room data and encrypted chat are relayed via Supabase for up to two hours. Tap a player to report or block. Support: $supportEmail',
              )
            : tr(
                'Odadakiler adını, oyuncu kodunu ve puanını görür. Sunucu oyun verilerini ve şifreli sohbeti iletir. IP ve port kaydı sunucu çalışırken en fazla 7 gün tutulur. Bildirmek veya engellemek için oyuncuya dokun. Destek: $supportEmail',
                'Players see your name, player ID and score. The server relays game data and encrypted chat. IP and port logs expire within seven days while running. Tap a player to report or block. Support: $supportEmail',
              ),
      ),
      PrivacyLink(en: en),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        value: accepted,
        onChanged: busy ? null : (v) => setState(() => accepted = v == true),
        title: Text(
          tr(
            'Hakaret, taciz, nefret, cinsel içerik, spam ve izinsiz kişisel veri paylaşımı yasaktır. Kuralları kabul ediyorum.',
            'No abuse, harassment, hate speech, sexual content, spam or unauthorized personal data. I accept the rules.',
          ),
        ),
      ),
      if (widget.links.isNotEmpty)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: shared.isNotEmpty,
          onChanged: busy ? null : toggleSharing,
          title: Text(
            tr('Bu odada hesaplarımı paylaş', 'Share my profiles in this room'),
          ),
          subtitle: Text(
            (shared.isEmpty ? widget.links : shared).entries
                .map((e) => '${e.key} @${e.value}')
                .join(' · '),
          ),
        ),
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: busy || !accepted ? null : connect,
        child: Text(
          busy ? tr('Bağlanıyor', 'Connecting') : tr('Bağlan', 'Connect'),
        ),
      ),
    ],
  );
  Future<void> moderate(Packet p, bool block) async {
    final id = p['player'];
    final choices = <String>[
      "${tr('Oyuncu adı veya profil', 'Player name or profile')} · ${p['name']} ${p['links']}",
      if (state != null)
        "${tr('Oda veya soru', 'Room or question')} · ${state!['title']} ${state!['text'] ?? ''}",
      for (final m in chat.reversed)
        if (m['id'] == p['id']) m['text'] as String,
    ];
    String selected = choices.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(
            block
                ? tr('Oyuncuyu engelle', 'Block player')
                : tr('İçerik bildir', 'Report content'),
          ),
          content: SingleChildScrollView(
            child: block
                ? Text(
                    tr(
                      'Odadan ayrılacaksın. Bu oyuncuyla aynı odaya tekrar giremezsin.',
                      'You will leave the room and cannot share future rooms.',
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tr(
                          'Seçtiğin içerik inceleme için açık olarak Emre ASDARCI’ya iletilir.',
                          'The selected content will be shared in plain text with Emre ASDARCI for review.',
                        ),
                      ),
                      for (final item in choices.toSet())
                        ListTile(
                          onTap: () => refresh(() => selected = item),
                          title: Text(item),
                          leading: Icon(
                            selected == item
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                          ),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('İptal', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                block ? tr('Engelle', 'Block') : tr('Gönder', 'Send'),
              ),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await accounts.rpc(
        'quiz_moderate',
        params: {'other': id, 'evidence': block ? null : selected},
      );
      if (!mounted) return;
      if (block) {
        _teardownCloud();
        socket?.close();
        Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Bildirim alındı.', 'Report received.'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'İşlem tamamlanamadı. Destek: $supportEmail',
                'Could not complete. Support: $supportEmail',
              ),
            ),
          ),
        );
      }
    }
  }

  void profile(Packet p) {
    final playerUuid = p['player']?.toString();
    if (_cloud && playerUuid != null && playerUuid.isNotEmpty) {
      PlayerProfileSheet.show(
        context,
        playerId: playerUuid,
        initialName: p['name']?.toString(),
        en: en,
      );
      return;
    }
    final id = p['id'];
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => ValueListenableBuilder<List<Packet>>(
        valueListenable: rosterView,
        builder: (ctx, members, _) {
          final current = members
              .where((player) => player['id'] == id)
              .firstOrNull;
          if (current == null) {
            return SafeArea(
              child: ListTile(title: Text(tr('Oyuncu ayrıldı', 'Player left'))),
            );
          }
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: Text(p['name']),
                    subtitle: SelectableText(p['id']),
                  ),
                  LinkList(checkedHandles(current['links'] as Map)),
                  if (p['id'] != me &&
                      p['player'] != null &&
                      signedInOnline) ...[
                    ListTile(
                      leading: const Icon(Icons.flag_outlined),
                      title: Text(
                        tr(
                          'Oyuncu veya içerik bildir',
                          'Report player or content',
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        moderate(current, false);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.block),
                      title: Text(tr('Oyuncuyu engelle', 'Block player')),
                      onTap: () {
                        Navigator.pop(ctx);
                        moderate(current, true);
                      },
                    ),
                  ],
                  if (me != p['id'] && !muted.contains(p['id']))
                    ListTile(
                      leading: const Icon(Icons.mail_outline),
                      title: Text(tr('Özel mesaj yaz', 'Private message')),
                      onTap: () {
                        setState(() {
                          viewing = true;
                          recipient = p;
                          if (unread == p["id"]) unread = null;
                        });
                        Navigator.pop(ctx);
                      },
                    ),
                  if (me != p['id'] && !_blockedPlayers.contains(p['player']))
                    ListTile(
                      leading: const Icon(Icons.volume_off),
                      title: Text(
                        muted.contains(p['id'])
                            ? tr('Sesi aç', 'Unmute')
                            : tr('Mesajlarını gizle', 'Mute messages'),
                      ),
                      onTap: () {
                        setState(() {
                          if (!muted.remove(p['id'])) muted.add(p['id']);
                          send({
                            'op': 'mute',
                            'id': p['id'],
                            'value': muted.contains(p['id']),
                          });
                          if (recipient?['id'] == p['id']) {
                            recipient = null;
                          }
                          chat.removeWhere((m) => m['id'] == p['id']);
                        });
                        Navigator.pop(ctx);
                      },
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> prepare(String marker, int epoch, List<Packet> members) async {
    try {
      final session = await SecureChat.start(
        identity!,
        me,
        code,
        epoch,
        members,
      );
      if (!mounted || roster != marker) {
        session.dispose();
        return;
      }
      setState(() => crypto = session);
    } catch (_) {
      if (mounted && roster == marker) {
        fail(tr('Sohbet anahtarı doğrulanamadı.', 'Invalid chat key.'));
      }
    }
  }

  void record(String id, String? thread, String text, int seq) {
    setState(() {
      chat.add({
        'id': id,
        'thread': thread,
        'seq': seq,
        'text': text,
        'time': DateTime.now(),
      });
      if (chat.length > 100) chat.removeAt(0);
      if (id != me && (!viewing || recipient?['id'] != thread)) {
        unread = thread ?? 'room';
      }
    });
  }

  Future<void> decrypt(SecureChat session, Packet msg) async {
    try {
      final text = await session.open(msg);
      if (!mounted || session != crypto || muted.contains(msg['id'])) return;
      if (dmInvite(text) == null &&
          !MessageModerationService.instance.evaluate(text).allowed) {
        return;
      }
      record(msg['id'], msg['to'] == null ? null : msg['id'], text, msg['seq']);
    } catch (_) {
      // No plaintext fallback for invalid, replayed or unauthenticated frames.
    }
  }

  Future<void> post(String text) async {
    final session = crypto;
    final String? to = recipient?['id'];
    if (session == null || !session.verified || pendingSend != null) {
      throw StateError('Not ready');
    }
    if (dmInvite(text) == null &&
        !MessageModerationService.instance.evaluate(text).allowed) {
      throw const FormatException();
    }
    final packet = await session.seal(text, to: to);
    if (!mounted ||
        session != crypto ||
        recipient?['id'] != to ||
        pendingSend != null) {
      throw StateError('Chat changed');
    }
    final done = Completer<void>();
    pendingSend = done;
    pendingSeq = packet['seq'];
    try {
      send(packet);
      await done.future.timeout(const Duration(seconds: 8));
      if (mounted && session == crypto) record(me, to, text, packet['seq']);
    } finally {
      if (pendingSend == done) {
        pendingSend = null;
        pendingSeq = null;
      }
    }
  }

  Future<void> invitePeer(String to) async {
    final user = DemoBackend.instance.currentUser;
    final current = crypto;
    if (user == null) return;
    try {
      final dm = await DmClient.load(user.uid, user.username);
      if (signedInOnline) {
        await dm.registerDevice();
      }
      final code = dm.address;
      dm.dispose();
      if (!mounted || crypto != current || recipient?['id'] != to || !viewing) {
        return;
      }
      await post('quizdm:$code');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('DM daveti gönderilemedi.', 'Could not send DM invitation.'),
            ),
          ),
        );
      }
    }
  }

  Widget conversation(Packet s) {
    final session = crypto;
    final players = List<Packet>.from(s['players']);
    final String? to = recipient?['id'];
    final verified = session?.verified == true;
    final ready =
        verified &&
        players.every(
          (p) =>
              p['verified'] == true ||
              (to != null && p['id'] != to && p['id'] != me),
        );
    final theme = Theme.of(context);
    final peers = players.where(
      (p) => p['id'] != me && !muted.contains(p['id']),
    );
    return SafeArea(
      child: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final p in <Packet>[
                  {'name': tr('Herkes', 'Everyone'), 'id': null},
                  ...peers,
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: ChoiceChip(
                      showCheckmark: false,
                      avatar: Badge(
                        isLabelVisible: unread == (p['id'] ?? 'room'),
                        child: Icon(
                          p['id'] == null
                              ? Icons.groups_rounded
                              : Icons.person_rounded,
                          size: 18,
                        ),
                      ),
                      label: Text(p['name']),
                      selected: p['id'] == to,
                      onSelected: (_) => setState(() {
                        recipient = p['id'] == null ? null : p;
                        if (unread == (p['id'] ?? 'room')) unread = null;
                      }),
                    ),
                  ),
              ],
            ),
          ),
          if (!verified)
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    children: [
                      const CircleAvatar(
                        radius: 34,
                        backgroundColor: Color(0xffddd5ff),
                        child: Icon(
                          Icons.lock_outline_rounded,
                          color: Color(0xff5533ba),
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        tr('Sohbet güvenliği', 'Chat security'),
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 10),
                      if (session == null)
                        Text(
                          tr(
                            'Sohbet için diğer oyuncunun katılması gerekiyor.',
                            'Waiting for another player.',
                          ),
                          textAlign: TextAlign.center,
                        )
                      else ...[
                        Text(
                          tr(
                            'Odadaki isimleri kontrol et. Aşağıdaki kodun tamamını herkesle yüz yüze veya güvendiğin başka bir kanaldan karşılaştır. Farklıysa onaylama.',
                            'Check the names. Compare the entire code with everyone in person or over another trusted channel. Do not confirm if it differs.',
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          players.map((p) => p['name']).join(' • '),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium,
                        ),
                        Container(
                          margin: const EdgeInsets.symmetric(vertical: 18),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: SelectableText(
                            session.fingerprint.replaceRange(19, 20, '\n'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 17,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              height: 1.6,
                            ),
                          ),
                        ),
                        FilledButton.icon(
                          icon: const Icon(Icons.verified_user_outlined),
                          label: Text(
                            tr(
                              'Karşılaştırdım, kodlar aynı',
                              'I compared the codes and they match',
                            ),
                          ),
                          onPressed: () {
                            if (session != crypto) return;
                            setState(
                              () => session.confirm(session.fingerprint),
                            );
                            send({'op': 'verified', 'epoch': session.epoch});
                          },
                        ),
                        const SizedBox(height: 10),
                        Text(
                          tr(
                            'Katılımcılar değişirse sohbet geçmişi temizlenir ve yeni kod gerekir.',
                            'Membership changes clear the chat and require a new code.',
                          ),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ChatThread(
                key: ValueKey([s['epoch'], to].join('/')),
                en: en,
                inputKey: 'live',
                incomingBuilder: (message, bubble) {
                  final sender = players.where((p) => p['id'] == message.senderId).firstOrNull;
                  return _withMatchSafety(
                    playerId: sender?['player']?.toString(),
                    name: message.senderName,
                    text: message.text,
                    messageId: message.id,
                    bubble: bubble,
                  );
                },
                group: to == null,
                disabled: !ready,
                onSend: post,
                onInvite: to == null
                    ? null
                    : (code) {
                        final user = DemoBackend.instance.currentUser;
                        if (user != null) {
                          openInbox(context, user, en, invite: code);
                        }
                      },
                notice: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.lock_rounded, size: 14),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          ready
                              ? tr('Uçtan uca şifreli', 'End-to-end encrypted')
                              : tr(
                                  'Diğer katılımcıların onayı bekleniyor',
                                  'Waiting for others to verify',
                                ),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      if (ready && to != null)
                        TextButton.icon(
                          onPressed: () => invitePeer(to),
                          icon: const Icon(Icons.mail_outline, size: 17),
                          label: Text(tr('DM daveti gönder', 'Invite to DMs')),
                        ),
                    ],
                  ),
                ),
                messages: [
                  for (final m in chat)
                    if (m['thread'] == to)
                      SocialChatMessage(
                        id: "${m['id']}-${m['seq']}",
                        senderId: m['id'],
                        senderName: session!.name(m['id'])!,
                        text: m['text'],
                        isMine: m['id'] == me,
                        at: m['time'],
                      ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _dispatchMatchInvites() async {
    if (!mounted || !_cloud || code.isEmpty) return;
    final poolKey = (widget.request['pool'] as String? ?? '').trim();
    final title = (widget.request['title'] as String? ?? '').trim();
    final targetPlayerId = (widget.request['targetPlayerId'] as String?)
        ?.trim();
    int sent = 0;

    if (targetPlayerId != null && targetPlayerId.isNotEmpty) {
      try {
        await SocialHubService.instance.sendMatchInvite(
          targetPlayerId: targetPlayerId,
          roomCode: code,
          poolKey: poolKey,
          title: title,
        );
        sent = 1;
      } catch (_) {}
    } else {
      final candidates = SocialHubService.instance
          .idleCandidates(poolKey: poolKey)
          .take(3)
          .toList();
      for (final cand in candidates) {
        if (!mounted || state?['phase'] != 'lobby') break;
        try {
          await SocialHubService.instance.sendMatchInvite(
            targetPlayerId: cand.playerId,
            roomCode: code,
            poolKey: poolKey,
            title: title,
          );
          sent++;
        } catch (_) {}
      }
    }

    if (!mounted) return;
    setState(() {
      _invitedCount = sent;
      _matchTimedOut = false;
    });
    _matchTimeoutTimer?.cancel();
    _matchTimeoutTimer = Timer(const Duration(seconds: 18), () {
      if (!mounted) return;
      final players = List<Packet>.from((state?['players'] as List?) ?? const []);
      if (state?['phase'] == 'lobby' && players.length < 2) {
        setState(() => _matchTimedOut = true);
      }
    });
  }

  void _onQuickChatEvent(Packet payload) {
    final type = (payload['type'] ?? '').toString();
    if (type == 'rematch') {
      _onRematchEvent(payload);
      return;
    }
    if (type != 'quick_chat' && type != 'reaction') return;
    final senderId = (payload['id'] ?? '').toString();
    if (muted.contains(senderId) || _blockedPlayers.contains(payload['player'])) {
      return;
    }
    final body = (payload['body'] ?? '').toString().trim();
    if (body.isEmpty) return;
    if (!MessageModerationService.instance.evaluate(body).allowed) return;
    final senderName = (payload['name'] ?? '').toString();
    final entry = <String, dynamic>{
      'id': senderId,
      'player': payload['player']?.toString(),
      'name': senderName,
      'body': body,
      'isReaction': type == 'reaction',
      'time': DateTime.now(),
      'messageId': payload['at'] == null ? null : "${payload['id']}-${payload['at']}",
    };
    setState(() {
      quickChat.add(entry);
      if (quickChat.length > 80) quickChat.removeAt(0);
      if (!_quickSheetOpen && senderId != me) {
        quickUnread++;
      }
      if (!_quickSheetOpen) {
        _bannerPlayer = entry['player'];
        floatingBanner = '$senderName: $body';
      }
    });
    quickChatTick.value++;
    _floatingTimer?.cancel();
    _floatingTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => floatingBanner = null);
    });
  }

  Future<void> _sendQuickChat(String text, {bool reaction = false}) async {
    final clean = text.trim();
    if (!_cloud || code.isEmpty || clean.isEmpty) return;
    if (!MessageModerationService.instance.evaluate(clean).allowed) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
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
      await accounts.rpc(
        'quiz_room_quick_chat',
        params: {
          'p_code': code,
          'p_body': clean,
          'p_is_reaction': reaction,
        },
      );
    } catch (_) {}
  }

  void _hideBlockedPlayer(String playerId) {
    if (!mounted || !_blockedPlayers.add(playerId)) return;
    final ids = <String>{
      for (final p in [...rosterView.value, ...quickChat])
        if (p['player'] == playerId && p['id'] is String && p['id'] != me)
          p['id'] as String,
    };
    if (ids.isEmpty) return;
    setState(() {
      muted.addAll(ids);
      chat.removeWhere((m) => ids.contains(m['id']) || ids.contains(m['thread']));
      quickChat.removeWhere((m) => m['player'] == playerId || ids.contains(m['id']));
      if (ids.contains(recipient?['id'])) {
        // Do not turn a private draft into a message to the whole room.
        recipient = null;
        viewing = false;
      }
      if (ids.contains(unread)) unread = null;
      if (_bannerPlayer == playerId) {
        floatingBanner = null;
        _bannerPlayer = null;
      }
    });
    quickChatTick.value++;
  }

  Widget _withMatchSafety({
    required String? playerId,
    required String name,
    required String text,
    required Widget bubble,
    String? messageId,
  }) {
    if (playerId == null ||
        playerId.isEmpty ||
        playerId == SocialHubService.instance.myPlayerId) {
      return bubble;
    }
    return MatchMessageSafety(
      en: en,
      key: messageId == null ? null : ValueKey(messageId),
      onSelected: (action) async {
        final done = await moderateChat(
          context,
          action: action,
          player: playerId,
          name: name,
          en: en,
          message: text,
          messageId: messageId,
          roomCode: code,
          submit: widget.submitModeration,
        );
        if (done && action == ChatSafetyAction.block) _hideBlockedPlayer(playerId);
      },
      child: bubble,
    );
  }

  Future<void> _openQuickChatSheet() async {
    if (!_cloud) return;
    setState(() {
      _quickSheetOpen = true;
      quickUnread = 0;
      _bannerPlayer = null;
      floatingBanner = null;
    });
    final ctrl = TextEditingController();
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        barrierColor: Colors.black26,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) {
          final inset = MediaQuery.viewInsetsOf(ctx).bottom;
          final h = (MediaQuery.sizeOf(ctx).height - inset) * 0.52;
          return Padding(
            padding: EdgeInsets.only(bottom: inset),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: h.clamp(280.0, 520.0),
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(ctx).dividerColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
                      child: Row(
                        children: [
                          const Icon(Icons.forum_rounded, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr(
                                'Maç Sohbeti (Maç bitince silinir)',
                                'Match Chat (Ephemeral)',
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ValueListenableBuilder<int>(
                        valueListenable: quickChatTick,
                        builder: (_, _, _) {
                          if (quickChat.isEmpty) {
                            return Center(
                              child: Text(
                                tr(
                                  'Hemen selam ver! Mesaj gönderenlerin adına dokunup profiline gidebilirsin.',
                                  'Say hi! Tap a player name to view their profile.',
                                ),
                                textAlign: TextAlign.center,
                                style: Theme.of(ctx).textTheme.bodySmall,
                              ),
                            );
                          }
                          return ListView.builder(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            itemCount: quickChat.length,
                            itemBuilder: (_, i) {
                              final m = quickChat[i];
                              final mine = m['id'] == me;
                              final pid = m['player']?.toString();
                              final bubble = Align(
                                alignment: mine
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: mine
                                        ? Theme.of(
                                            ctx,
                                          ).colorScheme.primaryContainer
                                        : Theme.of(
                                            ctx,
                                          ).colorScheme.surfaceContainerHigh,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: mine
                                        ? CrossAxisAlignment.end
                                        : CrossAxisAlignment.start,
                                    children: [
                                      if (!mine)
                                        GestureDetector(
                                          onTap: pid == null || pid.isEmpty
                                              ? null
                                              : () {
                                                  PlayerProfileSheet.show(
                                                    ctx,
                                                    playerId: pid,
                                                    initialName:
                                                        m['name']?.toString(),
                                                    en: en,
                                                  );
                                                },
                                          child: Text(
                                            '${m['name']} ›',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: Theme.of(
                                                ctx,
                                              ).colorScheme.primary,
                                            ),
                                          ),
                                        ),
                                      Text(
                                        (m['body'] ?? '').toString(),
                                        style: const TextStyle(fontSize: 13.5),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                              if (mine) return bubble;
                              return _withMatchSafety(
                                playerId: pid,
                                name: m['name']?.toString() ?? '',
                                text: m['body']?.toString() ?? '',
                                messageId: m['messageId']?.toString(),
                                bubble: bubble,
                              );
                            },
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: ctrl,
                              textInputAction: TextInputAction.send,
                              maxLength: 200,
                              decoration: InputDecoration(
                                counterText: '',
                                isDense: true,
                                hintText: tr('Mesaj yaz…', 'Write a message…'),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                              onSubmitted: (v) {
                                final t = v.trim();
                                if (t.isEmpty) return;
                                ctrl.clear();
                                unawaited(_sendQuickChat(t));
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            icon: const Icon(Icons.send_rounded),
                            onPressed: () {
                              final t = ctrl.text.trim();
                              if (t.isEmpty) return;
                              ctrl.clear();
                              unawaited(_sendQuickChat(t));
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } finally {
      ctrl.dispose();
      if (mounted) setState(() => _quickSheetOpen = false);
    }
  }

  void _onRematchEvent(Packet payload) {
    final senderId = (payload['id'] ?? '').toString();
    final action = (payload['action'] ?? '').toString();
    final poolKey = payload['poolKey']?.toString();
    final title = payload['title']?.toString();
    final nextCode = payload['nextCode']?.toString();
    if (senderId.isEmpty) return;

    if (action == 'want') {
      setState(() {
        _rematchDeclines.remove(senderId);
        _rematchWants.add(senderId);
      });
    } else if (action == 'decline') {
      setState(() {
        _rematchWants.remove(senderId);
        _rematchPicks.remove(senderId);
        _rematchDeclines.add(senderId);
      });
    } else if (action == 'pick' &&
        poolKey != null &&
        poolKey.isNotEmpty &&
        title != null &&
        title.isNotEmpty) {
      setState(() {
        _rematchDeclines.remove(senderId);
        _rematchWants.add(senderId);
        _rematchPicks[senderId] = (poolKey: poolKey, title: title);
      });
      // If both players picked the exact same show/category, auto-start!
      final myPick = _rematchPicks[me];
      final otherPick = _rematchPicks.entries
          .where((e) => e.key != me)
          .firstOrNull;
      if (myPick != null &&
          otherPick != null &&
          myPick.poolKey == otherPick.value.poolKey &&
          !_rematchLaunching) {
        // Deterministically let the lexicographically smaller memberId create the room
        if (me.compareTo(otherPick.key) < 0) {
          unawaited(_launchAgreedRematch(myPick.poolKey, myPick.title));
        }
      }
    } else if (action == 'start' &&
        nextCode != null &&
        nextCode.isNotEmpty &&
        senderId != me &&
        !_rematchLaunching) {
      _rematchLaunching = true;
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => LiveRoom(
            {'op': 'join', 'code': nextCode},
            widget.server,
            widget.links,
          ),
        ),
      );
    }
  }

  Future<void> _sendRematchSignal(
    String action, {
    String? poolKey,
    String? title,
    String? nextCode,
  }) async {
    if (!_cloud || code.isEmpty) return;
    try {
      await accounts.rpc(
        'quiz_room_rematch_signal',
        params: {
          'p_code': code,
          'p_action': action,
          'p_pool_key': poolKey,
          'p_title': title,
          'p_next_code': nextCode,
        },
      );
    } catch (_) {}
  }

  Future<void> _launchAgreedRematch(String poolKey, String title) async {
    if (_rematchLaunching || !_cloud) return;
    setState(() => _rematchLaunching = true);
    try {
      final questions = _buildCloudQuestions({
        'pool': poolKey,
        'count': 10,
      });
      final fresh = await ChatIdentity.create();
      final nick = nickname.text.trim().isEmpty
          ? DemoBackend.instance.currentUser!.username
          : nickname.text.trim();
      final rawRes = await accounts.rpc(
        'quiz_room_create',
        params: {
          'p_title': title,
          'p_party': false,
          'p_questions': questions,
          'p_name': nick,
          'p_key': fresh.publicKey,
          'p_links': shared,
          'p_link_consent': shared.isNotEmpty ? roomConsentVersion : null,
        },
      );
      fresh.dispose();
      final nextCode = (Map<String, dynamic>.from(rawRes as Map)['code'] ?? '')
          .toString();
      if (nextCode.isEmpty || !mounted) {
        if (mounted) setState(() => _rematchLaunching = false);
        return;
      }
      await _sendRematchSignal(
        'start',
        poolKey: poolKey,
        title: title,
        nextCode: nextCode,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => LiveRoom(
            {
              'op': 'join',
              'code': nextCode,
              'pool': poolKey,
              'title': title,
            },
            widget.server,
            widget.links,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _rematchLaunching = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Rövanş odası başlatılamadı, tekrar dene.',
                'Could not start rematch room, please try again.',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _openRematchPoolPicker() async {
    final backend = DemoBackend.instance;
    final searchCtrl = TextEditingController();
    int tab = 0; // 0: Categories, 1: Shows
    final picked = await showModalBottomSheet<({String poolKey, String title})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: QuiZappColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, refresh) {
            final c = QuiZappColors.of(ctx);
            final q = searchCtrl.text.trim().toLowerCase();
            final cats = backend.categories
                .where(
                  (cat) =>
                      q.isEmpty ||
                      cat.nameTr.toLowerCase().contains(q) ||
                      cat.nameEn.toLowerCase().contains(q),
                )
                .toList();
            final shows = backend.shows
                .where(
                  (sh) =>
                      q.isEmpty ||
                      sh.titleTr.toLowerCase().contains(q) ||
                      sh.titleEn.toLowerCase().contains(q),
                )
                .take(80)
                .toList();
            return SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.72,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                    child: Text(
                      tr(
                        'Ortak Yapım veya Kategori Seç',
                        'Choose Shared Title or Category',
                      ),
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: SegmentedButton<int>(
                      segments: [
                        ButtonSegment(
                          value: 0,
                          label: Text(tr('Kategoriler', 'Categories')),
                        ),
                        ButtonSegment(
                          value: 1,
                          label: Text(tr('Yapımlar', 'Titles')),
                        ),
                      ],
                      selected: {tab},
                      onSelectionChanged: (v) => refresh(() => tab = v.first),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
                    child: TextField(
                      controller: searchCtrl,
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: tr(
                          'Yapım veya kategori ara…',
                          'Search title or category…',
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onChanged: (_) => refresh(() {}),
                    ),
                  ),
                  Expanded(
                    child: tab == 0
                        ? ListView.builder(
                            itemCount: cats.length,
                            itemBuilder: (_, i) {
                              final cat = cats[i];
                              final label = en ? cat.nameEn : cat.nameTr;
                              return ListTile(
                                leading: Text(
                                  cat.icon,
                                  style: const TextStyle(fontSize: 20),
                                ),
                                title: Text(
                                  label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                                onTap: () => Navigator.pop(ctx, (
                                  poolKey: cat.id,
                                  title: label,
                                )),
                              );
                            },
                          )
                        : ListView.builder(
                            itemCount: shows.length,
                            itemBuilder: (_, i) {
                              final sh = shows[i];
                              final label = en ? sh.titleEn : sh.titleTr;
                              return ListTile(
                                leading: const Icon(Icons.movie_outlined),
                                title: Text(
                                  label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(sh.year),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                                onTap: () => Navigator.pop(ctx, (
                                  poolKey: sh.id,
                                  title: label,
                                )),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    searchCtrl.dispose();
    if (picked == null || !mounted) return;
    setState(() {
      _rematchDeclines.remove(me);
      _rematchWants.add(me);
      _rematchPicks[me] = picked;
    });
    await _sendRematchSignal(
      'pick',
      poolKey: picked.poolKey,
      title: picked.title,
    );
  }

  QuizOptionState _liveOptionState(Packet s, int index) {
    final phase = s['phase'];
    if (phase == 'reveal') {
      final key = s['key'];
      if (index == key) return QuizOptionState.correct;
      if (index == pick && pick != key) return QuizOptionState.wrong;
      return QuizOptionState.idle;
    }
    if (index == pick) return QuizOptionState.selected;
    return QuizOptionState.idle;
  }

  Widget room(Packet s) {
    if (viewing) return conversation(s);
    final c = QuiZappColors.of(context);
    final phase = s['phase'];
    final players = List<Packet>.from(s['players'])
      ..sort((a, b) => (b['score'] as int).compareTo(a['score']));
    final ready = players.firstWhere((p) => p['id'] == me)['ready'] == true;
    final lang = en ? 'en' : 'tr';
    final leftMs =
        (deadline?.difference(DateTime.now()).inMilliseconds ?? 0).clamp(
          0,
          15000,
        );
    final secs = (leftMs / 1000).ceil().clamp(0, 15);
    final progress = (leftMs / 15000).clamp(0.0, 1.0);
    final urgent = secs <= 4 && phase == 'question';
    final timerColor = urgent ? c.wrong : c.brand;
    final myPlayer = players.where((p) => p['id'] == me).firstOrNull;
    final oppPlayer = players.where((p) => p['id'] != me).firstOrNull;
    final isDuelQuestion =
        (phase == 'question' || phase == 'reveal') &&
        myPlayer != null &&
        oppPlayer != null;
    const letters = ['A', 'B', 'C', 'D'];
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              if (floatingBanner != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.chat_bubble_rounded, size: 15),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          floatingBanner!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (isDuelQuestion) ...[
                // Normal QuizRoomScreen-style 2-player header
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => profile(myPlayer),
                        borderRadius: BorderRadius.circular(14),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: c.surfaceMuted,
                              child: Icon(
                                Icons.person_rounded,
                                color: c.brand,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${myPlayer['name']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '${myPlayer['score']} ${tr('Puan', 'Pts')}',
                                    style: TextStyle(
                                      color: c.brand,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.surfaceMuted,
                        borderRadius: BorderRadius.circular(AppTokens.rPill),
                      ),
                      child: Text(
                        '${s['round'] + 1}/${s['total']}',
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () => profile(oppPlayer),
                        borderRadius: BorderRadius.circular(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${oppPlayer['name']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '${oppPlayer['score']} ${tr('Puan', 'Pts')}',
                                    style: TextStyle(
                                      color: c.brand,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: c.surfaceMuted,
                              child: Icon(
                                Icons.person_outline_rounded,
                                color: c.textSecondary,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Countdown progress bar (identical to QuizRoomScreen)
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: phase == 'reveal' ? 0 : progress,
                          minHeight: 7,
                          backgroundColor: c.surfaceMuted,
                          valueColor: AlwaysStoppedAnimation(timerColor),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      phase == 'reveal' ? tr('Cevap', 'Answer') : '${secs}s',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: timerColor,
                      ),
                    ),
                  ],
                ),
              ] else ...[
                Text(s['title'], style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  children: [
                    for (final p in players)
                      ActionChip(
                        avatar: Icon(
                          p['ready'] == true && phase == 'lobby'
                              ? Icons.check_circle
                              : Icons.person_outline,
                          size: 16,
                        ),
                        label: Text('${p['name']}  ·  ${p['score']}'),
                        onPressed: () => profile(p),
                      ),
                  ],
                ),
              ],
              if (phase == 'lobby') ...[
                if (_isMatchmake && players.length < 2) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              if (!_matchTimedOut)
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                  ),
                                )
                              else
                                const Icon(Icons.hourglass_empty_rounded),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _matchTimedOut
                                      ? tr(
                                          'Şu an uygun online rakip yanıt vermedi.',
                                          'No online opponent responded right now.',
                                        )
                                      : _invitedCount > 0
                                      ? tr(
                                          'Rastgele rakip aranıyor… $_invitedCount müsait çevrimiçi oyuncuya davet gönderildi.',
                                          'Finding opponent… Invited $_invitedCount online player(s).',
                                        )
                                      : tr(
                                          'Rastgele online rakip aranıyor… (Oda kodu: $code)',
                                          'Searching for a random online opponent… (Code: $code)',
                                        ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_matchTimedOut) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _dispatchMatchInvites,
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: Text(
                                      tr('Tekrar Davet Et', 'Retry Invites'),
                                    ),
                                  ),
                                ),
                                if (widget.request['roomId'] is String) ...[
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: () {
                                        final rid =
                                            widget.request['roomId'] as String;
                                        Navigator.of(context).pushReplacement(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                QuizRoomScreen(roomId: rid),
                                          ),
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.sports_esports_rounded,
                                      ),
                                      label: Text(
                                        tr('Botla Başla', 'Play Bot'),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ] else if (code.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.vpn_key_rounded),
                      title: SelectableText(
                        code,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 3,
                          fontSize: 20,
                        ),
                      ),
                      subtitle: Text(
                        tr(
                          'Kodu arkadaşına gönder (${players.length} oyuncu odada). Herkes hazır olduğunda tur başlar.',
                          'Share this code (${players.length} in room). Starts when everyone is ready.',
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: tr('Kopyala', 'Copy'),
                        icon: const Icon(Icons.copy_rounded),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: code));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(tr('Kod kopyalandı', 'Code copied')),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ] else
                  Text(
                    tr(
                      'Kodu arkadaşına gönder. Herkes hazır olduğunda tur başlar.',
                      'Share the code. The round starts when everyone is ready.',
                    ),
                  ),
                FilledButton(
                  onPressed: () => send({'op': 'ready'}),
                  child: Text(
                    ready
                        ? tr('Hazırlığı geri al', 'Undo ready')
                        : tr('Hazırım', 'Ready'),
                  ),
                ),
              ] else if (phase == 'finished' || phase == 'aborted') ...[
                const SizedBox(height: 12),
                Text(
                  phase == 'aborted'
                      ? tr(
                          'Yeterli oyuncu kalmadı.',
                          'Not enough players left.',
                        )
                      : tr(
                          'Sonuçlar · Puan sırasına göre',
                          'Results · Ranked by score',
                        ),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  tr(
                    'İpucu: Takip etmek veya DM’de devam etmek için yukarıdan rakibinin adına dokun.',
                    'Tip: Tap your opponent above to view their profile, follow, or continue in DMs.',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (_cloud && phase == 'finished' && oppPlayer != null) ...[
                  const SizedBox(height: 16),
                  Builder(
                    builder: (_) {
                      final oppId = oppPlayer['id'].toString();
                      final oppName = oppPlayer['name'].toString();
                      final iWant = _rematchWants.contains(me);
                      final oppWants = _rematchWants.contains(oppId);
                      final oppDeclined = _rematchDeclines.contains(oppId);
                      final myPick = _rematchPicks[me];
                      final oppPick = _rematchPicks[oppId];
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: c.brand.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.replay_rounded, color: c.brand),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    tr(
                                      '$oppName ile tekrar yarışmak ister misin?',
                                      'Rematch with $oppName?',
                                    ),
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              oppDeclined
                                  ? tr(
                                      '$oppName şu an rövanşa katılamıyor.',
                                      '$oppName declined the rematch.',
                                    )
                                  : iWant && oppWants
                                  ? tr(
                                      'İkiniz de hazırsınız! Ortak bir yapım veya kategori seçin.',
                                      'Both ready! Pick a shared title or category.',
                                    )
                                  : oppWants
                                  ? tr(
                                      '$oppName tekrar yarışmak istiyor!',
                                      '$oppName wants a rematch!',
                                    )
                                  : iWant
                                  ? tr(
                                      'İsteğin iletildi. $oppName bekleniyor; şimdiden yapım/kategori önerebilirsin.',
                                      'Request sent. Waiting for $oppName — you can pick a title/category now.',
                                    )
                                  : tr(
                                      '“İstiyorum” derseniz ikiniz ortak bir yapım veya kategori seçip hemen tekrar yarışabilirsiniz.',
                                      'Say "Yes" to pick a shared title or category and play again.',
                                    ),
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                            if (myPick != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                '${tr("Senin seçimin:", "Your pick:")} ${myPick.title}',
                                style: TextStyle(
                                  color: c.brand,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                            if (oppPick != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: c.brandSoft,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '$oppName ${tr("önerdi:", "suggested:")} ${oppPick.title}',
                                        style: TextStyle(
                                          color: c.textPrimary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    if (!_rematchLaunching)
                                      FilledButton(
                                        onPressed: () {
                                          setState(() {
                                            _rematchWants.add(me);
                                            _rematchPicks[me] = oppPick;
                                          });
                                          unawaited(
                                            _launchAgreedRematch(
                                              oppPick.poolKey,
                                              oppPick.title,
                                            ),
                                          );
                                        },
                                        child: Text(
                                          tr('Kabul Et & Başla', 'Accept'),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            if (_rematchLaunching)
                              const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(8),
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            else if (!iWant && !oppDeclined)
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () {
                                        setState(() {
                                          _rematchDeclines.add(me);
                                        });
                                        unawaited(
                                          _sendRematchSignal('decline'),
                                        );
                                      },
                                      child: Text(tr('Hayır', 'No')),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    flex: 2,
                                    child: FilledButton.icon(
                                      onPressed: () {
                                        setState(() => _rematchWants.add(me));
                                        unawaited(_sendRematchSignal('want'));
                                        unawaited(_openRematchPoolPicker());
                                      },
                                      icon: const Icon(Icons.check_rounded),
                                      label: Text(
                                        tr('İstiyorum', 'Yes, Rematch'),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else if (iWant && !oppDeclined)
                              FilledButton.icon(
                                onPressed: _openRematchPoolPicker,
                                icon: const Icon(Icons.movie_filter_rounded),
                                label: Text(
                                  myPick == null
                                      ? tr(
                                          'Ortak Yapım / Kategori Seç',
                                          'Pick Shared Title / Category',
                                        )
                                      : tr(
                                          'Seçimi Değiştir',
                                          'Change Selection',
                                        ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
                if (_isMatchmake && phase == 'finished') ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) => LiveRoom(
                            widget.request,
                            widget.server,
                            widget.links,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.bolt_rounded),
                    label: Text(
                      tr('Yeni Rastgele Rakip Bul', 'Find New Random Opponent'),
                    ),
                  ),
                ],
              ] else ...[
                const SizedBox(height: 14),
                // Gradient Question Card matching normal QuizRoomScreen
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: LinearGradient(
                      colors: [c.brandSoft, c.surface],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 19),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            tr('SORU', 'QUESTION'),
                            style: TextStyle(
                              color: c.gold,
                              letterSpacing: 1.65,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.brandSoft,
                              borderRadius: BorderRadius.circular(
                                AppTokens.rPill,
                              ),
                            ),
                            child: Text(
                              '${s['title']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: c.brand,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${s['text'][lang]}',
                        style: TextStyle(
                          color: c.textPrimary,
                          fontFamily: 'DM',
                          letterSpacing: -.4,
                          fontSize:
                              '${s['text'][lang]}'.length > 105 ? 18.5 : 21,
                          fontWeight: FontWeight.w700,
                          height: 1.32,
                        ),
                      ),
                    ],
                  ),
                ),
                // 4 Tactile QuizOptionTiles matching normal QuizRoomScreen
                for (var i = 0; i < 4; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  QuizOptionTile(
                    letter: letters[i],
                    label: '${s['opts'][i][lang]}',
                    state: _liveOptionState(s, i),
                    isEn: en,
                    onTap: phase != 'question' || pick != null || secs == 0
                        ? null
                        : () {
                            setState(() => pick = i);
                            send({
                              'op': 'answer',
                              'round': s['round'],
                              'choice': i,
                            });
                          },
                  ),
                ],
                if (phase == 'question') ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Center(
                      child: Text(
                        () {
                          final answeredCnt =
                              (s['answeredCount'] as num?)?.toInt() ??
                              players
                                  .where((p) => p['answered'] == true)
                                  .length;
                          final totalCnt =
                              (s['playerCount'] as num?)?.toInt() ??
                              players.length;
                          return pick != null
                              ? tr(
                                  'Cevabın kilitlendi • $answeredCnt/$totalCnt cevapladı • Süre bitince doğru cevap açıklanacak',
                                  'Answer locked • $answeredCnt/$totalCnt answered • Revealed when timer ends',
                                )
                              : tr(
                                  'Yarışma modu • $answeredCnt/$totalCnt cevapladı • Doğru cevap süre bitince açıklanır',
                                  'Competition mode • $answeredCnt/$totalCnt answered • Revealed after timer ends',
                                );
                        }(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
                if (_cloud) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Icon(Icons.bolt_rounded, size: 14, color: c.gold),
                      const SizedBox(width: 4),
                      Text(
                        tr('Hızlı Mesajlar', 'Quick Messages'),
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final r in [
                          (
                            icon: Icons.local_fire_department_rounded,
                            label: tr('İyi tahmin', 'Good guess'),
                          ),
                          (
                            icon: Icons.psychology_alt_rounded,
                            label: tr('Bu zordu', 'Tough one'),
                          ),
                          (
                            icon: Icons.bolt_rounded,
                            label: tr('Hızlısın', 'Fast!'),
                          ),
                          (
                            icon: Icons.thumb_up_alt_rounded,
                            label: tr('Helal', 'Nice!'),
                          ),
                          (
                            icon: Icons.movie_rounded,
                            label: tr('Biliyordum!', 'Knew it!'),
                          ),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              avatar: Icon(
                                r.icon,
                                size: 15,
                                color: c.brand,
                              ),
                              label: Text(
                                r.label,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onPressed: () => unawaited(
                                _sendQuickChat(r.label, reaction: true),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(26),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
                leading: Badge(
                  isLabelVisible: _cloud ? quickUnread > 0 : unread != null,
                  label: _cloud && quickUnread > 0
                      ? Text('$quickUnread')
                      : null,
                  child: const CircleAvatar(
                    backgroundColor: Color(0xff6846dc),
                    child: Icon(Icons.forum_rounded, color: Colors.white),
                  ),
                ),
                title: Text(
                  tr('Sohbet', 'Chat'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  _cloud
                      ? (quickUnread > 0
                            ? tr(
                                '$quickUnread yeni mesaj • Soruyu kapatmadan aç',
                                '$quickUnread new message(s) • Half-screen chat',
                              )
                            : tr(
                                'Anında maç sohbeti • Soruyu kapatmadan aç',
                                'Instant match chat • Half-screen overlay',
                              ))
                      : (unread != null
                            ? tr('Yeni mesaj', 'New message')
                            : crypto?.verified == true
                            ? tr('Uçtan uca şifreli', 'End-to-end encrypted')
                            : tr('Güvenlik kodunu doğrula', 'Verify safety code')),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  if (_cloud) {
                    unawaited(_openQuickChatSheet());
                  } else {
                    setState(() {
                      viewing = true;
                      recipient = players
                          .where((p) => p['id'] == unread)
                          .firstOrNull;
                      unread = null;
                    });
                  }
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: viewing
          ? BackButton(
              onPressed: () => setState(() {
                viewing = false;
                recipient = null;
              }),
            )
          : null,
      title: viewing
          ? Text(recipient?['name'] ?? tr('Oda sohbeti', 'Room chat'))
          : StudioTitle(code.isEmpty ? tr('Canlı oda', 'Live room') : code),
      actions: [
        if (code.isNotEmpty && shared.isNotEmpty)
          IconButton(
            tooltip: tr(
              'Paylaşımı durdur ve rızamı geri al',
              'Stop sharing and withdraw consent',
            ),
            icon: const Icon(Icons.link_off_rounded),
            onPressed: withdrawing == null ? withdraw : null,
          ),
        if (code.isNotEmpty && !viewing)
          IconButton(
            icon: const Icon(Icons.copy),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(tr('Kod kopyalandı', 'Code copied'))),
              );
            },
          ),
      ],
    ),
    body: state == null ? setup() : room(state!),
  );
}
