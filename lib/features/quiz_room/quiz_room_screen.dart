import '../../core/services/play_mode.dart';
import '../social/match_chat_drawer.dart';
import '../../core/widgets/projection.dart';
import '../../core/services/studio.dart';
import '../../core/widgets/motion.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/l10n/app_translations.dart';
import '../../core/services/demo_backend.dart';
import '../../core/services/rewarded_ad_service.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/swipe_nav_scaffold.dart';
import '../../core/widgets/tactile_button.dart';
import 'joker_bar_widget.dart';
import 'match_result_sheet.dart';

enum _Phase { questionActive, reveal, finished }

class QuizRoomScreen extends StatefulWidget {
  const QuizRoomScreen({
    super.key,
    required this.roomId,
    this.matchId,
    this.questionCount,
    this.jokersEnabled = true,
    this.opponentNames,
  });

  final String roomId;
  final String? matchId;
  final int? questionCount;
  final bool jokersEnabled;
  final List<String>? opponentNames;

  @override
  State<QuizRoomScreen> createState() => _QuizRoomScreenState();
}

class _QuizRoomScreenState extends State<QuizRoomScreen> {
  static const int _questionDurationMs = 15000;

  final List<DemoChatMessage> _messages = [];
  late final List<DemoPlayer> _players;
  late final List<DemoQuestion> _roomQuestions;

  Timer? _timer;
  int _roundIndex = 0;
  _Phase _phase = _Phase.questionActive;
  int _remainingMs = _questionDurationMs;
  int? _selectedIndex;
  int? _revealedCorrectIndex;
  String? _lastFeedback;

  // Per-question joker state
  Set<int> _eliminated = {};
  List<int>? _audience;
  bool _doubleDipArmed = false;
  final Set<int> _wrongGuesses = {};
  final Set<String> _usedJokersThisQuestion = {};
  DemoMatchResult? _matchResult;
  late final String _matchId;
  final _clock = ValueNotifier<int>(_questionDurationMs);

  String _t(String key) =>
      AppTranslations.instance.t(DemoBackend.instance.language, key);

  String _readableRoomTitle(String lang) {
    final isEn = lang == 'en';
    if (widget.opponentNames != null && widget.opponentNames!.length == 1) {
      return isEn ? 'Bot duel' : 'Bot düellosu';
    }
    final lower = widget.roomId.toLowerCase();
    if (lower.startsWith('event_')) {
      final ev = DemoBackend.instance.findEventById(widget.roomId.substring(6));
      if (ev != null) return ev.title;
    }
    if (lower.startsWith('cat_')) {
      final catKey = lower.substring(4);
      for (final c in DemoBackend.instance.categories) {
        if (c.id.toLowerCase() == catKey) {
          return isEn ? c.nameEn : c.nameTr;
        }
      }
    }
    final raw = widget.roomId.replaceFirst(
      RegExp(r'^ROOM[-_]?', caseSensitive: false),
      '',
    );
    for (final s in DemoBackend.instance.shows) {
      if (s.id.toLowerCase() == raw.toLowerCase()) {
        return isEn ? s.titleEn : s.titleTr;
      }
    }
    return isEn ? 'Bot duel' : 'Bot düellosu';
  }

  @override
  void initState() {
    super.initState();
    final backend = DemoBackend.instance;
    final me = backend.currentUser!;
    _matchId =
        widget.matchId ??
        'match_${widget.roomId}_${DateTime.now().millisecondsSinceEpoch}';
    _roomQuestions = backend.questionsForRoom(
      widget.roomId,
      limit: widget.questionCount ?? 10,
    );

    final oppNames = widget.opponentNames;
    if (oppNames != null && oppNames.isNotEmpty) {
      _players = [
        DemoPlayer(uid: me.uid, username: me.username),
        for (var i = 0; i < oppNames.length; i++)
          DemoPlayer(uid: 'opp_$i', username: oppNames[i]),
      ];
    } else {
      _players = [
        DemoPlayer(uid: me.uid, username: me.username),
        DemoPlayer(uid: 'bot_1', username: 'Sinefil'),
      ];
    }

    if (_roomQuestions.isNotEmpty) _startRound();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _clock.dispose();
    Studio.instance.stopClue();

    super.dispose();
  }

  DemoQuestion get _currentQ => _roomQuestions[_roundIndex];

  void _startRound() {
    _timer?.cancel();
    setState(() {
      _phase = _Phase.questionActive;
      _remainingMs = _questionDurationMs;
      _selectedIndex = null;
      _revealedCorrectIndex = null;
      _lastFeedback = null;
      _eliminated = {};
      _audience = null;
      _doubleDipArmed = false;
      _wrongGuesses.clear();
      _usedJokersThisQuestion.clear();
      _clock.value = _questionDurationMs;
      Studio.instance.stopClue();
    });

    _timer = Timer.periodic(const Duration(milliseconds: 100), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_phase != _Phase.questionActive) {
        t.cancel();
        return;
      }
      final oldSecond = (_remainingMs / 1000).ceil();
      _remainingMs = (_questionDurationMs - t.tick * 100).clamp(
        0,
        _questionDurationMs,
      );
      _clock.value = _remainingMs;
      final seconds = (_remainingMs / 1000).ceil();
      if (seconds != oldSecond && seconds > 0 && seconds <= 4) {
        Studio.instance.play(seconds.isEven ? Cue.tick : Cue.tock);
      }
      if (_remainingMs <= 0) {
        t.cancel();
        _revealRound(timedOut: true);
      }
    });
  }

  void _submitAnswer(int optionIndex) {
    if (_phase != _Phase.questionActive) return;
    if (_eliminated.contains(optionIndex) ||
        _wrongGuesses.contains(optionIndex)) {
      return;
    }
    final backend = DemoBackend.instance;
    final lang = backend.language;
    final isCorrect =
        backend.getRevealCorrectIndex(_currentQ.id) == optionIndex;

    if (!isCorrect && _doubleDipArmed) {
      Studio.instance.stopClue();
      Studio.instance.play(Cue.wrong);
      AppHaptics.wrong();
      setState(() {
        _doubleDipArmed = false;
        _wrongGuesses.add(optionIndex);
        _lastFeedback = lang == 'en'
            ? '2nd Chance active! Pick another option.'
            : 'Çift Şans aktif! Bir tahmin hakkın daha var.';
      });
      return;
    }

    _timer?.cancel();
    setState(() {
      _selectedIndex = optionIndex;
    });
    _revealRound(timedOut: false);
  }

  void _revealRound({required bool timedOut}) {
    final backend = DemoBackend.instance;
    final lang = backend.language;
    final me = _players.first;
    int correctIdx;
    bool isCorrect = false;
    int earned = 0;

    if (!timedOut && _selectedIndex != null) {
      final res = backend.submitAnswer(
        questionId: _currentQ.id,
        selectedIndex: _selectedIndex!,
        remainingMs: _remainingMs,
        durationMs: _questionDurationMs,
        currentStreak: me.streak,
      );
      correctIdx = res.correctIndex;
      isCorrect = res.isCorrect;
      earned = res.earnedPoints;
    } else {
      correctIdx = backend.getRevealCorrectIndex(_currentQ.id);
    }

    if (isCorrect) {
      AppHaptics.correct();
      me.streak += 1;
      Studio.instance.stopClue();
      Studio.instance.play(me.streak > 1 ? Cue.combo : Cue.correct);
      me.score += earned;
      _lastFeedback = lang == 'en'
          ? 'Correct! +$earned pts'
          : 'Doğru! +$earned puan';
    } else {
      Studio.instance.stopClue();
      Studio.instance.play(Cue.wrong);
      AppHaptics.wrong();
      me.streak = 0;
      _lastFeedback = timedOut
          ? _t('room.time_up')
          : (lang == 'en' ? 'Wrong answer' : 'Yanlış cevap');
    }

    // Simulate opponent answer
    for (var i = 1; i < _players.length; i++) {
      if ((_roundIndex + i) % 3 != 0) {
        _players[i].score += 90 + ((_roundIndex * 11) % 45);
      }
    }

    setState(() {
      _phase = _Phase.reveal;
      _revealedCorrectIndex = correctIdx;
    });
  }

  void _nextRound() {
    if (_roundIndex + 1 < _roomQuestions.length) {
      setState(() => _roundIndex += 1);
      _startRound();
    } else {
      _finishMatch();
    }
  }

  void _finishMatch() {
    _timer?.cancel();
    final backend = DemoBackend.instance;
    final sorted = List<DemoPlayer>.from(_players)
      ..sort((a, b) => b.score.compareTo(a.score));
    final myPlacement =
        sorted.indexWhere((p) => p.uid == backend.currentUser!.uid) + 1;
    final result = backend.finalizeMatchAndRank(
      roomId: _matchId,
      score: _players.first.score,
      placement: myPlacement,
      totalPlayers: _players.length,
      winnerName: sorted.first.username,
    );

    setState(() {
      _phase = _Phase.finished;
      _matchResult = result;
    });

    if (mounted) {
      Studio.instance.stopClue();
      MatchResultSheet.show(context, result).then((_) {
        if (mounted &&
            ModalRoute.of(context)?.isCurrent == true &&
            Navigator.canPop(context)) {
          Navigator.of(context).pop();
        }
      });
      Studio.instance.play(myPlacement == 1 ? Cue.win : Cue.reward);
    }
  }

  void _handleJoker(String jokerType) {
    if (_phase != _Phase.questionActive) return;
    final backend = DemoBackend.instance;
    final lang = backend.language;
    try {
      final res = backend.useJoker(
        questionId: _currentQ.id,
        jokerType: jokerType,
      );
      setState(() {
        _usedJokersThisQuestion.add(jokerType);
        if (jokerType == 'fifty_fifty' && res.eliminatedIndices != null) {
          _eliminated = res.eliminatedIndices!.toSet();
        } else if (jokerType == 'double_dip') {
          _doubleDipArmed = true;
          _lastFeedback = lang == 'en'
              ? 'Double Dip armed! You get 2 guesses.'
              : 'Çift Şans aktif! 2 tahmin hakkın var.';
        } else if (jokerType == 'audience_hint' && res.percentages != null) {
          _audience = res.percentages;
        } else if (jokerType == 'skip_keep_streak') {
          _timer?.cancel();
          _lastFeedback = lang == 'en'
              ? 'Skipped — streak preserved!'
              : 'Pas geçildi — serin korundu!';
        }
      });
      if (jokerType == 'skip_keep_streak') {
        _nextRound();
      }
    } on DemoFunctionsException catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  bool _watchingAd = false;

  Future<void> _watchAdForCoins() async {
    if (_watchingAd) return;
    final backend = DemoBackend.instance;
    final isEn = backend.language == 'en';
    final messenger = ScaffoldMessenger.of(context);

    if (backend.remainingAdsToday <= 0) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              isEn
                  ? 'Daily rewarded ad limit reached.'
                  : 'Günlük ödüllü reklam limitine ulaşıldı.',
            ),
          ),
        );
      return;
    }

    setState(() => _watchingAd = true);
    if (!RewardedAdService.instance.isReady) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(
              isEn ? 'Loading ad...' : 'Reklam yükleniyor...',
            ),
          ),
        );
    }

    final outcome = await RewardedAdService.instance.showForReward();
    if (!mounted) return;
    setState(() => _watchingAd = false);

    String notice;
    if (outcome == AdWatchOutcome.rewarded) {
      final ok = backend.grantServerVerifiedAdReward(25);
      if (ok) Studio.instance.play(Cue.reward);
      setState(() {});
      notice = ok
          ? (isEn ? '+25 coins earned!' : '+25 jeton hesabına eklendi!')
          : (isEn
                ? 'Daily rewarded ad limit reached.'
                : 'Günlük ödüllü reklam limitine ulaşıldı.');
    } else if (outcome == AdWatchOutcome.dismissed) {
      notice = isEn
          ? 'Watch the full ad to earn coins.'
          : 'Jeton kazanmak için reklamı sonuna kadar izlemelisin.';
    } else {
      notice = isEn
          ? 'Ad is not ready right now. Please try again shortly.'
          : 'Reklam şu an hazır değil. Biraz sonra tekrar dene.';
    }

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(notice)));
  }

  void _openChatSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (context, refresh) => MatchChatDrawer(
          lang: DemoBackend.instance.language,
          messages: [
            for (final m in _messages)
              SocialChatMessage(
                id: m.id,
                senderName: m.senderName,
                text: m.displayText,
                isMine: true,
                at: m.createdAt,
              ),
          ],
          onSend: (text) {
            final msg = DemoBackend.instance.sendChatMessage(text);
            refresh(() => _messages.add(msg));
          },
        ),
      ),
    );
  }

  void _openImageLightbox(String assetPath) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Image.asset(assetPath, fit: BoxFit.contain),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filled(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  QuizOptionState _optionStateFor(int index) {
    if (_eliminated.contains(index)) return QuizOptionState.eliminated;
    if (_phase != _Phase.questionActive) {
      if (index == _revealedCorrectIndex) return QuizOptionState.correct;
      if (index == _selectedIndex || _wrongGuesses.contains(index)) {
        return QuizOptionState.wrong;
      }
      return QuizOptionState.idle;
    }
    if (_wrongGuesses.contains(index)) return QuizOptionState.wrong;
    if (_selectedIndex == index) return QuizOptionState.selected;
    return QuizOptionState.idle;
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final backend = DemoBackend.instance;
    final user = backend.currentUser!;
    final lang = backend.language;
    final isEn = lang == 'en';
    if (_roomQuestions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: StudioTitle(_readableRoomTitle(lang))),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle_outline, size: 48, color: c.brand),
                const SizedBox(height: 16),
                Text(
                  isEn
                      ? 'No more questions in this round.'
                      : 'Bu turda çözülecek soru kalmadı.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(isEn ? 'Go back' : 'Geri dön'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final q = _currentQ;
    final options = isEn ? q.optionsEn : q.optionsTr;
    var prompt = isEn ? q.textEn : q.textTr;
    if (widget.roomId.toLowerCase().startsWith('cat_')) {
      for (final show in backend.shows) {
        if (show.id != q.showId) continue;
        final title = isEn ? show.titleEn : show.titleTr;
        if (!prompt.toLowerCase().contains(title.toLowerCase())) {
          prompt = '$title\n$prompt';
        }
        break;
      }
    }
    final explanation = isEn ? q.explanationEn : q.explanationTr;
    final me = _players.first;
    final opp = _players.length > 1 ? _players[1] : null;
    const letters = ['A', 'B', 'C', 'D'];

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: StudioTitle(_readableRoomTitle(lang)),
        actions: [
          ListenableBuilder(
            listenable: Studio.instance,
            builder: (_, _) => IconButton(
              tooltip: isEn ? 'Sound' : 'Ses',
              onPressed: () => Studio.instance.setSound(!Studio.instance.sound),
              icon: Icon(
                Studio.instance.sound
                    ? Icons.volume_up_outlined
                    : Icons.volume_off_outlined,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: c.surfaceMuted,
              borderRadius: BorderRadius.circular(AppTokens.rPill),
            ),
            child: Text(
              '${_roundIndex + 1}/${_roomQuestions.length}',
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (networkPreview)
            IconButton(
              tooltip: isEn ? 'Chat' : 'Sohbet',
              onPressed: _openChatSheet,
              icon: Icon(
                Icons.chat_bubble_outline_rounded,
                color: c.textPrimary,
              ),
            ),
        ],
      ),
      body: SwipeNavRegion(
        onSwipeLeft: _phase == _Phase.reveal ? _nextRound : null,
        onSwipeRight: () => Navigator.of(context).maybePop(),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: SingleChildScrollView(
                key: ValueKey('question-scroll-${q.id}'),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        for (var i = 0; i < _roomQuestions.length; i++)
                          Expanded(
                            child: AnimatedContainer(
                              duration: beat(context, 220),
                              height: 5,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 1.5,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(1),
                                color: i < _roundIndex
                                    ? c.textPrimary
                                    : i == _roundIndex
                                    ? c.gold
                                    : c.border,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _PlayerHeaderTile(
                            avatarAsset: user.avatarAsset,
                            name: me.username,
                            score: me.score,
                            isEn: isEn,
                            alignEnd: false,
                          ),
                        ),
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: c.surfaceMuted,
                            borderRadius: BorderRadius.circular(
                              AppTokens.rPill,
                            ),
                            border: Border.all(color: c.border),
                          ),
                          child: Text(
                            'VS',
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        Expanded(
                          child: opp != null
                              ? _PlayerHeaderTile(
                                  avatarAsset:
                                      'assets/images/avatars/av_005.jpg',
                                  name: 'Bot · ${opp.username}',
                                  score: opp.score,
                                  isEn: isEn,
                                  alignEnd: true,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    ValueListenableBuilder<int>(
                      valueListenable: _clock,
                      builder: (context, ms, _) {
                        final secs = (ms / 1000).ceil();
                        final urgent =
                            secs <= 4 && _phase == _Phase.questionActive;
                        final color = urgent
                            ? (Theme.of(context).brightness == Brightness.dark
                                  ? c.brand
                                  : c.wrong)
                            : c.textSecondary;
                        return Row(
                          children: [
                            Expanded(
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(end: ms / _questionDurationMs),
                                duration: beat(context, 100),
                                builder: (_, position, _) =>
                                    LinearProgressIndicator(
                                      value: position,
                                      minHeight: 5,
                                      borderRadius: BorderRadius.circular(3),
                                      color: urgent ? c.wrong : c.brand,
                                      backgroundColor: c.border,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Flourish(
                              key: ValueKey(urgent ? secs : -1),
                              accent: Accent.pulse,
                              child: Text(
                                '${secs}s',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: color,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    Flourish(
                      key: ValueKey(q.id),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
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
                                  q.id.startsWith('stage_k_')
                                      ? (isEn ? 'CREDITS' : 'KÜNYE')
                                      : q.id.startsWith('stage_v_')
                                      ? (isEn ? 'ICONIC SCENE' : 'İKONİK SAHNE')
                                      : q.id.startsWith('stage_s_')
                                      ? (isEn ? 'SCENE' : 'SAHNE')
                                      : (isEn ? 'QUESTION' : 'SORU'),
                                  style: TextStyle(
                                    color: c.gold,
                                    letterSpacing: 1.65,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                if (q.imageAsset != null)
                                  _TypeTag(
                                    icon: Icons.image_outlined,
                                    label: isEn
                                        ? 'Visual Clue'
                                        : 'Görsel İpucu',
                                  )
                                else if (q.questionType == 'audio_clue' &&
                                    q.audioAsset != null)
                                  _TypeTag(
                                    icon: Icons.graphic_eq_rounded,
                                    label: isEn ? 'Audio clue' : 'Ses ipucu',
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (q.imageAsset != null) ...[
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  GestureDetector(
                                    onTap: () =>
                                        _openImageLightbox(q.imageAsset!),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        AppTokens.rMd,
                                      ),
                                      child: Image.asset(
                                        q.imageAsset!,
                                        width: 112,
                                        height: 86,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      prompt,
                                      style: TextStyle(
                                        color: c.textPrimary,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                        height: 1.38,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ] else ...[
                              if (q.questionType == 'audio_clue' &&
                                  q.audioAsset != null) ...[
                                ListenableBuilder(
                                  listenable: Listenable.merge([
                                    Studio.instance,
                                    Studio.instance.clue,
                                  ]),
                                  builder: (context, _) => Studio.instance.sound
                                      ? _AudioClueWaveformBar(
                                          playing:
                                              Studio.instance.clue.value ==
                                              q.audioAsset,
                                          onToggle: () {
                                            Studio.instance.toggleClue(
                                              q.audioAsset!,
                                            );
                                          },
                                        )
                                      : Text(isEn ? 'Sound off' : 'Ses kapalı'),
                                ),
                                const SizedBox(height: 12),
                              ],
                              Text(
                                prompt,
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontFamily: 'DM',
                                  letterSpacing: -.5,
                                  fontSize: prompt.length > 105 ? 19 : 22,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                ),
                              ),
                            ],
                            if (_phase == _Phase.reveal &&
                                explanation.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: c.surfaceMuted,
                                  borderRadius: BorderRadius.circular(
                                    AppTokens.rSm,
                                  ),
                                ),
                                child: Text(
                                  explanation,
                                  style: TextStyle(
                                    color: c.gold,
                                    fontSize: 14,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    if (_phase == _Phase.reveal && me.streak > 1)
                      Flourish(
                        accent: Accent.pulse,
                        child: Center(
                          child: Text(
                            isEn
                                ? '${me.streak} in a row!'
                                : '${me.streak} doğru üst üste!',
                            style: TextStyle(
                              color: c.streak,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    if (_lastFeedback != null) ...[
                      const SizedBox(height: 10),
                      Center(
                        child: Text(
                          _lastFeedback!,
                          style: TextStyle(
                            color:
                                _phase == _Phase.reveal &&
                                    _selectedIndex == _revealedCorrectIndex
                                ? c.correct
                                : c.brand,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 14),

                    // 4 Tactile QuizOptionTiles in thumb zone
                    for (var i = 0; i < options.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      Flourish(
                        key: ValueKey("${q.id}-$i"),
                        delay: 35 * i,
                        child: QuizOptionTile(
                          letter: letters[i],
                          label: options[i],
                          state: _optionStateFor(i),
                          audiencePercent:
                              _audience != null && i < _audience!.length
                              ? _audience![i]
                              : null,
                          isEn: isEn,
                          onTap:
                              _phase == _Phase.questionActive &&
                                  !_wrongGuesses.contains(i)
                              ? () => _submitAnswer(i)
                              : null,
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Next Round CTA during reveal, or Compact JokerBar during active question
                    if (_phase == _Phase.finished)
                      FilledButton(
                        onPressed: () =>
                            MatchResultSheet.show(context, _matchResult!),
                        child: Text(isEn ? 'Results' : 'Sonuçlar'),
                      )
                    else if (_phase == _Phase.reveal) ...[
                      TactileButton(
                        onPressed: _nextRound,
                        backgroundColor: AppTokens.violet,
                        lipColor: c.brandDark,
                        borderColor: c.brandDark,
                        child: Center(
                          child: Text(
                            _roundIndex + 1 < _roomQuestions.length
                                ? (isEn ? 'Next Question →' : 'Sonraki Soru →')
                                : (isEn ? 'See Results →' : 'Sonuçları Gör →'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Center(
                        child: Text(
                          isEn
                              ? '← Swipe left for next • Swipe right to go back →'
                              : '← Sola kaydır: Sonraki • Sağa kaydır: Geri →',
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ] else if (widget.jokersEnabled && _matchResult == null)
                      JokerBarWidget(
                        lang: lang,
                        coins: user.coins,
                        usedJokers: _usedJokersThisQuestion,
                        enabled: _phase == _Phase.questionActive,
                        onUseJoker: _handleJoker,
                        onWatchAd: _watchAdForCoins,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerHeaderTile extends StatelessWidget {
  const _PlayerHeaderTile({
    required this.avatarAsset,
    required this.name,
    required this.score,
    required this.isEn,
    required this.alignEnd,
  });

  final String avatarAsset;
  final String name;
  final int score;
  final bool isEn;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final avatar = CircleAvatar(
      radius: 18,
      backgroundColor: c.surfaceMuted,
      backgroundImage: AssetImage(avatarAsset),
    );
    final info = Expanded(
      child: Column(
        crossAxisAlignment: alignEnd
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: score.toDouble()),
              duration: beat(context, 420),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => Text(
                "${v.round()} ${isEn ? 'Pts' : 'Puan'}",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: c.brand,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Row(
      children: alignEnd
          ? [info, const SizedBox(width: 8), avatar]
          : [avatar, const SizedBox(width: 8), info],
    );
  }
}

class _TypeTag extends StatelessWidget {
  const _TypeTag({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.brandSoft,
        borderRadius: BorderRadius.circular(AppTokens.rPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: c.brand),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: c.brand,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _AudioClueWaveformBar extends StatelessWidget {
  const _AudioClueWaveformBar({required this.playing, required this.onToggle});

  final bool playing;
  final VoidCallback onToggle;

  static const _bars = [0.35, 0.7, 0.95, 0.5, 0.85, 0.4, 0.9, 0.6, 0.75, 0.45];

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(AppTokens.rMd),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: AppTokens.violet),
            tooltip: DemoBackend.instance.language == 'en'
                ? (playing ? 'Stop' : 'Play clue')
                : (playing ? 'Durdur' : 'İpucunu dinle'),
            onPressed: onToggle,
            icon: Icon(
              playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final h in _bars)
                  Container(
                    width: 5,
                    height: 28 * h,
                    decoration: BoxDecoration(
                      color: playing ? c.brand : c.textSecondary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            playing ? '♪' : '♫',
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
