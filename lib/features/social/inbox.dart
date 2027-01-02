import '../privacy/privacy.dart';
import '../../core/services/play_mode.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/demo_backend.dart';
import '../../core/services/dm_protocol.dart';
import 'chat_thread.dart';
import 'dm_client.dart';
import 'social_inbox_screen.dart';

class Inbox extends StatefulWidget {
  const Inbox({super.key, required this.user, required this.en, this.invite});
  final String? invite;
  final DemoUser user;
  final bool en;
  @override
  State<Inbox> createState() => _InboxState();
}

class _InboxState extends State<Inbox> {
  DmClient? client;
  String server = '', query = '';
  bool failed = false;
  Timer? retry;
  String t(String tr, String en) => widget.en ? en : tr;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final dm = await DmClient.load(widget.user.uid, widget.user.username);
      if (!mounted) {
        dm.dispose();
        return;
      }
      server = !networkPreview
          ? serverUrl
          : prefs.getString('dmServer') ??
                prefs.getString('roomServer') ??
                const String.fromEnvironment('QUIZ_SERVER');
      setState(() => client = dm);
      connect();
      final peer = widget.invite;
      if (peer != null && validAddress(peer) && peer != dm.address) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) open(peer);
        });
      }
      retry = Timer.periodic(const Duration(seconds: 12), (_) {
        if (!dm.online &&
            !dm.connecting &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          connect();
        }
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Uri? endpoint(String value) {
    final u = Uri.tryParse(value.trim());
    if (u == null ||
        u.scheme != 'wss' ||
        u.host.isEmpty ||
        u.hasQuery ||
        u.hasFragment ||
        u.userInfo.isNotEmpty ||
        !['', '/', '/room', '/dm'].contains(u.path)) {
      return null;
    }
    return u.replace(path: '/dm');
  }

  void connect() {
    final uri = endpoint(server);
    if (uri != null) {
      client!.connect(uri);
    } else if (server.isEmpty &&
        accountsEnabled &&
        (!networkPreview || signedInOnline)) {
      client!.connectCloud();
    }
  }

  @override
  void dispose() {
    retry?.cancel();
    client?.dispose();
    super.dispose();
  }

  Future<void> entry(bool config) async {
    final dm = client!;
    String value = config ? server : '';
    String? error;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(
            config
                ? t('Sohbet sunucusu', 'Chat server')
                : t('Yeni mesaj', 'New message'),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  config
                      ? t(
                          'İkiniz de aynı güvenilir sunucuyu kullanın.',
                          'Use the same trusted server.',
                        )
                      : t(
                          'Arkadaşından güvenilir bir kanalla aldığın DM kodunu yapıştır.',
                          'Paste the DM code your friend shared through a trusted channel.',
                        ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  autofocus: true,
                  initialValue: value,
                  autocorrect: false,
                  maxLines: 3,
                  minLines: 1,
                  onChanged: (v) => value = v.trim(),
                  decoration: InputDecoration(
                    errorText: error,
                    hintText: config ? 'wss://…' : t('DM kodu', 'DM code'),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('Vazgeç', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (config
                    ? endpoint(value) == null
                    : !validAddress(value) || value == dm.address) {
                  update(() => error = t('Geçersiz giriş', 'Invalid input'));
                  return;
                }
                Navigator.pop(ctx, value);
              },
              child: Text(
                config ? t('Bağlan', 'Connect') : t('Sohbeti aç', 'Open chat'),
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || result == null) return;
    if (!config) {
      open(result);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('dmServer', result);
    if (!mounted) return;
    if (endpoint(result) != endpoint(server)) {
      dm.letters.clear();
      dm.aliases.clear();
    }
    server = result;
    connect();
  }

  void open(String peer) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PrivateThread(dm: client!, peer: peer, en: widget.en),
      ),
    );
  }

  String preview(Letter m) {
    if (m.removed) {
      return m.mine
          ? t('Mesajı geri aldın', 'You unsent a message')
          : t('Göndermekten vazgeçti', 'Unsent a message');
    }
    return '${m.mine ? t("Sen • ", "You • ") : ""}${stickerAsset(m.text) == null ? m.text : t("Gibi çıkartması", "Gibi sticker")}';
  }

  @override
  Widget build(BuildContext context) {
    final dm = client;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Mesajlar', 'Messages')),
        actions: [
          if (networkPreview)
            IconButton(
              tooltip: t('Sunucu', 'Server'),
              icon: const Icon(Icons.settings_outlined),
              onPressed: dm == null ? null : () => entry(true),
            ),
        ],
      ),
      body: dm == null
          ? Center(
              child: failed
                  ? Text(
                      t(
                        'Güvenli depolama açılamadı.',
                        'Secure storage unavailable.',
                      ),
                    )
                  : const CircularProgressIndicator(),
            )
          : ListenableBuilder(
              listenable: dm,
              builder: (context, _) {
                final chats = <String, List<Letter>>{};
                for (final m in dm.letters.values) {
                  (chats[m.peer] ??= []).add(m);
                }
                for (final thread in chats.values) {
                  thread.sort((a, b) => b.at.compareTo(a.at));
                }
                final peers =
                    chats.keys
                        .where(
                          (p) =>
                              dm.label(p).toLowerCase().contains(query) ||
                              chats[p]!.any(
                                (m) => m.text.toLowerCase().contains(query),
                              ),
                        )
                        .toList()
                      ..sort(
                        (a, b) =>
                            chats[b]!.first.at.compareTo(chats[a]!.first.at),
                      );
                return SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
                    children: [
                      if (!dm.online)
                        Card(
                          child: ListTile(
                            onTap: networkPreview && server.isNotEmpty
                                ? () => entry(true)
                                : connect,
                            leading: const Icon(Icons.cloud_outlined),
                            title: Text(
                              dm.connecting
                                  ? t('Bağlanıyor…', 'Connecting…')
                                  : t('Sohbete bağlan', 'Connect to chat'),
                            ),
                            subtitle: Text(
                              server.isEmpty
                                  ? (networkPreview && !signedInOnline
                                        ? t(
                                            'Mesajlaşmak için sunucu adresi ekle veya giriş yap.',
                                            'Set a server or sign in to send messages.',
                                          )
                                        : t(
                                            'Yeniden bağlanmak için dokun.',
                                            'Tap to reconnect.',
                                          ))
                                  : server,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.chevron_right),
                          ),
                        ),
                      if (chats.isNotEmpty)
                        TextField(
                          onChanged: (v) =>
                              setState(() => query = v.trim().toLowerCase()),
                          decoration: InputDecoration(
                            hintText: t('Kişi veya mesaj ara', 'Search chats'),
                            prefixIcon: const Icon(Icons.search_rounded),
                            filled: true,
                            border: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.circular(28),
                            ),
                          ),
                        ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundImage: AssetImage(widget.user.avatarAsset),
                        ),
                        title: Text(
                          widget.user.username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          t('DM kodumu kopyala', 'Copy my DM code'),
                        ),
                        trailing: const Icon(Icons.copy_rounded),
                        onTap: () async {
                          await Clipboard.setData(
                            ClipboardData(text: dm.address),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  t(
                                    'DM kodun kopyalandı. Arkadaşınla paylaş.',
                                    'Code copied. Share it with a friend.',
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                      ),
                      const Divider(),
                      if (peers.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 40,
                            horizontal: 16,
                          ),
                          child: Column(
                            children: [
                              CircleAvatar(
                                radius: 36,
                                backgroundColor: colors.primaryContainer,
                                child: const Icon(
                                  Icons.forum_rounded,
                                  size: 32,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                query.isEmpty
                                    ? t(
                                        'İlk sohbetini başlat',
                                        'Start a conversation',
                                      )
                                    : t('Sonuç yok', 'No matches'),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              if (query.isEmpty)
                                Text(
                                  t(
                                    'Kodunu paylaş veya Yeni mesaj ile bir arkadaşının kodunu gir. Sohbet anahtarın bu cihazda kalır.',
                                    'Share your code or enter a friend’s code with New message. Your private key stays on this device.',
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                            ],
                          ),
                        ),
                      for (final peer in peers)
                        Builder(
                          builder: (ctx) {
                            final last = chats[peer]!.first;
                            final count = chats[peer]!
                                .where(
                                  (m) => !m.mine && !m.removed && m.status < 3,
                                )
                                .length;
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              onTap: () => open(peer),
                              leading: _Avatar(dm.label(peer)),
                              title: Text(
                                dm.label(peer),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: count > 0
                                      ? FontWeight.w900
                                      : FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                preview(last),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    DateUtils.isSameDay(last.at, DateTime.now())
                                        ? TimeOfDay.fromDateTime(
                                            last.at,
                                          ).format(context)
                                        : MaterialLocalizations.of(
                                            context,
                                          ).formatShortDate(last.at),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelSmall,
                                  ),
                                  if (count > 0)
                                    Badge.count(
                                      count: count,
                                      backgroundColor: colors.primary,
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
      floatingActionButton: dm == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => entry(false),
              icon: const Icon(Icons.edit_outlined),
              label: Text(t('Yeni mesaj', 'New message')),
            ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.name);
  final String name;
  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 22,
    backgroundColor: const Color(0xff6546cc),
    foregroundColor: Colors.white,
    child: Text(name.characters.take(1).toString().toUpperCase()),
  );
}

class PrivateThread extends StatefulWidget {
  const PrivateThread({
    super.key,
    required this.dm,
    required this.peer,
    required this.en,
  });
  final DmClient dm;
  final String peer;
  final bool en;
  @override
  State<PrivateThread> createState() => _PrivateThreadState();
}

class _PrivateThreadState extends State<PrivateThread>
    with WidgetsBindingObserver {
  Future<void> moderate(bool block) async {
    final en = widget.en;
    final dm = widget.dm;
    final peer = widget.peer;
    final choices = {
      dm.label(peer),
      for (final m in dm.thread(peer).reversed)
        if (!m.mine && !m.removed) m.text,
    };
    String selected = choices.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(
            block
                ? (en ? 'Block player?' : 'Oyuncuyu engelle?')
                : (en ? 'Report content' : 'İçerik bildir'),
          ),
          content: SingleChildScrollView(
            child: block
                ? Text(
                    en
                        ? 'Stops new messages and shared rooms.'
                        : 'Yeni mesajlar ve ortak odalar engellenir.',
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        en
                            ? 'The selected content will be sent to Emre ASDARCI in plain text.'
                            : 'Seçilen içerik inceleme için Emre ASDARCI’ya açık olarak iletilecek.',
                      ),
                      for (final item in choices)
                        ListTile(
                          onTap: () => update(() => selected = item),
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
              child: Text(en ? 'Cancel' : 'Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                block ? (en ? 'Block' : 'Engelle') : (en ? 'Send' : 'Gönder'),
              ),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await accounts.rpc(
        'quiz_dm_moderate',
        params: {'device': peer, 'evidence': block ? null : selected},
      );
      if (!mounted) return;
      if (block) {
        Navigator.of(context).popUntil((r) => r.isFirst);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(en ? 'Report received' : 'Bildirim alındı')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              en
                  ? 'Please retry or contact $supportEmail'
                  : 'Yeniden dene veya $supportEmail adresine yaz.',
            ),
          ),
        );
      }
    }
  }

  bool active =
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() => active = state == AppLifecycleState.resumed);
  }

  @override
  Widget build(BuildContext context) {
    final dm = widget.dm, peer = widget.peer, en = widget.en;
    return ListenableBuilder(
      listenable: dm,
      builder: (ctx, _) {
        final name = dm.label(peer);
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Row(
              children: [
                _Avatar(name),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        dm.online
                            ? (en
                                  ? 'End-to-end encrypted'
                                  : 'Uçtan uca şifreli')
                            : (en ? 'Offline' : 'Bağlantı yok'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              if (!networkPreview)
                PopupMenuButton<bool>(
                  onSelected: moderate,
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: false,
                      child: Text(
                        en
                            ? 'Report player or message'
                            : 'Oyuncu veya mesaj bildir',
                      ),
                    ),
                    PopupMenuItem(
                      value: true,
                      child: Text(en ? 'Block player' : 'Oyuncuyu engelle'),
                    ),
                  ],
                ),
              IconButton(
                tooltip: en ? 'Verify DM code' : 'DM kodunu doğrula',
                icon: const Icon(Icons.lock_outline_rounded),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: Text(en ? 'Contact code' : 'Kişinin DM kodu'),
                    content: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            en
                                ? 'Compare this code with your friend before sharing private information.'
                                : 'Özel bilgi paylaşmadan önce bu kodu arkadaşının koduyla karşılaştır.',
                          ),
                          const SizedBox(height: 14),
                          SelectableText(
                            peer,
                            style: const TextStyle(fontFamily: 'monospace'),
                          ),
                        ],
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: Text(en ? 'Close' : 'Kapat'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: ChatThread(
              en: en,
              disabled: !dm.online,
              emptyTitle: name,
              avatar: _Avatar(name),
              messages: [
                for (final m in dm.thread(peer))
                  SocialChatMessage(
                    id: m.id,
                    senderName: m.name,
                    text: m.text,
                    isMine: m.mine,
                    at: m.at,
                    status: m.status,
                    removed: m.removed,
                  ),
              ],
              onVisible: active && dm.online
                  ? (id) {
                      if (active && dm.letters[id] != null) {
                        dm.receipt(dm.letters[id]!, 3);
                      }
                    }
                  : null,
              onSend: (text) => dm.send(peer, text),
              onUndo: (id) => dm.send(peer, '', undo: id),
            ),
          ),
        );
      },
    );
  }
}

Future<void> openInbox(
  BuildContext context,
  DemoUser user,
  bool en, {
  String? invite,
}) async {
  if (!networkPreview &&
      (!signedInOnline || accounts.auth.currentUser?.id != user.uid)) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          en
              ? 'Sign in with your online account from Welcome or Profile to send messages.'
              : 'Mesajlaşmak için Başlangıç veya Profil ekranından çevrimiçi hesabınla giriş yap.',
        ),
      ),
    );
    return;
  }
  final accepted = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(en ? 'Private messages' : 'Özel mesajlar'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrivacyLink(en: en),
            Text(
              en
                  ? 'No harassment, hate, sexual content, abuse, spam or unauthorized personal data. Report or block from the chat menu. Encrypted messages and receipts are stored until account deletion. Only share your code with trusted people. Support: $supportEmail'
                  : 'Taciz, nefret söylemi, cinsel içerik, hakaret, spam ve izinsiz kişisel veri paylaşımı yasaktır. Sohbet menüsünden bildir veya engelle. Şifreli mesajlar ve teslim kayıtları hesap silinene kadar saklanır. Kodunu yalnızca güvendiğin kişilerle paylaş. Destek: $supportEmail',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(en ? 'Cancel' : 'Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(en ? 'Accept chat rules' : 'Sohbet kurallarını kabul et'),
        ),
      ],
    ),
  );
  if (accepted == true && context.mounted) {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => (invite != null && invite.isNotEmpty)
            ? Inbox(user: user, en: en, invite: invite)
            : SocialInboxScreen(user: user, en: en),
      ),
    );
  }
}
