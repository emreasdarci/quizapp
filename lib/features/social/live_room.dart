import '../privacy/privacy.dart';
import '../../core/services/privacy_notice.dart' show roomConsentVersion;
import '../../core/services/play_mode.dart';
import '../../core/widgets/projection.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/secure_chat.dart';
import '../../core/services/message_moderation_service.dart';
import 'chat_thread.dart';
import 'dm_client.dart';
import 'inbox.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/demo_backend.dart';
import '../../core/services/studio.dart';
import '../../core/services/handles.dart';
import '../profile/social_links.dart';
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
  const LiveRoom(this.request, this.server, this.links, {super.key});
  final Packet request;
  final String server;
  final Map<String, String> links;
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
  final muted = <String>{};
  bool busy = false, accepted = false;
  Map<String, String> shared = const {};
  final rosterView = ValueNotifier<List<Packet>>([]);
  Timer? withdrawing;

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
  @override
  void dispose() {
    withdrawing?.cancel();
    rosterView.dispose();
    ticker?.cancel();
    timeout?.cancel();
    socket?.close();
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
      pick = null;
    });
  }

  void send(Packet msg) => socket?.add(jsonEncode(msg));
  Future<void> connect() async {
    if (busy || !accepted) return;

    final uri = Uri.tryParse(address.text.trim());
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
        if (msg['phase'] == 'question') {
          deadline = DateTime.now().add(Duration(milliseconds: msg['left']));
          ticker ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
            if (mounted && state?['phase'] == 'question') setState(() {});
          });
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
        tr(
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
                  if (me != p['id'])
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

  Widget room(Packet s) {
    if (viewing) return conversation(s);
    final phase = s['phase'];
    final players = List<Packet>.from(s['players'])
      ..sort((a, b) => (b['score'] as int).compareTo(a['score']));
    final ready = players.firstWhere((p) => p['id'] == me)['ready'] == true;
    final lang = en ? 'en' : 'tr';
    final secs =
        ((deadline?.difference(DateTime.now()).inMilliseconds ?? 0) / 1000)
            .ceil()
            .clamp(0, 15);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(s['title'], style: Theme.of(context).textTheme.titleLarge),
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
              if (phase == 'lobby') ...[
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
              ] else if (phase == 'finished' || phase == 'aborted')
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
                )
              else ...[
                Text(
                  '${s['round'] + 1} / ${s['total']}     •     ${phase == 'reveal' ? tr('Cevap', 'Answer') : '${secs}s'}',
                ),
                Text(
                  s['text'][lang],
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (var i = 0; i < 4; i++)
                  OutlinedButton(
                    onPressed: phase != 'question' || pick != null || secs == 0
                        ? null
                        : () {
                            setState(() => pick = i);
                            send({
                              'op': 'answer',
                              'round': s['round'],
                              'choice': i,
                            });
                          },
                    child: Text(
                      '${i == s['key']
                          ? '✓ '
                          : i == pick
                          ? '● '
                          : ''}${s['opts'][i][lang]}',
                      style: TextStyle(
                        color: i == s['key']
                            ? Colors.green
                            : i == pick
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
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
                  isLabelVisible: unread != null,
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
                  unread != null
                      ? tr('Yeni mesaj', 'New message')
                      : crypto?.verified == true
                      ? tr('Uçtan uca şifreli', 'End-to-end encrypted')
                      : tr('Güvenlik kodunu doğrula', 'Verify safety code'),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => setState(() {
                  viewing = true;
                  recipient = players
                      .where((p) => p['id'] == unread)
                      .firstOrNull;
                  unread = null;
                }),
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
