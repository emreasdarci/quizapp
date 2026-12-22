import '../../core/services/play_mode.dart';
import '../../core/widgets/screen_print.dart';
import '../home/marquee.dart';
import '../social/live_room.dart';
import '../../core/widgets/projection.dart';
import '../../core/widgets/motion.dart';
import '../../core/services/studio.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';
import '../quiz_room/quiz_room_screen.dart';

/// Ozel oda olusturma: 1v1 Duello / Grup Odasi, kategori veya dizi, soru sayisi, joker, kod.
class CreateCustomRoomScreen extends StatefulWidget {
  const CreateCustomRoomScreen({super.key, this.embedded = false});
  final bool embedded;

  @override
  State<CreateCustomRoomScreen> createState() => _CreateCustomRoomScreenState();
}

class _CreateCustomRoomScreenState extends State<CreateCustomRoomScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => widget.embedded;

  String _mode = '1v1_duel';
  bool _byShow = false;
  String? _categoryId;
  String? _showId;
  int _count = 10;
  bool _jokers = true;

  @override
  void initState() {
    super.initState();
    final b = DemoBackend.instance;
    if (b.categories.isNotEmpty) _categoryId = b.categories.first.id;
    if (b.shows.isNotEmpty) _showId = b.shows.first.id;
  }

  void _create() {
    final backend = DemoBackend.instance;
    final key = _byShow ? 'ROOM-$_showId' : 'CAT_$_categoryId';
    if (backend.questionsForRoom(key, limit: 1).isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            backend.language == 'en'
                ? 'No questions left. Choose another pool.'
                : 'Bu seçimin soruları bitti. Başka bir yapım veya kategori seç.',
          ),
        ),
      );
      return;
    }
    final room = DemoBackend.instance.createCustomRoom(
      mode: _mode,
      categoryKey: _byShow ? null : _categoryId,
      showId: _byShow ? _showId : null,
      questionCount: _count,
      jokersEnabled: _jokers,
    );
    final route = MaterialPageRoute<void>(
      builder: (_) => CustomRoomLobbyScreen(roomId: room.roomId),
    );
    if (widget.embedded) {
      Navigator.of(context).push(route);
    } else {
      Navigator.of(context).pushReplacement(route);
    }
  }

  Widget _section(String text) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
    ),
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = QuiZappColors.of(context);
    final b = DemoBackend.instance;
    final en = b.language == 'en';
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        title: StudioTitle(en ? 'Create Custom Room' : 'Özel Oda Kur'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              const SizedBox(height: 10),
              Row(
                children: [
                  _modeCard(
                    '1v1_duel',
                    Icons.compare_arrows_rounded,
                    en ? '1v1 Duel' : '1v1 Düello',
                    en ? '2 players' : '2 oyuncu',
                    c,
                  ),
                  const SizedBox(width: 10),
                  _modeCard(
                    'party_room',
                    Icons.groups_rounded,
                    en ? 'Group Room' : 'Grup Odası',
                    en ? 'up to 12' : '12 oyuncuya kadar',
                    c,
                  ),
                ],
              ),
              _section(en ? 'Content' : 'İçerik'),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text(en ? 'Category' : 'Kategori'),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text(en ? 'Show / Movie' : 'Dizi / Film'),
                  ),
                ],
                selected: {_byShow},
                onSelectionChanged: (s) => setState(() => _byShow = s.first),
              ),
              const SizedBox(height: 10),
              if (!_byShow)
                DropdownButtonFormField<String>(
                  key: const Key('category_picker'),
                  initialValue: _categoryId,
                  isExpanded: true,
                  dropdownColor: c.surface,
                  decoration: _dec(c),
                  items: [
                    for (final cat in b.categories)
                      DropdownMenuItem(
                        value: cat.id,
                        child: Text(
                          en ? cat.nameEn : cat.nameTr,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                )
              else
                DropdownButtonFormField<String>(
                  key: const Key('show_picker'),
                  initialValue: _showId,
                  isExpanded: true,
                  dropdownColor: c.surface,
                  decoration: _dec(c),
                  items: [
                    for (final s in b.shows)
                      DropdownMenuItem(
                        value: s.id,
                        child: Text(
                          en ? s.titleEn : s.titleTr,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _showId = v),
                ),
              _section(en ? 'Question Count' : 'Soru Sayısı'),
              Wrap(
                spacing: 10,
                children: [
                  for (final n in const [5, 10, 15])
                    ChoiceChip(
                      key: Key('count_$n'),
                      label: Text('$n'),
                      selected: _count == n,
                      showCheckmark: false,
                      selectedColor: AppTokens.violet,
                      backgroundColor: c.surface,
                      side: BorderSide(color: _count == n ? c.brand : c.border),
                      labelStyle: TextStyle(
                        color: _count == n ? Colors.white : c.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) {
                        Studio.instance.play(Cue.tap);
                        setState(() => _count = n);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (liveEnabled) ...[
                FilledButton.icon(
                  key: const Key('live_create'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTokens.violet,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    minimumSize: const Size(48, 52),
                  ),
                  onPressed: () {
                    final show = b.shows
                        .where((s) => s.id == _showId)
                        .firstOrNull;
                    final category = b.categories
                        .where((s) => s.id == _categoryId)
                        .firstOrNull;
                    openLive(context, {
                      'op': 'create',
                      'party': _mode == 'party_room',
                      'count': _count,
                      'pool': _byShow ? _showId : _categoryId,
                      'title': _byShow
                          ? (en ? show?.titleEn : show?.titleTr)
                          : (en ? category?.nameEn : category?.nameTr),
                    });
                  },
                  icon: const Icon(Icons.wifi),
                  label: Text(en ? 'Host a live room' : 'Canlı oda kur'),
                ),
                TextButton(
                  onPressed: () => JoinByCodeDialog.show(context),
                  child: Text(en ? 'Join with code' : 'Kodla katıl'),
                ),
                Center(
                  child: Text(
                    en
                        ? 'Text questions · 100 pts per correct answer'
                        : 'Metin soruları · Doğru başına 100 puan',
                    style: TextStyle(color: c.textSecondary, fontSize: 12),
                  ),
                ),
                const Divider(height: 30),
              ],
              ExpansionTile(
                initiallyExpanded: !liveEnabled,
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 12),
                leading: const Icon(Icons.smart_toy_outlined),
                title: Text(en ? 'Practice with a bot' : 'Botla prova yap'),
                children: [
                  SwitchListTile(
                    key: const Key('jokers_switch'),
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: c.brand,
                    title: Text(
                      en ? 'Practice jokers' : 'Provada jokerler',
                      style: TextStyle(color: c.textPrimary),
                    ),
                    subtitle: Text(
                      en
                          ? '50%, Double Dip, Skip, Audience'
                          : '%50, Çift Şans, Pas, Seyirci',
                      style: TextStyle(color: c.textSecondary),
                    ),
                    value: _jokers,
                    onChanged: (v) => setState(() => _jokers = v),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    key: const Key('create_room_button'),
                    onPressed: _create,
                    icon: const Icon(Icons.meeting_room_rounded),
                    label: Text(en ? 'Local practice' : 'Yerel prova'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _dec(QuiZappColors c) => InputDecoration(
    filled: true,
    fillColor: c.surface,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c.border),
    ),
  );

  Widget _modeCard(
    String mode,
    IconData icon,
    String title,
    String sub,
    QuiZappColors c,
  ) {
    final sel = _mode == mode;
    return Expanded(
      child: Semantics(
        selected: sel,
        button: true,
        child: Press(
          child: InkWell(
            key: Key('mode_$mode'),
            onTap: () {
              Studio.instance.play(Cue.tap);
              setState(() => _mode = mode);
            },
            child: AnimatedContainer(
              duration: beat(context, 170),
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(21),
                border: Border.all(
                  color: sel ? amber : Colors.transparent,
                  width: 2,
                ),
              ),
              child: ScreenPrint(
                asset: mode == '1v1_duel'
                    ? 'assets/images/covers/movie_016.jpg'
                    : 'assets/images/covers/movie_047.jpg',
                vertical: true,
                tint: Colors.transparent,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Icon(
                          sel
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: sel ? amber : Colors.white,
                          size: 23,
                        ),
                      ),
                      const SizedBox(height: 34),
                      Text(
                        title,
                        style: posterType.copyWith(
                          fontSize: 23,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sub,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 6 haneli kodla odaya katil.
class JoinByCodeDialog extends StatefulWidget {
  const JoinByCodeDialog({super.key});

  static Future<void> show(BuildContext context) => showDialog<void>(
    context: context,
    builder: (_) => const JoinByCodeDialog(),
  );

  @override
  State<JoinByCodeDialog> createState() => _JoinByCodeDialogState();
}

class _JoinByCodeDialogState extends State<JoinByCodeDialog> {
  final TextEditingController _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _join() {
    final en = DemoBackend.instance.language == 'en';
    try {
      final code = _ctrl.text.trim().toUpperCase();
      if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)) {
        setState(() => _error = en ? 'Enter six characters' : '6 karakter gir');
        return;
      }
      if (liveEnabled && !DemoBackend.instance.hasLocalRoom(code)) {
        final nav = Navigator.of(context);
        nav.pop();
        openLive(nav.overlay!.context, {'op': 'join', 'code': code});
        return;
      }
      final room = DemoBackend.instance.joinRoomByCode(code);
      final nav = Navigator.of(context);
      nav.pop();
      nav.push(
        MaterialPageRoute(
          builder: (_) => CustomRoomLobbyScreen(roomId: room.roomId),
        ),
      );
    } on DemoFunctionsException catch (e) {
      setState(
        () => _error = en
            ? (e.code == 'not-found'
                  ? 'Room not found. Check the 6-character code.'
                  : e.message)
            : e.message,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final en = DemoBackend.instance.language == 'en';
    return AlertDialog(
      backgroundColor: c.surface,
      title: Text(
        en ? 'Join by Code' : 'Kodla Katıl',
        style: TextStyle(color: c.textPrimary),
      ),
      content: TextField(
        key: const Key('join_code_field'),
        controller: _ctrl,
        autofocus: true,
        maxLength: 6,
        textCapitalization: TextCapitalization.characters,
        textAlign: TextAlign.center,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
        ],
        style: const TextStyle(
          fontSize: 26,
          letterSpacing: 6,
          fontWeight: FontWeight.w800,
        ),
        decoration: InputDecoration(hintText: 'ABC123', errorText: _error),
        onSubmitted: (_) => _join(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(en ? 'Cancel' : 'Vazgeç'),
        ),
        FilledButton(
          key: const Key('join_code_submit'),
          onPressed: _join,
          child: Text(en ? 'Join' : 'Katıl'),
        ),
      ],
    );
  }
}

/// Bekleme lobisi: kod paylasma/kopyalama + "Hazir" (isReady).
class CustomRoomLobbyScreen extends StatefulWidget {
  const CustomRoomLobbyScreen({super.key, required this.roomId});
  final String roomId;

  @override
  State<CustomRoomLobbyScreen> createState() => _CustomRoomLobbyScreenState();
}

class _CustomRoomLobbyScreenState extends State<CustomRoomLobbyScreen> {
  Timer? _guestTimer;
  bool _launched = false;

  DemoCustomRoom get _room =>
      DemoBackend.instance.customRoomById(widget.roomId)!;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _guestTimer?.cancel();
    super.dispose();
  }

  void _simulateGuest() {
    if (!mounted ||
        _room.players.length >= _room.maxPlayers ||
        _guestTimer != null) {
      return;
    }
    final g = DemoBackend.instance.addSimulatedGuest(widget.roomId);
    setState(() {});
    _guestTimer = Timer(const Duration(milliseconds: 1500), () {
      _guestTimer = null;
      if (!mounted) return;
      DemoBackend.instance.togglePlayerReady(
        widget.roomId,
        uid: g.uid,
        ready: true,
      );
      setState(() {});
      _maybeLaunch();
    });
  }

  void _toggleReady() {
    DemoBackend.instance.togglePlayerReady(widget.roomId);
    setState(() {});
    _maybeLaunch();
  }

  void _maybeLaunch() {
    final room = _room;
    if (_launched || room.status != 'playing') return;
    _launched = true;
    final roomKey = room.showId != null
        ? 'ROOM-${room.showId!.toUpperCase()}'
        : 'CAT_${room.categoryKey ?? ''}';
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => QuizRoomScreen(
            roomId: roomKey,
            matchId: room.roomId,
            questionCount: room.questionCount,
            jokersEnabled: room.jokersEnabled,
            opponentNames: [
              for (final p in room.players)
                if (p.uid != DemoBackend.instance.currentUser!.uid) p.username,
            ],
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = DemoBackend.instance;
    final en = b.language == 'en';
    final room = _room;
    final me = b.currentUser!;
    final myReady = room.players.firstWhere((p) => p.uid == me.uid).isReady;
    final shareText = en
        ? 'Local practice · ${room.roomCode}'
        : 'Yerel prova · ${room.roomCode}';

    final c = QuiZappColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        title: StudioTitle(en ? 'Waiting Lobby' : 'Bekleme Lobisi'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.gold.withValues(alpha: 0.5)),
                ),
                child: Column(
                  children: [
                    Text(
                      room.mode == '1v1_duel'
                          ? (en ? '⚔️ 1v1 Duel' : '⚔️ 1v1 Düello')
                          : (en ? '🎉 Group Room' : '🎉 Grup Odası'),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (networkPreview)
                      SelectableText(
                        room.roomCode,
                        key: const Key('room_code_text'),
                        style: TextStyle(
                          fontSize: 40,
                          letterSpacing: 8,
                          fontWeight: FontWeight.w900,
                          color: c.gold,
                        ),
                      ),
                    Text(
                      '${room.questionCount} ${en ? 'questions' : 'soru'} • ${room.jokersEnabled ? (en ? 'Jokers on' : 'Joker açık') : (en ? 'Jokers off' : 'Joker kapalı')}',
                      style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    if (networkPreview)
                      Wrap(
                        spacing: 10,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('copy_code_button'),
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: room.roomCode),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    en ? 'Code copied' : 'Kod kopyalandı',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            label: Text(en ? 'Copy' : 'Kopyala'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('share_code_button'),
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: shareText),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    en
                                        ? 'Invite message copied'
                                        : 'Davet mesajı kopyalandı',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.share_rounded, size: 18),
                            label: Text(en ? 'Share' : 'Paylaş'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '${en ? 'Players' : 'Oyuncular'} (${room.players.length}/${room.maxPlayers})',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              for (final p in room.players)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.isReady ? c.correct : c.border),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.person_rounded, color: c.textSecondary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          p.uid == me.uid
                              ? '${p.username} (${en ? 'You' : 'Sen'})'
                              : p.username,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        p.isReady
                            ? (en ? 'Ready ✓' : 'Hazır ✓')
                            : (en ? 'Waiting…' : 'Bekliyor…'),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: p.isReady ? c.correct : c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              if (room.status == 'waiting' &&
                  room.players.length < room.maxPlayers)
                OutlinedButton.icon(
                  onPressed: _guestTimer == null ? _simulateGuest : null,
                  icon: const Icon(Icons.smart_toy_outlined),
                  label: Text(en ? 'Add practice bot' : 'Prova botu ekle'),
                ),
              Text(
                en
                    ? 'Add a bot and tap Ready to play on this device.'
                    : 'Bu cihazda oynamak için bot ekle ve hazır olduğunu belirt.',
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('ready_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: myReady ? c.correct : c.brand,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                onPressed: _launched ? null : _toggleReady,
                icon: Icon(
                  myReady ? Icons.check_circle_rounded : Icons.flag_rounded,
                ),
                label: Text(
                  myReady
                      ? (en ? 'Ready (tap to undo)' : 'Hazırsın (geri al)')
                      : 'Hazır',
                ),
              ),
              if (room.status == 'playing')
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    en
                        ? 'Everyone is ready — starting…'
                        : 'Herkes hazır — başlıyor…',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: c.gold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
