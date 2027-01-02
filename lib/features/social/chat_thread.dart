import 'package:visibility_detector/visibility_detector.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/services/message_moderation_service.dart';
import '../../core/services/dm_protocol.dart';

String? dmInvite(String message) {
  if (!message.startsWith('quizdm:')) return null;
  final code = message.substring(7);
  return validAddress(code) ? code : null;
}

final stickers = List.generate(9, (i) => '[[gibi:$i]]');
String? stickerAsset(String token) {
  final i = stickers.indexOf(token);
  return i < 0 ? null : 'assets/stickers/gibi/g$i.png';
}

class SocialChatMessage {
  const SocialChatMessage({
    required this.id,
    required this.senderName,
    required this.text,
    required this.isMine,
    this.at,
    this.senderId,
    this.status = 0,
    this.removed = false,
  });
  final String id, senderName, text;
  final String? senderId;
  final bool isMine, removed;
  final int status;
  final DateTime? at;
}

class ChatThread extends StatefulWidget {
  const ChatThread({
    super.key,
    required this.messages,
    required this.en,
    required this.onSend,
    this.onUndo,
    this.onReport,
    this.incomingBuilder,
    this.onInvite,
    this.onVisible,
    this.group = false,
    this.inputKey = 'dm',
    this.disabled = false,
    this.mutedUntil,
    this.notice,
    this.emptyTitle,
    this.avatar,
  });
  final ValueChanged<SocialChatMessage>? onReport;
  final Widget Function(SocialChatMessage, Widget)? incomingBuilder;
  final Future<void> Function(String)? onUndo;
  final ValueChanged<String>? onInvite;
  final ValueChanged<String>? onVisible;
  final List<SocialChatMessage> messages;
  final bool en, group, disabled;
  final String inputKey;
  final DateTime? mutedUntil;
  final Future<void> Function(String) onSend;
  final Widget? notice, avatar;
  final String? emptyTitle;
  @override
  State<ChatThread> createState() => _ChatThreadState();
}

class _ChatThreadState extends State<ChatThread> {
  final ctrl = TextEditingController();
  final scroll = ScrollController();
  String? warning;
  bool sending = false;
  bool get en => widget.en;
  @override
  void dispose() {
    ctrl.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> post([String? reaction]) async {
    final text = (reaction ?? ctrl.text).trim();
    if (widget.disabled || sending || text.isEmpty) return;
    final mod = MessageModerationService.instance;
    final result = mod.evaluate(text, chatMutedUntil: widget.mutedUntil);
    if (!result.allowed) {
      setState(() => warning = mod.politeWarning(en ? 'en' : 'tr', result));
      return;
    }
    setState(() {
      sending = true;
      warning = null;
    });
    try {
      await widget.onSend(text);
      if (!mounted) return;
      if (reaction == null && ctrl.text.trim() == text) ctrl.clear();
      if (scroll.hasClients) {
        scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => warning = e is FormatException
              ? e.message
              : en
              ? 'Not sent. Check the connection and try again.'
              : 'Gönderilemedi. Bağlantıyı kontrol edip yeniden dene.',
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> chooseSticker() async {
    FocusScope.of(context).unfocus();
    final pick = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .56,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.movie_filter_rounded),
                title: const Text(
                  'Gibi',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  en ? 'Lines & reactions' : 'Replikler ve tepkiler',
                ),
                trailing: const Text('9'),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 155,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: stickers.length,
                  itemBuilder: (_, i) => Material(
                    color: const Color(0xffe4e1f7),
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.pop(ctx, stickers[i]),
                      child: Image.asset(
                        stickerAsset(stickers[i])!,
                        semanticLabel: 'Gibi ${i + 1}',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && pick != null) await post(pick);
  }

  Future<void> undo(String id) async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListTile(
          textColor: Colors.red,
          iconColor: Colors.red,
          leading: const Icon(Icons.undo_rounded),
          title: Text(en ? 'Unsend for everyone' : 'Herkesten sil'),
          subtitle: Text(
            en
                ? 'They may have already seen it.'
                : 'Karşı taraf mesajı görmüş olabilir.',
          ),
          onTap: () => Navigator.pop(ctx, true),
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await widget.onUndo!(id);
    } catch (_) {
      if (mounted) {
        setState(
          () => warning = en ? 'Could not unsend.' : 'Mesaj geri alınamadı.',
        );
      }
    }
  }

  Widget bubble(int index, QuiZappColors c) {
    final list = widget.messages;
    final i = list.length - index - 1, m = list[i];
    final mine = m.isMine;
    bool related(int j) =>
        j >= 0 &&
        j < list.length &&
        list[j].isMine == mine &&
        (list[j].senderId ?? list[j].senderName) ==
            (m.senderId ?? m.senderName) &&
        (m.at == null ||
            list[j].at == null ||
            m.at!.difference(list[j].at!).abs().inMinutes < 5);
    final first = !related(i - 1), last = !related(i + 1);
    const big = Radius.circular(20), small = Radius.circular(6);
    final side = mine ? Colors.white : c.textPrimary;
    final asset = stickerAsset(m.text);
    final invite = widget.onInvite == null ? null : dmInvite(m.text);
    Widget row = Padding(
      key: ValueKey(m.id),
      padding: EdgeInsets.only(top: first ? 10 : 2),
      child: Row(
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine && widget.group)
            SizedBox(
              width: 36,
              child: last
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: CircleAvatar(
                        radius: 15,
                        backgroundColor: const Color(0xffded9ff),
                        child: Text(
                          m.senderName.characters
                              .take(1)
                              .toString()
                              .toUpperCase(),
                          style: const TextStyle(
                            color: Color(0xff403494),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    )
                  : null,
            ),
          Flexible(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .74,
              ),
              padding: const EdgeInsets.fromLTRB(14, 9, 13, 7),
              decoration: BoxDecoration(
                color: mine ? null : c.surfaceMuted,
                gradient: mine
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xff7443df), Color(0xff503bd2)],
                      )
                    : null,
                borderRadius: BorderRadius.only(
                  topLeft: !mine && !first ? small : big,
                  topRight: mine && !first ? small : big,
                  bottomLeft: !mine ? small : big,
                  bottomRight: mine ? small : big,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!mine && widget.group && first)
                    Text(
                      m.senderName,
                      style: TextStyle(
                        color: c.brand,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 10,
                    children: [
                      if (m.removed)
                        Text(
                          mine
                              ? (en
                                    ? 'You unsent a message'
                                    : 'Mesajı geri aldın')
                              : (en
                                    ? 'Unsent a message'
                                    : 'Göndermekten vazgeçti'),
                          style: TextStyle(
                            color: side,
                            fontStyle: FontStyle.italic,
                            fontSize: 13,
                          ),
                        )
                      else if (invite != null)
                        mine
                            ? Text(
                                en
                                    ? 'DM invitation sent'
                                    : 'DM daveti gönderildi',
                                style: TextStyle(color: side),
                              )
                            : TextButton.icon(
                                onPressed: () => widget.onInvite!(invite),
                                icon: const Icon(Icons.forum_outlined),
                                label: Text(
                                  en ? 'Continue in DMs' : 'DM’de devam et',
                                ),
                              )
                      else if (asset != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: ColoredBox(
                            color: const Color(0xffe4e1f7),
                            child: Image.asset(
                              asset,
                              width: 184,
                              height: 184,
                              fit: BoxFit.contain,
                              semanticLabel: 'Gibi',
                            ),
                          ),
                        )
                      else
                        Text(
                          m.text,
                          style: TextStyle(
                            color: side,
                            fontSize:
                                m.text.characters.length == 1 &&
                                    m.text.runes.first > 255
                                ? 29
                                : 15,
                            height: 1.32,
                          ),
                        ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (m.at != null)
                            Text(
                              TimeOfDay.fromDateTime(m.at!).format(context),
                              style: TextStyle(
                                color: mine ? Colors.white70 : c.textSecondary,
                                fontSize: 10,
                              ),
                            ),
                          if (mine && !m.removed && m.status > 0) ...[
                            const SizedBox(width: 4),
                            Tooltip(
                              message: (en
                                  ? ['', 'Sent', 'Delivered', 'Read']
                                  : [
                                      '',
                                      'Gönderildi',
                                      'İletildi',
                                      'Okundu',
                                    ])[m.status],
                              child: Icon(
                                m.status == 1
                                    ? Icons.done_rounded
                                    : Icons.done_all_rounded,
                                size: 17,
                                color: m.status == 3
                                    ? const Color(0xff62faff)
                                    : m.status == 2
                                    ? Colors.white
                                    : Colors.white60,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (mine && !m.removed && widget.onUndo != null) {
      row = GestureDetector(onLongPress: () => undo(m.id), child: row);
    }
    if (!mine && !m.removed && widget.onReport != null) {
      row = GestureDetector(onLongPress: () => widget.onReport!(m), child: row);
    }
    if (!mine && !m.removed && widget.incomingBuilder != null) {
      row = widget.incomingBuilder!(m, row);
    }
    if (!mine && !m.removed && m.status < 3 && widget.onVisible != null) {
      row = VisibilityDetector(
        key: ValueKey('read-${m.id}'),
        onVisibilityChanged: (info) {
          if (mounted &&
              info.visibleFraction > .45 &&
              ModalRoute.of(context)?.isCurrent == true) {
            widget.onVisible?.call(m.id);
          }
        },
        child: row,
      );
    }
    return row;
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context), enabled = !widget.disabled && !sending;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.alphaBlend(const Color(0x107050ff), c.bg), c.bg],
        ),
      ),
      child: Column(
        children: [
          if (widget.notice != null) widget.notice!,
          Expanded(
            child: widget.messages.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          widget.avatar ??
                              CircleAvatar(
                                radius: 29,
                                backgroundColor: c.surfaceMuted,
                                child: Icon(
                                  Icons.forum_rounded,
                                  color: c.brand,
                                  size: 27,
                                ),
                              ),
                          const SizedBox(height: 12),
                          Text(
                            widget.emptyTitle ??
                                (en
                                    ? 'Start the conversation'
                                    : 'İlk mesajı sen yaz'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            en
                                ? 'Say hi or send a reaction.'
                                : 'Selam ver ya da bir emoji gönder.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: scroll,
                    reverse: true,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                    itemCount: widget.messages.length,
                    itemBuilder: (_, i) => bubble(i, c),
                  ),
          ),
          if (warning != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                warning!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.wrong, fontSize: 12),
              ),
            ),
          if (!widget.disabled)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  for (final emoji in [
                    '👋',
                    '😂',
                    '🔥',
                    '👏',
                    '🤯',
                    '💜',
                    'GG!',
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 3,
                      ),
                      child: Material(
                        color: c.surfaceMuted,
                        borderRadius: BorderRadius.circular(22),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(22),
                          onTap: enabled ? () => post(emoji) : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Center(
                              child: Text(
                                emoji,
                                style: TextStyle(
                                  fontSize: 18,
                                  color: c.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    key: ValueKey('${widget.inputKey}_input'),
                    controller: ctrl,
                    enabled: !widget.disabled,
                    minLines: 1,
                    maxLines: 3,
                    maxLength: 500,
                    autocorrect: false,
                    enableSuggestions: false,
                    enableIMEPersonalizedLearning: false,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => post(),
                    style: TextStyle(color: c.textPrimary, fontSize: 15),
                    decoration: InputDecoration(
                      prefixIcon: IconButton(
                        tooltip: en ? 'Stickers' : 'Çıkartmalar',
                        onPressed: enabled ? chooseSticker : null,
                        icon: Icon(
                          Icons.emoji_emotions_outlined,
                          color: c.brand,
                        ),
                      ),
                      filled: true,
                      fillColor: c.surfaceMuted,
                      counterText: '',
                      hintText: en ? 'Message…' : 'Mesaj yaz…',
                      hintStyle: TextStyle(color: c.textSecondary),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 19,
                        vertical: 13,
                      ),
                      border: OutlineInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  key: ValueKey('${widget.inputKey}_send_button'),
                  tooltip: en ? 'Send' : 'Gönder',
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xff6846dc),
                    foregroundColor: Colors.white,
                    fixedSize: const Size.square(48),
                  ),
                  onPressed: enabled ? () => post() : null,
                  icon: sending
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded, size: 21),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
