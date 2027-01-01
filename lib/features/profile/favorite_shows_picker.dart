import '../../core/widgets/cover_image.dart';
import '../../core/widgets/motion.dart';
import '../../core/services/studio.dart';
import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';

/// Reusable dark-themed modal sheet allowing the user to pick exactly 4
/// favorite shows/movies from all titles in [DemoBackend.instance.shows].
///
/// Returns `List<String>` of 4 selected `DemoShow.id` values on confirmation,
/// or `null` if dismissed.
class FavoriteShowsPickerSheet extends StatefulWidget {
  const FavoriteShowsPickerSheet({
    super.key,
    this.initialSelectedIds = const [],
  });

  final List<String> initialSelectedIds;

  /// Convenience helper to open the picker as a modal bottom sheet.
  static Future<List<String>?> show(
    BuildContext context, {
    List<String> initialSelectedIds = const [],
  }) {
    return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: QuiZappColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) =>
          FavoriteShowsPickerSheet(initialSelectedIds: initialSelectedIds),
    );
  }

  @override
  State<FavoriteShowsPickerSheet> createState() =>
      _FavoriteShowsPickerSheetState();
}

class _FavoriteShowsPickerSheetState extends State<FavoriteShowsPickerSheet> {
  static const int _maxSelection = 4;
  QuiZappColors get _c => QuiZappColors.of(context);

  final _searchCtrl = TextEditingController();
  late final List<String> _selectedIds;
  String _selectedCategory = 'all';
  String _query = '';
  String? _limitHint;

  @override
  void initState() {
    super.initState();
    final validIds = DemoBackend.instance.shows.map((s) => s.id).toSet();
    final seen = <String>{};
    _selectedIds = [
      for (final id in widget.initialSelectedIds)
        if (validIds.contains(id) && seen.add(id)) id,
    ].take(_maxSelection).toList();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  DemoShow? _findShow(String id) {
    for (final s in DemoBackend.instance.shows) {
      if (s.id == id) return s;
    }
    return null;
  }

  void _toggleShow(String showId) {
    Studio.instance.play(Cue.tap);
    setState(() {
      _limitHint = null;
      if (_selectedIds.contains(showId)) {
        _selectedIds.remove(showId);
      } else if (_selectedIds.length < _maxSelection) {
        _selectedIds.add(showId);
      } else {
        final isEn = DemoBackend.instance.language == 'en';
        _limitHint = isEn
            ? '4/4 selected — tap X on a slot above to swap.'
            : '4/4 dolu — değiştirmek için yukarıdaki bir karttan X ile çıkar.';
      }
    });
  }

  void _removeAt(int index) {
    if (index < 0 || index >= _selectedIds.length) return;
    setState(() {
      _limitHint = null;
      _selectedIds.removeAt(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final backend = DemoBackend.instance;
    final isEn = backend.language == 'en';
    final totalShows = backend.shows.length;

    final filtered = backend.shows.where((show) {
      if (_selectedCategory != 'all' &&
          !show.allCategoryKeys.contains(_selectedCategory) &&
          show.categoryId != _selectedCategory) {
        return false;
      }
      if (_query.trim().isNotEmpty) {
        final q = _query.trim().toLowerCase();
        return show.titleTr.toLowerCase().contains(q) ||
            show.titleEn.toLowerCase().contains(q) ||
            show.year.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    final isReady = _selectedIds.length == _maxSelection;
    final remaining = _maxSelection - _selectedIds.length;

    return SafeArea(
      top: false,
      child: Container(
        height: MediaQuery.of(context).size.height * 0.88,
        decoration: BoxDecoration(
          color: _c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _c.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _c.brandSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    color: _c.brand,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEn
                            ? 'Pick Your 4 Favorite Titles'
                            : 'Sevdiğin 4 Yapımı Seç',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _c.textPrimary,
                        ),
                      ),
                      Text(
                        isEn
                            ? 'Pinned to your home screen'
                            : 'Ana sayfanda hızlıca erişebileceğin yapımları seç',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _c.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: isReady ? _c.goldSoft : _c.surfaceMuted,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: isReady ? _c.gold : _c.border),
                  ),
                  child: Text(
                    '${_selectedIds.length}/$_maxSelection',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: isReady ? _c.gold : _c.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: _c.textPrimary),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 4 live visual thumbnail slots (1/4 .. 4/4)
            SizedBox(
              height: 92,
              child: Row(
                children: List.generate(_maxSelection, (index) {
                  final show = index < _selectedIds.length
                      ? _findShow(_selectedIds[index])
                      : null;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: index < _maxSelection - 1 ? 8 : 0,
                      ),
                      child: _buildSlotCard(
                        index: index,
                        show: show,
                        isEn: isEn,
                      ),
                    ),
                  );
                }),
              ),
            ),

            if (_limitHint != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppTokens.gold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTokens.gold.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 15,
                      color: AppTokens.gold,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _limitHint!,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTokens.gold,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),

            // Search bar
            TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v),
              style: TextStyle(color: _c.textPrimary, fontSize: 13.5),
              decoration: InputDecoration(
                hintText: isEn
                    ? 'Search among $totalShows titles...'
                    : '$totalShows yapım içinde ara...',
                hintStyle: TextStyle(color: _c.textSecondary),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: _c.textSecondary,
                ),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: Icon(
                          Icons.clear_rounded,
                          size: 18,
                          color: _c.textSecondary,
                        ),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: _c.surfaceMuted,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: _c.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: _c.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: _c.brand),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Quick category filter chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _categoryChip('all', isEn ? 'All' : 'Tümü'),
                  const SizedBox(width: 8),
                  _categoryChip(
                    'imdb_top_100_shows',
                    isEn ? 'IMDb Shows' : 'IMDb Diziler',
                  ),
                  const SizedBox(width: 8),
                  _categoryChip(
                    'imdb_top_100_movies',
                    isEn ? 'IMDb Movies' : 'IMDb Filmler',
                  ),
                  const SizedBox(width: 8),
                  _categoryChip(
                    'turkish_tv_series',
                    isEn ? 'Turkish TV' : 'Türk Dizileri',
                  ),
                  const SizedBox(width: 8),
                  _categoryChip(
                    'turkish_yesilcam_cinema',
                    isEn ? 'Yeşilçam' : 'Yeşilçam',
                  ),
                  const SizedBox(width: 8),
                  _categoryChip('korean_wave', isEn ? 'Korean' : 'Kore'),
                  const SizedBox(width: 8),
                  _categoryChip('japanese_anime', isEn ? 'Anime' : 'Anime'),
                  const SizedBox(width: 8),
                  _categoryChip(
                    'nostalgic_cartoons',
                    isEn ? 'Cartoons' : 'Çizgi Filmler',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Responsive grid of shows
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.movie_filter_outlined,
                            size: 40,
                            color: Colors.white24,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isEn
                                ? 'No matching titles found'
                                : 'Aramana uygun yapım bulunamadı',
                            style: const TextStyle(color: Colors.white54),
                          ),
                        ],
                      ),
                    )
                  : GridView.builder(
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 140,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 0.68,
                          ),
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final show = filtered[i];
                        final selectedIdx = _selectedIds.indexOf(show.id);
                        final isSelected = selectedIdx >= 0;
                        return _buildShowCard(
                          show: show,
                          isSelected: isSelected,
                          orderNumber: selectedIdx + 1,
                          isEn: isEn,
                        );
                      },
                    ),
            ),
            const SizedBox(height: 12),

            // Confirm CTA
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: isReady
                    ? AppTokens.violet
                    : _c.surfaceMuted,
                foregroundColor: isReady ? Colors.white : _c.textSecondary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: isReady
                  ? () => Navigator.of(
                      context,
                    ).pop(List<String>.from(_selectedIds))
                  : null,
              icon: Icon(
                isReady ? Icons.check_circle_rounded : Icons.touch_app_rounded,
                size: 20,
              ),
              label: Text(
                isReady
                    ? (isEn
                          ? 'Confirm 4 Favorites (4/4)'
                          : '4 Favoriyi Onayla (4/4)')
                    : (isEn
                          ? 'Select $remaining more title${remaining == 1 ? '' : 's'}'
                          : '$remaining yapım daha seç (${_selectedIds.length}/4)'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlotCard({
    required int index,
    required DemoShow? show,
    required bool isEn,
  }) {
    final slotLabel = '${index + 1}/$_maxSelection';

    if (show == null) {
      return Container(
        decoration: BoxDecoration(
          color: _c.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _c.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, size: 20, color: _c.textSecondary),
            const SizedBox(height: 4),
            Text(
              slotLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _c.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    final title = isEn ? show.titleEn : show.titleTr;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CoverImage(
            show.coverAsset,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              color: _c.surfaceMuted,
              alignment: Alignment.center,
              child: Icon(Icons.movie_rounded, color: _c.textSecondary),
            ),
          ),
          // Bottom gradient for title legibility
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x00111113),
                  Colors.transparent,
                  Color(0xDD111113),
                ],
                stops: [0.0, 0.45, 1.0],
              ),
            ),
          ),
          // Border highlight
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _c.brand, width: 1.5),
            ),
          ),
          // Slot index badge
          Positioned(
            top: 4,
            left: 5,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.68),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                slotLabel,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          // Remove X button
          Positioned(
            top: 3,
            right: 3,
            child: GestureDetector(
              onTap: () => _removeAt(index),
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.78),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white30),
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          // Show title at bottom
          Positioned(
            left: 5,
            right: 5,
            bottom: 4,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShowCard({
    required DemoShow show,
    required bool isSelected,
    required int orderNumber,
    required bool isEn,
  }) {
    final title = isEn ? show.titleEn : show.titleTr;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _toggleShow(show.id),
      child: AnimatedContainer(
        duration: beat(context, 160),
        decoration: BoxDecoration(
          color: _c.surfaceMuted,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? _c.brand : _c.border,
            width: isSelected ? 2.4 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12.5),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CoverImage(
                show.coverAsset,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: _c.surfaceMuted,
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.movie_creation_outlined,
                    color: _c.textSecondary,
                  ),
                ),
              ),
              if (isSelected)
                Container(color: _c.brand.withValues(alpha: 0.24)),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0x00111113),
                      Color(0xEE111113),
                    ],
                    stops: [0.35, 0.62, 1.0],
                  ),
                ),
              ),
              if (isSelected)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _c.brand,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white, width: 1.2),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '$orderNumber',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Positioned(
                left: 7,
                right: 7,
                bottom: 7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        height: 1.15,
                      ),
                    ),
                    if (show.year.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        show.year,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9.5,
                          color: Colors.white60,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _categoryChip(String key, String label) {
    final selected = _selectedCategory == key;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: AppTokens.violet,
      backgroundColor: _c.surfaceMuted,
      side: BorderSide(color: selected ? _c.brand : _c.border),
      labelStyle: TextStyle(
        color: selected ? Colors.white : _c.textPrimary,
        fontSize: 12,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      onSelected: (_) => setState(() => _selectedCategory = key),
    );
  }
}
