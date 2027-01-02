import '../../core/services/play_mode.dart';
import '../../core/services/social_hub_service.dart';
import '../social/live_room.dart';
import 'marquee.dart';
import '../social/inbox.dart';
import '../../core/widgets/projection.dart';
import '../../core/widgets/motion.dart';
import '../../core/services/studio.dart';
import 'package:flutter/material.dart';
import '../../core/l10n/app_translations.dart';
import '../../core/services/demo_backend.dart';
import '../../core/widgets/cover_image.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/swipe_nav_scaffold.dart';
import '../../core/widgets/tactile_button.dart';
import '../events/events_hub_screen.dart';
import '../leaderboard/leaderboard_and_rank_screen.dart';
import '../profile/favorite_shows_picker.dart';
import '../profile/profile_screen.dart';
import '../quiz_room/quiz_room_screen.dart';
import '../rooms/create_custom_room_screen.dart';
import 'category_card.dart';
import 'show_poster_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onLoggedOut,
    required this.onLanguageChanged,
  });

  final VoidCallback onLoggedOut;
  final ValueChanged<String> onLanguageChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _navIndex = 0;
  final _pages = PageController();
  String _featureId = 'show_101';
  int? _target;
  DemoShow? get _featured {
    final b = DemoBackend.instance;
    bool available(DemoShow s) =>
        b.questionCountForShow(s.id) > b.solvedCountForShow(s.id);
    return b.shows
            .where((s) => s.id == _featureId && available(s))
            .firstOrNull ??
        b.favoriteShows.where(available).firstOrNull ??
        b.shows.where(available).firstOrNull;
  }

  String? _selectedCategoryId; // null => show Category Cards first
  String _searchQuery = '';
  final _searchKey = GlobalKey();
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _pages.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String _t(String key) =>
      AppTranslations.instance.t(DemoBackend.instance.language, key);

  void _openRoom(String roomId) async {
    final backend = DemoBackend.instance;
    final user = backend.currentUser;
    final isEn = backend.language == 'en';
    final canOnline =
        accountsEnabled &&
        signedInOnline &&
        user != null &&
        user.uid != 'local' &&
        accounts.auth.currentUser?.id == user.uid;

    if (!canOnline) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => QuizRoomScreen(roomId: roomId)));
      if (mounted) setState(() {});
      return;
    }

    // Resolve pool key & display title for live matchmaking
    String poolKey = roomId;
    String title = roomId;
    if (roomId.startsWith('CAT_')) {
      poolKey = roomId.substring(4);
      final cat = backend.categories
          .where((c) => c.id.toLowerCase() == poolKey.toLowerCase())
          .firstOrNull;
      if (cat != null) title = isEn ? cat.nameEn : cat.nameTr;
    } else if (roomId.toUpperCase().startsWith('ROOM-')) {
      poolKey = roomId.substring(5);
      final show = backend.shows
          .where((s) => s.id.toLowerCase() == poolKey.toLowerCase())
          .firstOrNull;
      if (show != null) title = isEn ? show.titleEn : show.titleTr;
    }

    final idleCount = SocialHubService.instance
        .idleCandidates(poolKey: poolKey)
        .length;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: QuiZappColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final c = QuiZappColors.of(ctx);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isEn
                    ? 'How would you like to play?'
                    : 'Nasıl yarışmak istersin?',
                style: TextStyle(color: c.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () => Navigator.pop(ctx, 'live'),
                icon: const Icon(Icons.bolt_rounded),
                label: Text(
                  idleCount > 0
                      ? (isEn
                            ? 'Find Random Online Opponent ($idleCount ready)'
                            : 'Rastgele Online Rakip Bul ($idleCount kişi müsait)')
                      : (isEn
                            ? 'Find Random Online Opponent'
                            : 'Rastgele Online Rakip Bul'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () => Navigator.pop(ctx, 'solo'),
                icon: const Icon(Icons.sports_esports_rounded),
                label: Text(
                  isEn ? 'Play Solo (Bot Duel)' : 'Tek Oyna (Bot Düellosu)',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted || choice == null) return;
    if (choice == 'live') {
      await openLive(context, {
        'op': 'matchmake',
        'pool': poolKey,
        'count': 10,
        'title': title,
        'party': false,
        'roomId': roomId,
      });
    } else {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => QuizRoomScreen(roomId: roomId)));
    }
    if (mounted) setState(() {});
  }

  void _shuffleFeature() {
    final backend = DemoBackend.instance;
    final current = _featured?.id;
    final choices =
        backend.shows
            .where(
              (s) =>
                  s.id != current &&
                  backend.questionCountForShow(s.id) >
                      backend.solvedCountForShow(s.id),
            )
            .toList()
          ..shuffle();
    if (choices.isEmpty) return;
    Studio.instance.play(Cue.scene);
    setState(() => _featureId = choices.first.id);
  }

  void _openJoinByCode() async {
    await JoinByCodeDialog.show(context);
    if (mounted) setState(() {});
  }

  void _openEventsHub() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const EventsHubScreen()));
    if (mounted) setState(() {});
  }

  void _selectCategory(String categoryId) {
    Studio.instance.play(Cue.scene);
    _searchCtrl.clear();
    setState(() {
      _selectedCategoryId = categoryId;
      _searchQuery = '';
    });
  }

  void _backToCategories() {
    Studio.instance.play(Cue.scene);
    _searchCtrl.clear();
    setState(() {
      _selectedCategoryId = null;
      _searchQuery = '';
    });
  }

  Future<void> _onBottomNavTap(int idx) async {
    if (idx == _navIndex && _target == null) {
      if (idx == 0) _backToCategories();
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _target = idx;
    if (moves(context) && (idx - _navIndex).abs() == 1) {
      await _pages.animateToPage(
        idx,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } else {
      _pages.jumpToPage(idx);
    }
    if (_target == idx) _target = null;
  }

  int _showCountForCategory(DemoBackend backend, String categoryId) {
    return backend.shows
        .where((s) => s.allCategoryKeys.contains(categoryId))
        .length;
  }

  List<DemoShow> _filteredShows(DemoBackend backend) {
    final base = _selectedCategoryId == null
        ? backend.shows
        : backend.shows
              .where((s) => s.allCategoryKeys.contains(_selectedCategoryId))
              .toList();
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return base;
    return base.where((s) {
      return s.titleTr.toLowerCase().contains(q) ||
          s.titleEn.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final backend = DemoBackend.instance;
    final user = backend.currentUser!;
    final lang = backend.language;
    final isEn = lang == 'en';

    final selectedCategory = _selectedCategoryId == null
        ? null
        : backend.categories
              .where((cat) => cat.id == _selectedCategoryId)
              .firstOrNull;

    final showSearchResults =
        selectedCategory != null || _searchQuery.trim().isNotEmpty;

    final explore = Scaffold(
      backgroundColor: c.bg,
      appBar: !showSearchResults
          ? null
          : AppBar(
              leading: IconButton(
                onPressed: _backToCategories,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              title: StudioTitle(
                selectedCategory == null
                    ? (isEn ? 'Search' : 'Arama')
                    : (isEn
                          ? selectedCategory.nameEn
                          : selectedCategory.nameTr),
              ),
            ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Flourish(
            key: ValueKey(_selectedCategoryId),
            child: showSearchResults
                ? SwipeNavRegion(
                    enableBackOnSwipeRight: false,
                    onSwipeRight: _backToCategories,
                    onSwipeLeft: () => _onBottomNavTap(1),
                    child: _buildShowsView(backend, selectedCategory, lang, c),
                  )
                : _buildCategoriesHome(backend, user, lang, c),
          ),
        ),
      ),
    );
    return PopScope(
      canPop: _navIndex == 0 && !showSearchResults,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_navIndex != 0) {
          _onBottomNavTap(0);
        } else {
          _backToCategories();
        }
      },
      child: Scaffold(
        body: PageView(
          key: const ValueKey('main_pages'),
          controller: _pages,
          onPageChanged: (index) {
            AppHaptics.tap();
            Studio.instance.play(Cue.scene);
            setState(() => _navIndex = index);
          },
          children: [
            explore,
            const CreateCustomRoomScreen(embedded: true),
            const LeaderboardAndRankScreen(),
            ProfileScreen(
              onSignedOut: widget.onLoggedOut,
              onLanguageChanged: widget.onLanguageChanged,
            ),
          ],
        ),
        bottomNavigationBar: FilmDock(
          pages: _pages,
          index: _navIndex,
          onSelect: _onBottomNavTap,
          en: isEn,
        ),
      ),
    );
  }

  Widget _buildCategoriesHome(
    DemoBackend backend,
    DemoUser user,
    String lang,
    QuiZappColors c,
  ) {
    final isEn = lang == 'en';
    final favorites = backend.favoriteShows;
    final collections = backend.categories
        .where((cat) => cat.kind == 'collection')
        .toList();
    final genres = backend.categories
        .where((cat) => cat.kind == 'genre')
        .toList();

    final featured = _featured;
    return CustomScrollView(
      key: const PageStorageKey('explore'),
      slivers: [
        SliverToBoxAdapter(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 16),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => _onBottomNavTap(3),
                    customBorder: const CircleBorder(),
                    child: CircleAvatar(
                      radius: 23,
                      backgroundColor: c.brandSoft,
                      child: CircleAvatar(
                        radius: 21,
                        backgroundImage: AssetImage(user.avatarAsset),
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEn ? 'Welcome back' : 'Hoş geldin',
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          user.username,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                            letterSpacing: -.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _HeaderPill(
                    icon: Icons.monetization_on_rounded,
                    iconColor: c.gold,
                    bgColor: c.goldSoft,
                    textColor: c.gold,
                    value: '${user.coins}',
                    tooltip: _t('profile.coins'),
                  ),
                  if (networkPreview || liveEnabled)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Tooltip(
                        message: isEn ? 'Messages' : 'Mesajlar',
                        child: InkWell(
                          onTap: () => openInbox(context, user, isEn),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: c.brandSoft,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: c.brand.withValues(alpha: 0.28),
                              ),
                            ),
                            child: Icon(
                              Icons.forum_rounded,
                              size: 20,
                              color: c.brand,
                            ),
                          ),
                        ),
                      ),
                    ),
                  IconButton(
                    key: const ValueKey('theme_toggle_button'),
                    tooltip: isEn ? 'Switch theme' : 'Temayı değiştir',
                    onPressed: ThemeModeController.instance.toggleLightDark,
                    icon: Icon(
                      Theme.of(context).brightness == Brightness.dark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (featured != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: FeaturedRound(
                  show: featured,
                  en: isEn,
                  play: () => _openRoom('ROOM-${featured.id}'),
                  shuffle: _shuffleFeature,
                ),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 3),
            child: Row(
              children: [
                Expanded(
                  child: _MiniUtilityChip(
                    key: const ValueKey('create_duel_button'),
                    icon: Icons.sports_esports_rounded,
                    label: isEn ? 'Duel' : 'Düello',
                    onTap: () => _onBottomNavTap(1),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: _MiniUtilityChip(
                    icon: liveEnabled
                        ? Icons.qr_code_rounded
                        : Icons.shuffle_rounded,
                    label: liveEnabled
                        ? (isEn ? 'Join code' : 'Kodla katıl')
                        : (isEn ? 'Shuffle' : 'Karıştır'),
                    onTap: liveEnabled ? _openJoinByCode : _shuffleFeature,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: _MiniUtilityChip(
                    icon: Icons.calendar_month_outlined,
                    label: isEn ? 'Events' : 'Etkinlikler',
                    onTap: _openEventsHub,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 2),
            child: _buildSearchField(isEn, c),
          ),
        ),
        if (favorites.isNotEmpty) ...[
          _sectionHeader(
            isEn ? 'Your picks' : 'Favorilerin',
            '${favorites.length}/4',
            c,
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 158,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: favorites.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, index) {
                  final show = favorites[index];
                  final title = isEn ? show.titleEn : show.titleTr;
                  return Press(
                    child: InkWell(
                      onTap: () => _openRoom('ROOM-${show.id}'),
                      child: SizedBox(
                        width: 144,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: CoverImage(
                                show.coverAsset,
                                width: 144,
                                height: 117,
                                fit: BoxFit.cover,
                                cacheWidth: 460,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ] else ...[
          _sectionHeader(isEn ? 'Your picks' : 'Favorilerin', '0/4', c),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () async {
                  final picked = await FavoriteShowsPickerSheet.show(
                    context,
                    initialSelectedIds: const [],
                  );
                  if (picked != null && picked.isNotEmpty && mounted) {
                    backend.updateFavoriteShows(picked);
                    setState(() {});
                    await SocialHubService.instance.syncMyProfile();
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: c.goldSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.favorite_border_rounded,
                          color: c.gold,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isEn
                                  ? 'No favorite titles chosen yet'
                                  : 'Henüz favori yapım seçmedin',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isEn
                                  ? 'Tap to choose up to 4 favorite shows or movies'
                                  : 'En fazla 4 favori dizi veya film seçmek için dokun',
                              style: TextStyle(
                                fontSize: 12,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.add_rounded, color: c.brand),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],

        _sectionHeader(
          isEn ? 'Collections' : 'Koleksiyonlar',
          '${collections.length}',
          c,
        ),
        _categoryGridSliver(backend, collections, lang),

        // Section 2: Türler (Genre Cards)
        if (genres.isNotEmpty) ...[
          _sectionHeader(
            isEn ? 'Browse by Genre' : 'Türlere Göre Keşfet',
            '${genres.length}',
            c,
          ),
          _categoryGridSliver(backend, genres, lang),
        ],

        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }

  Widget _sectionHeader(String title, String countLabel, QuiZappColors c) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 17, 18, 13),
        child: Row(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth - 42,
                      ),
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -.65,
                          fontSize: 20,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      countLabel,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryGridSliver(
    DemoBackend backend,
    List<DemoCategory> items,
    String lang,
  ) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.crossAxisExtent;
          final cols = w >= 820
              ? 4
              : w >= 560
              ? 3
              : 2;
          return SliverGrid(
            delegate: SliverChildBuilderDelegate((context, idx) {
              final cat = items[idx];
              return Flourish(
                delay: (idx % 4) * 40,
                child: CategoryCard(
                  key: ValueKey('category_card_${cat.id}'),
                  category: cat,
                  showCount: _showCountForCategory(backend, cat.id),
                  lang: lang,
                  onTap: () => _selectCategory(cat.id),
                ),
              );
            }, childCount: items.length),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: (w - (cols - 1) * 12) / cols * 9.5 / 16 + 68,
            ),
          );
        },
      ),
    );
  }

  Widget _buildShowsView(
    DemoBackend backend,
    DemoCategory? category,
    String lang,
    QuiZappColors c,
  ) {
    final isEn = lang == 'en';
    final shows = _filteredShows(backend);

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: _buildSearchField(isEn, c),
          ),
        ),
        if (category != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TactileButton(
                onPressed: () => _openRoom('CAT_${category.id}'),
                backgroundColor: AppTokens.violet,
                lipColor: c.brandDark,
                borderColor: c.brandDark,
                lipHeight: 3.0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.shuffle_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isEn
                            ? 'Play Mixed ${category.nameEn} Quiz'
                            : '${category.nameTr} Karışık Yarış Başlat',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (shows.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text(
                  isEn
                      ? 'No matching shows found.'
                      : 'Aramanla eşleşen yapım bulunamadı.',
                  style: TextStyle(color: c.textSecondary, fontSize: 14),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.crossAxisExtent;
                final cols = w >= 820
                    ? 4
                    : w >= 560
                    ? 3
                    : 2;
                return SliverGrid(
                  delegate: SliverChildBuilderDelegate((context, idx) {
                    final show = shows[idx];
                    final qCount = backend.questionCountForShow(show.id);
                    return ShowPosterCard(
                      show: show,
                      questionCount: qCount,
                      lang: lang,
                      onTap: () => _openRoom('ROOM-${show.id}'),
                    );
                  }, childCount: shows.length),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    mainAxisExtent: (w - (cols - 1) * 12) / cols * 1.16 + 68,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildSearchField(bool isEn, QuiZappColors c) {
    final backend = DemoBackend.instance;
    final poolSize = _selectedCategoryId == null
        ? backend.shows.length
        : _showCountForCategory(backend, _selectedCategoryId!);
    return TextField(
      key: _searchKey,
      controller: _searchCtrl,
      onChanged: (val) => setState(() => _searchQuery = val),
      style: TextStyle(color: c.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: c.surface,
        hintText: isEn ? 'Search $poolSize titles' : '$poolSize yapımda ara',
        hintStyle: TextStyle(color: c.textSecondary, fontSize: 13.5),
        prefixIcon: Icon(
          Icons.search_rounded,
          size: 20,
          color: c.textSecondary,
        ),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: c.textSecondary,
                ),
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _searchQuery = '');
                },
              )
            : null,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.rMd),
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.rMd),
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.rMd),
          borderSide: BorderSide(color: c.brand, width: 1.5),
        ),
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({
    required this.icon,
    required this.iconColor,
    required this.bgColor,
    required this.textColor,
    required this.value,
    required this.tooltip,
  });

  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final Color textColor;
  final String value;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(AppTokens.rPill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: iconColor),
            const SizedBox(width: 4),
            Text(
              value,
              style: TextStyle(
                color: textColor,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniUtilityChip extends StatelessWidget {
  const _MiniUtilityChip({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final color = icon == Icons.sports_esports_rounded
        ? c.brand
        : icon == Icons.calendar_month_outlined
        ? c.gold
        : Theme.of(context).brightness == Brightness.dark
        ? const Color(0xff69decb)
        : const Color(0xff097364);
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        borderRadius: BorderRadius.circular(19),
        onTap: () {
          AppHaptics.tap();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
          child: Column(
            children: [
              Icon(icon, size: 26, color: color),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
