import '../../core/services/play_mode.dart';
import '../../core/widgets/projection.dart';
import 'dart:async';
import '../social/live_room.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';
import '../quiz_room/quiz_room_screen.dart';

class EventsHubScreen extends StatefulWidget {
  const EventsHubScreen({super.key});

  @override
  State<EventsHubScreen> createState() => _EventsHubScreenState();
}

class _EventsHubScreenState extends State<EventsHubScreen> {
  late final Timer _refresh;
  @override
  void initState() {
    super.initState();
    DemoBackend.instance.restoreEvents().then(
      (_) {
        if (mounted) setState(() {});
      },
      onError: (Object e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Yerel etkinlikler okunamadı.')),
          );
        }
      },
    );
    _refresh = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
  }

  final TextEditingController _codeCtrl = TextEditingController();

  @override
  void dispose() {
    _refresh.cancel();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _joinByCode() {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.isEmpty) return;
    final ev = DemoBackend.instance.findEventByCode(code);
    if (liveEnabled && ev == null && RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)) {
      openLive(context, {'op': 'join', 'code': code});
      return;
    }
    if (ev == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            DemoBackend.instance.language == 'en'
                ? 'Event code not found or already deleted: $code'
                : 'Etkinlik davet kodu bulunamadı veya silindi: $code',
          ),
        ),
      );
      return;
    }
    if (ev.isEntryClosed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.wrong,
          content: Text(
            DemoBackend.instance.language == 'en'
                ? 'Event time has ended — room entry is closed.'
                : 'Etkinlik zamanı geçtiği için odaya giriş kapatıldı.',
          ),
        ),
      );
      return;
    }
    _openEventRoom(ev);
  }

  void _openEventRoom(DemoSocialEvent ev) async {
    if (ev.upcoming) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(ev.scheduledAtLabel)));
      return;
    }
    if (ev.isEntryClosed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTokens.wrong,
          content: Text(
            DemoBackend.instance.language == 'en'
                ? 'Event time has ended — room entry is closed.'
                : 'Etkinlik zamanı geçtiği için odaya giriş kapatıldı.',
          ),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuizRoomScreen(
          roomId: 'EVENT_${ev.id}',
          questionCount: ev.customQuestions.length,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openCreateEventSheet() async {
    final created = await showModalBottomSheet<DemoSocialEvent>(
      context: context,
      isScrollControlled: true,
      backgroundColor: QuiZappColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const _CreateEventSheet(),
    );
    if (created != null && mounted) {
      setState(() {});
      final saved = await DemoBackend.instance.saveEvents().catchError(
        (Object _) => false,
      );
      if (!mounted) return;
      if (!saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Etkinlik bu oturumda kullanılabilir. Cihaza kaydedilemedi.',
            ),
          ),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            DemoBackend.instance.language == 'en'
                ? 'Event created! Local code: ${created.inviteCode}'
                : 'Etkinlik oluşturuldu! Yerel kod: ${created.inviteCode}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final backend = DemoBackend.instance;
    backend.purgeExpiredEvents();
    final lang = backend.language;
    final events = backend.events;

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        title: StudioTitle(
          lang == 'en' ? 'Social Events & Meetups' : 'Etkinlikler & Buluşmalar',
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _openCreateEventSheet,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(lang == 'en' ? 'Create Event' : 'Etkinlik Oluştur'),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Davet Kodu ile Katil Karti
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.brand.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lang == 'en'
                          ? 'Company Events, Reunions & Watch Parties'
                          : 'Şirket Etkinlikleri, Lise Buluşmaları & Arkadaş Geceleri',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      !liveEnabled
                          ? (lang == 'en'
                                ? 'Write your questions and schedule a quiz on this device.'
                                : 'Sorularını yaz ve bu cihazda oynayacağın yarışmanın saatini seç.')
                          : lang == 'en'
                          ? 'Save your questions here. Host live at the scheduled time to get a shareable code. Practice codes are local.'
                          : 'Sorularını hazırla. Etkinlik saati geldiğinde canlı oda açıp yeni oda kodunu paylaş. Prova kodu sadece bu cihazda çalışır.',
                      style: TextStyle(fontSize: 13, color: c.textSecondary),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _codeCtrl,
                            textCapitalization: TextCapitalization.characters,
                            style: TextStyle(color: c.textPrimary),
                            decoration: InputDecoration(
                              hintText: lang == 'en'
                                  ? 'Enter invite code'
                                  : 'Davet kodu gir',
                              hintStyle: TextStyle(color: c.textSecondary),
                              filled: true,
                              fillColor: c.surfaceMuted,
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: c.border),
                              ),
                            ),
                            onSubmitted: (_) => _joinByCode(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTokens.violet,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                          ),
                          onPressed: _joinByCode,
                          child: Text(lang == 'en' ? 'Join' : 'Katıl'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text(
                lang == 'en'
                    ? 'Scheduled & Active Events'
                    : 'Planlanmış & Aktif Etkinlikler',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              ...events.map(
                (ev) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (ev.poolTitle != null &&
                                ev.poolTitle!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: c.surfaceMuted,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: c.border),
                                ),
                                child: Text(
                                  ev.poolTitle!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                            if (ev.hostIsPartner)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: c.gold.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  lang == 'en'
                                      ? 'Partner'
                                      : 'Anlaşmalı Kurum',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: c.gold,
                                  ),
                                ),
                              ),

                            Icon(
                              Icons.schedule_rounded,
                              size: 14,
                              color: c.gold,
                            ),

                            Align(
                              widthFactor: 1,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                ev.scheduledAtLabel,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: c.textSecondary,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                Clipboard.setData(
                                  ClipboardData(text: ev.inviteCode),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Yerel kod kopyalandı: ${ev.inviteCode}',
                                    ),
                                  ),
                                );
                              },
                              child: Chip(
                                avatar: const Icon(
                                  Icons.copy_rounded,
                                  size: 14,
                                ),
                                label: Text(
                                  ev.inviteCode,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          ev.title,
                          style: TextStyle(
                            fontSize: 19,
                            fontFamily: 'DM',
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${ev.hostName} • ${ev.customQuestions.length} ${ev.usesCustomQuestions ? (lang == 'en' ? 'custom questions' : 'özel soru') : (lang == 'en' ? 'curated questions' : 'hazır soru')} • ${ev.participantsCount} ${lang == 'en' ? 'invited' : 'katılımcı'}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: c.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              widthFactor: 1,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                ev.isEntryClosed
                                    ? (lang == 'en'
                                          ? 'Closed • Auto-deletes in ${ev.daysLeftUntilDeletion}d'
                                          : 'Giriş Kapalı • ${ev.daysLeftUntilDeletion} gün sonra silinecek')
                                    : (lang == 'en'
                                          ? 'Auto-deletes 5 days after end'
                                          : 'Bitişten 5 gün sonra otomatik silinir'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: ev.isEntryClosed
                                      ? c.wrong
                                      : c.textSecondary,
                                ),
                              ),
                            ),

                            if (liveEnabled &&
                                !ev.upcoming &&
                                !ev.isEntryClosed)
                              OutlinedButton.icon(
                                onPressed: () => openLive(
                                  context,
                                  ev.usesCustomQuestions || ev.poolKey == null
                                      ? {
                                          'op': 'create',
                                          'party': true,
                                          'title': ev.title,
                                          'custom': [
                                            for (final q in ev.customQuestions)
                                              {
                                                'text': q.textTr,
                                                'opts': q.optionsTr,
                                                'key': backend
                                                    .getRevealCorrectIndex(
                                                      q.id,
                                                    ),
                                              },
                                          ],
                                        }
                                      : {
                                          'op': 'create',
                                          'party': true,
                                          'title': ev.title,
                                          'pool': ev.poolKey,
                                          'count': ev.customQuestions.length
                                              .clamp(
                                                1,
                                                DemoBackend.maxEventQuestions,
                                              ),
                                        },
                                ),
                                icon: const Icon(Icons.wifi),
                                label: Text(
                                  lang == 'en'
                                      ? 'Host live & get room code'
                                      : 'Canlı başlat ve oda kodu al',
                                ),
                              ),
                            FilledButton.icon(
                              style: ev.isEntryClosed
                                  ? FilledButton.styleFrom(
                                      backgroundColor: c.surfaceMuted,
                                      foregroundColor: c.textSecondary,
                                    )
                                  : null,
                              onPressed: ev.isEntryClosed || ev.upcoming
                                  ? null
                                  : () => _openEventRoom(ev),
                              icon: Icon(
                                ev.isEntryClosed
                                    ? Icons.lock_clock_rounded
                                    : Icons.play_arrow_rounded,
                                size: 18,
                              ),
                              label: Text(
                                ev.isEntryClosed
                                    ? (lang == 'en'
                                          ? 'Event Ended'
                                          : 'Süresi Doldu')
                                    : ev.upcoming
                                    ? (lang == 'en'
                                          ? 'Scheduled'
                                          : 'Henüz başlamadı')
                                    : (lang == 'en'
                                          ? 'Local practice'
                                          : 'Yerel prova'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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

class _CreateEventSheet extends StatefulWidget {
  const _CreateEventSheet();

  @override
  State<_CreateEventSheet> createState() => _CreateEventSheetState();
}

class _CreateEventSheetState extends State<_CreateEventSheet> {
  final _titleCtrl = TextEditingController();
  final _scheduleCtrl = TextEditingController(text: 'Şimdi');
  DateTime? start;
  String? warning;
  Future<void> chooseTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: start ?? now,
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        start ?? now.add(const Duration(minutes: 15)),
      ),
    );
    if (time == null || !mounted) return;
    final value = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!value.isAfter(DateTime.now())) {
      setState(() => warning = 'Gelecek bir saat seç.');
      return;
    }
    setState(() {
      warning = null;
      start = value;
      _scheduleCtrl.text = value.toString().substring(0, 16);
    });
  }

  String _eventType = 'Şirket Etkinliği';
  String _poolType = 'category'; // 'category' | 'show'
  String? _poolKey;
  String? _poolTitle;
  bool _useCustomQuestions = false;
  int _questionCount = 10;

  @override
  void initState() {
    super.initState();
    final b = DemoBackend.instance;
    if (b.categories.isNotEmpty) {
      _poolType = 'category';
      _poolKey = b.categories.first.id;
      _poolTitle = b.language == 'en'
          ? b.categories.first.nameEn
          : b.categories.first.nameTr;
    }
    _useCustomQuestions = b.canAuthorCustomEventQuestions;
  }

  Future<void> _pickPool() async {
    final b = DemoBackend.instance;
    final en = b.language == 'en';
    final searchCtrl = TextEditingController();
    int tab = _poolType == 'show' ? 1 : 0;
    final picked =
        await showModalBottomSheet<({String type, String key, String title})>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          backgroundColor: QuiZappColors.of(context).surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, refresh) {
              final q = searchCtrl.text.trim().toLowerCase();
              final cats = b.categories
                  .where(
                    (cat) =>
                        q.isEmpty ||
                        cat.nameTr.toLowerCase().contains(q) ||
                        cat.nameEn.toLowerCase().contains(q),
                  )
                  .toList();
              final shows = b.shows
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
                        en
                            ? 'Select Title or Category'
                            : 'Etkinlik için Yapım / Kategori Seç',
                        style: const TextStyle(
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
                            label: Text(en ? 'Categories' : 'Kategoriler'),
                          ),
                          ButtonSegment(
                            value: 1,
                            label: Text(en ? 'Titles' : 'Yapımlar'),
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
                          hintText: en
                              ? 'Search title or category…'
                              : 'Yapım veya kategori ara…',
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
                                  title: Text(label),
                                  onTap: () => Navigator.pop(ctx, (
                                    type: 'category',
                                    key: cat.id,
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
                                  title: Text(label),
                                  subtitle: Text(sh.year),
                                  onTap: () => Navigator.pop(ctx, (
                                    type: 'show',
                                    key: sh.id,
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
          ),
        );
    searchCtrl.dispose();
    if (picked == null || !mounted) return;
    setState(() {
      _poolType = picked.type;
      _poolKey = picked.key;
      _poolTitle = picked.title;
      warning = null;
    });
  }

  final _qTextCtrl = TextEditingController();
  final _optACtrl = TextEditingController();
  final _optBCtrl = TextEditingController();
  final _optCCtrl = TextEditingController();
  final _optDCtrl = TextEditingController();
  int _correctIndex = 0;

  final List<({String text, List<String> options, int correctIndex})>
  _draftQuestions = [];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _scheduleCtrl.dispose();
    _qTextCtrl.dispose();
    _optACtrl.dispose();
    _optBCtrl.dispose();
    _optCCtrl.dispose();
    _optDCtrl.dispose();
    super.dispose();
  }

  void _addDraftQuestion() {
    final q = _qTextCtrl.text.trim();
    final opts = [
      _optACtrl.text.trim(),
      _optBCtrl.text.trim(),
      _optCCtrl.text.trim(),
      _optDCtrl.text.trim(),
    ];
    if (q.isEmpty ||
        q.length > 300 ||
        opts.any((o) => o.isEmpty || o.length > 120) ||
        opts.map((o) => o.toLowerCase()).toSet().length != 4 ||
        _draftQuestions.length >= _questionCount ||
        _draftQuestions.any(
          (item) => item.text.toLowerCase() == q.toLowerCase(),
        )) {
      setState(
        () => warning = _draftQuestions.length >= _questionCount
            ? 'Belirlediğin $_questionCount soru sayısına ulaştın. Daha fazla eklemek için soru sayısını artır.'
            : 'Farklı bir soru (en fazla 300 karakter) ve 4 farklı şık (120 karakter) gir.',
      );
      return;
    }
    setState(() {
      warning = null;
      _draftQuestions.add((
        text: q,
        options: opts,
        correctIndex: _correctIndex,
      ));
      _qTextCtrl.clear();
      _optACtrl.clear();
      _optBCtrl.clear();
      _optCCtrl.clear();
      _optDCtrl.clear();
      _correctIndex = 0;
    });
  }

  void _saveEvent() {
    final b = DemoBackend.instance;
    final title = _titleCtrl.text.trim();
    if (title.isEmpty || title.length > 100) {
      setState(
        () => warning = 'Başlık (en fazla 100 karakter) gerekli.',
      );
      return;
    }
    if (_poolKey == null || _poolKey!.isEmpty) {
      setState(
        () => warning = 'Lütfen etkinlik için bir yapım veya kategori seç.',
      );
      return;
    }
    if (start != null && !start!.isAfter(DateTime.now())) {
      setState(() => warning = 'Başlangıç saati geçmiş. Yeni bir saat seç.');
      return;
    }
    if (_useCustomQuestions) {
      if (!b.canAuthorCustomEventQuestions) {
        setState(
          () => warning =
              'Kendi sorularını üretmek için Anlaşmalı Kurum onayı veya Yıldız ligi (2000+ RP) gerekir.',
        );
        return;
      }
      if (_draftQuestions.isEmpty) {
        setState(() => warning = 'En az bir özel soru eklemelisin.');
        return;
      }
      if (_draftQuestions.length != _questionCount) {
        setState(
          () => warning =
              'Seçtiğin soru sayısı $_questionCount, eklenen ${_draftQuestions.length}. Kalan soruları ekle veya soru sayısını ${_draftQuestions.length} olarak güncelle.',
        );
        return;
      }
      if ([
        _qTextCtrl,
        _optACtrl,
        _optBCtrl,
        _optCCtrl,
        _optDCtrl,
      ].any((field) => field.text.trim().isNotEmpty)) {
        setState(
          () => warning =
              'Kaydetmeden önce açık soruyu ekle veya alanları temizle.',
        );
        return;
      }
    }
    try {
      final ev = b.createCustomEvent(
        title: title,
        eventType: _eventType,
        startsAt: start,
        scheduledAtLabel: _scheduleCtrl.text.trim().isEmpty
            ? 'Şimdi'
            : _scheduleCtrl.text.trim(),
        poolType: _poolType,
        poolKey: _poolKey,
        poolTitle: _poolTitle,
        usesCustomQuestions: _useCustomQuestions,
        readyQuestionCount: _questionCount,
        draftQuestions: _useCustomQuestions ? _draftQuestions : const [],
      );
      Navigator.of(context).pop(ev);
    } on DemoFunctionsException catch (e) {
      setState(() => warning = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.82,
        child: ListView(
          children: [
            const Text(
              'Yeni Etkinlik & Özel Quiz Oluştur',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Etkinlik Adı (örn. Lise 2016 Buluşması)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Column(
              children: [
                SizedBox(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _eventType,
                    decoration: const InputDecoration(
                      labelText: 'Etkinlik Türü',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'Şirket Etkinliği',
                        child: Text('Şirket Etkinliği'),
                      ),
                      DropdownMenuItem(
                        value: 'Lise Buluşması',
                        child: Text('Lise Buluşması'),
                      ),
                      DropdownMenuItem(
                        value: 'Arkadaş Grubu',
                        child: Text('Arkadaş Grubu'),
                      ),
                      DropdownMenuItem(
                        value: 'Topluluk Gecesi',
                        child: Text('Topluluk Gecesi'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _eventType = v);
                    },
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  child: TextField(
                    controller: _scheduleCtrl,
                    readOnly: true,
                    onTap: chooseTime,
                    decoration: InputDecoration(
                      suffixIcon: start == null
                          ? null
                          : IconButton(
                              onPressed: () => setState(() {
                                start = null;
                                _scheduleCtrl.text = 'Şimdi';
                                warning = null;
                              }),
                              icon: const Icon(Icons.clear),
                            ),
                      labelText: 'Tarih / Saat',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Builder(
              builder: (ctx) {
                final b = DemoBackend.instance;
                final c = QuiZappColors.of(ctx);
                final u = b.currentUser;
                final canCustom = b.canAuthorCustomEventQuestions;
                final rp = u?.rankPoints ?? 0;
                final minRp = DemoBackend.customQuestionMinRp;
                final progress = (rp / minRp).clamp(0.0, 1.0);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '1) Yapım / Kategori Seçimi',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _pickPool,
                      icon: Icon(
                        _poolType == 'show'
                            ? Icons.movie_outlined
                            : Icons.category_outlined,
                      ),
                      label: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _poolTitle == null
                              ? 'Yapım veya kategori seç…'
                              : '${_poolType == 'show' ? 'Yapım' : 'Kategori'}: $_poolTitle',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      '2) Soru Kaynağı',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<bool>(
                      segments: [
                        const ButtonSegment(
                          value: false,
                          icon: Icon(Icons.auto_awesome_outlined, size: 17),
                          label: Text('Hazır Havuz'),
                        ),
                        ButtonSegment(
                          value: true,
                          icon: Icon(
                            canCustom
                                ? Icons.edit_note_rounded
                                : Icons.lock_outline_rounded,
                            size: 17,
                          ),
                          label: const Text('Kendi Sorularım'),
                        ),
                      ],
                      selected: {_useCustomQuestions},
                      onSelectionChanged: (s) {
                        final wantCustom = s.first;
                        if (wantCustom && !canCustom) {
                          setState(() {
                            warning =
                                'Kendi sorularını üretmek için Anlaşmalı Kurum onayı veya Yıldız ligi ($minRp RP) gerekir.';
                          });
                          return;
                        }
                        setState(() {
                          _useCustomQuestions = wantCustom;
                          warning = null;
                        });
                      },
                    ),
                    if (!canCustom) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: c.surfaceMuted,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: c.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.lock_rounded, size: 16, color: c.gold),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'Özel Soru Üretme Yetkisi Kilitli',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Bu özellik yalnızca Anlaşmalı Kurumlara ve evde seviye artırıp Yıldız ligine ($minRp+ RP) ulaşan oyunculara açıktır.',
                              style: TextStyle(
                                fontSize: 12,
                                color: c.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: progress,
                              minHeight: 6,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Mevcut seviyen: ${u?.league ?? 'Figüran'} ($rp / $minRp RP)',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (u?.isPartnerOrganizer == true) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Anlaşmalı Kurum yetkisi aktif${u?.partnerName != null ? ' (${u!.partnerName})' : ''} — seçtiğin yapım/kategori için kendi sorularını üretebilirsin.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: c.gold,
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 8),
                      Text(
                        '${u?.league} ($rp RP) yetkisi aktif — seçtiğin yapım/kategori için kendi sorularını üretebilirsin.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: c.correct,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Text(
                      '3) Etkinlik Soru Sayısı',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final preset in const [5, 10, 15, 20, 30, 50])
                          ChoiceChip(
                            label: Text('$preset'),
                            selected: _questionCount == preset,
                            onSelected: (_) {
                              final minAllowed = _useCustomQuestions &&
                                      _draftQuestions.isNotEmpty
                                  ? _draftQuestions.length
                                  : 1;
                              setState(() {
                                _questionCount = preset < minAllowed
                                    ? minAllowed
                                    : preset;
                                warning = null;
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        IconButton.outlined(
                          tooltip: 'Azalt',
                          onPressed: _questionCount >
                                  (_useCustomQuestions &&
                                          _draftQuestions.isNotEmpty
                                      ? _draftQuestions.length
                                      : 1)
                              ? () => setState(() {
                                    _questionCount--;
                                    warning = null;
                                  })
                              : null,
                          icon: const Icon(Icons.remove_rounded, size: 18),
                        ),
                        Expanded(
                          child: Slider(
                            value: _questionCount.toDouble(),
                            min: 1,
                            max: DemoBackend.maxEventQuestions.toDouble(),
                            divisions: DemoBackend.maxEventQuestions - 1,
                            label: '$_questionCount soru',
                            onChanged: (v) {
                              final next = v.round();
                              final minAllowed = _useCustomQuestions &&
                                      _draftQuestions.isNotEmpty
                                  ? _draftQuestions.length
                                  : 1;
                              setState(() {
                                _questionCount = next < minAllowed
                                    ? minAllowed
                                    : next;
                                warning = null;
                              });
                            },
                          ),
                        ),
                        IconButton.outlined(
                          tooltip: 'Artır',
                          onPressed:
                              _questionCount < DemoBackend.maxEventQuestions
                              ? () => setState(() {
                                    _questionCount++;
                                    warning = null;
                                  })
                              : null,
                          icon: const Icon(Icons.add_rounded, size: 18),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$_questionCount',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      _useCustomQuestions
                          ? 'Hedef: $_questionCount özel soru (eklenen: ${_draftQuestions.length} / $_questionCount)'
                          : 'Hazır havuzdan $_questionCount soru seçilecek (maks. ${DemoBackend.maxEventQuestions}).',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: c.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                );
              },
            ),
            if (_useCustomQuestions) ...[
            const SizedBox(height: 14),
            Text(
              'Özel Soru & Cevap Anahtarı Ekle (${_draftQuestions.length} / $_questionCount)',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _qTextCtrl,
              decoration: const InputDecoration(
                labelText: 'Soru Metni',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _optACtrl,
                    decoration: const InputDecoration(
                      labelText: 'A Şıkkı',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _optBCtrl,
                    decoration: const InputDecoration(
                      labelText: 'B Şıkkı',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _optCCtrl,
                    decoration: const InputDecoration(
                      labelText: 'C Şıkkı',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _optDCtrl,
                    decoration: const InputDecoration(
                      labelText: 'D Şıkkı',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Doğru cevap', style: TextStyle(fontSize: 13)),
                const SizedBox(height: 6),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(EdgeInsets.zero),
                  ),
                  segments: const [
                    ButtonSegment(value: 0, label: Text('A')),
                    ButtonSegment(value: 1, label: Text('B')),
                    ButtonSegment(value: 2, label: Text('C')),
                    ButtonSegment(value: 3, label: Text('D')),
                  ],
                  selected: {_correctIndex},
                  onSelectionChanged: (s) =>
                      setState(() => _correctIndex = s.first),
                ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _addDraftQuestion,
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('Soruyu Etkinliğe Ekle'),
            ),
            if (_draftQuestions.isNotEmpty) ...[
              const SizedBox(height: 10),
              ..._draftQuestions.asMap().entries.map(
                (e) => ListTile(
                  dense: true,
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () =>
                        setState(() => _draftQuestions.removeAt(e.key)),
                  ),
                  leading: CircleAvatar(
                    radius: 12,
                    child: Text('${e.key + 1}'),
                  ),
                  title: Text(
                    e.value.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    'Doğru Cevap: ${String.fromCharCode(65 + e.value.correctIndex)}',
                  ),
                ),
              ),
            ],
            ],
            const SizedBox(height: 16),
            if (warning != null)
              Text(
                warning!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton.icon(
              onPressed: _saveEvent,
              icon: const Icon(Icons.event_available_rounded),
              label: const Text('Etkinliği bu cihazda kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}
