import '../../core/widgets/projection.dart';
import '../../core/widgets/motion.dart';
import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/tactile_button.dart';
import '../profile/avatar_picker_sheet.dart';

/// Shown ONLY when a new `users/{uid}` profile is created.
/// Lets the user choose a validated unique username + 3 favorite categories.
class QuickOnboardingScreen extends StatefulWidget {
  const QuickOnboardingScreen({
    super.key,
    required this.initialEmail,
    required this.provider,
    required this.onCompleted,
  });

  final String initialEmail;
  final String provider;
  final VoidCallback onCompleted;

  @override
  State<QuickOnboardingScreen> createState() => _QuickOnboardingScreenState();
}

class _QuickOnboardingScreenState extends State<QuickOnboardingScreen> {
  static const Set<String> _takenUsernames = {
    'admin',
    'quizapp',
    'dizi_gurmesi',
    'sinemakurdu',
    'moderator',
  };

  static final RegExp _usernamePattern = RegExp(
    r'^[a-zA-Z0-9_ğüşöçıİĞÜŞÖÇ]{3,20}$',
  );

  static const List<(String id, String emoji, String tr, String en)>
  _categories = [
    ('imdb_top_100_movies', '🏆', 'IMDb Top 100', 'IMDb Top 100'),
    ('turkish_tv_series', '🔥', 'Sözlük & Gündem', 'Trending & Cult'),
    ('comedy', '😂', 'Komedi', 'Comedy'),
    ('nostalgic_cartoons', '🎨', 'Çizgi Film', 'Cartoons'),
    ('sci_fi', '🚀', 'Bilim Kurgu', 'Sci-Fi'),
    ('drama', '🎭', 'Dram', 'Drama'),
    ('turkish_yesilcam_cinema', '🎬', 'Türk Sineması', 'Turkish Cinema'),
    ('action', '⚡', 'Aksiyon', 'Action'),
  ];

  late final TextEditingController _usernameCtrl;
  final Set<String> _selectedCategories = {};
  String _selectedAvatar = 'assets/images/avatars/av_002.jpg';

  @override
  void initState() {
    super.initState();
    final prefix = widget.initialEmail
        .split('@')
        .first
        .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
    _usernameCtrl = TextEditingController(
      text: prefix.length >= 3 ? prefix : 'Sinefil_TR',
    );
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    super.dispose();
  }

  bool get _isEn => DemoBackend.instance.language == 'en';

  String? _usernameError() {
    final raw = _usernameCtrl.text.trim();
    if (raw.isEmpty) {
      return _isEn ? 'Enter a username' : 'Bir kullanıcı adı gir';
    }
    if (!_usernamePattern.hasMatch(raw)) {
      return _isEn
          ? '3-20 chars (letters, numbers, _)'
          : '3-20 karakter (harf, rakam, _)';
    }
    if (_takenUsernames.contains(raw.toLowerCase())) {
      return _isEn ? 'Choose a different nickname' : 'Başka bir takma ad seç';
    }
    return null;
  }

  bool get _canSubmit =>
      _usernameError() == null && _selectedCategories.length == 3;

  void _toggleCategory(String id) {
    AppHaptics.tap();
    setState(() {
      if (_selectedCategories.contains(id)) {
        _selectedCategories.remove(id);
      } else if (_selectedCategories.length < 3) {
        _selectedCategories.add(id);
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                _isEn
                    ? 'You can pick up to 3 favorite categories.'
                    : 'En fazla 3 favori kategori seçebilirsin.',
              ),
            ),
          );
      }
    });
  }

  Future<void> _pickAvatar() async {
    final picked = await showModalBottomSheet<DemoAvatar>(
      context: context,
      isScrollControlled: true,
      backgroundColor: QuiZappColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const AvatarPickerSheet(),
    );
    if (picked != null && mounted) {
      setState(() => _selectedAvatar = picked.assetPath);
    }
  }

  void _completeOnboarding() {
    if (!_canSubmit) return;
    AppHaptics.correct();
    final backend = DemoBackend.instance;
    final matchingShows = backend.shows
        .where(
          (s) => s.allCategoryKeys.any((k) => _selectedCategories.contains(k)),
        )
        .take(4)
        .map((s) => s.id)
        .toList();

    backend.signIn(
      username: _usernameCtrl.text.trim(),
      email: widget.initialEmail,
      action: 'signup_${widget.provider}',
      avatarAsset: _selectedAvatar,
      favoriteShowIds: matchingShows.length == 4
          ? matchingShows
          : DemoUser.defaultFavoriteShowIds,
    );
    widget.onCompleted();
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final isEn = _isEn;
    final err = _usernameError();

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: StudioTitle(isEn ? 'Quick Setup' : 'Hızlı Kurulum'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isEn ? 'Welcome to QuiZapp!' : 'QuiZapp\'e Hoş Geldin!',
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 25,
                      fontFamily: 'DM',
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isEn
                        ? 'Pick your username and 3 favorite categories to personalize your arena.'
                        : 'Kullanıcı adını belirle ve favori 3 kategorini seç, hemen yarışmaya başla.',
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 13.5,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Username + Avatar Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(AppTokens.rLg),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Press(
                              child: GestureDetector(
                                onTap: _pickAvatar,
                                child: Stack(
                                  children: [
                                    Flourish(
                                      key: ValueKey(_selectedAvatar),
                                      accent: Accent.pulse,
                                      child: CircleAvatar(
                                        radius: 26,
                                        backgroundColor: c.surfaceMuted,
                                        backgroundImage: AssetImage(
                                          _selectedAvatar,
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: c.brand,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: c.surface,
                                            width: 1.5,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.edit_rounded,
                                          size: 11,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                key: const ValueKey(
                                  'onboarding_username_field',
                                ),
                                controller: _usernameCtrl,
                                onChanged: (_) => setState(() {}),
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  labelText: isEn
                                      ? 'Username'
                                      : 'Kullanıcı Adı',
                                  labelStyle: TextStyle(color: c.textSecondary),
                                  suffixIcon: Icon(
                                    err == null
                                        ? Icons.check_circle_rounded
                                        : Icons.error_outline_rounded,
                                    color: err == null ? c.correct : c.wrong,
                                    size: 20,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.rMd,
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.rMd,
                                    ),
                                    borderSide: BorderSide(color: c.border),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.rMd,
                                    ),
                                    borderSide: BorderSide(
                                      color: c.brand,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          err ??
                              (isEn ? '✓ Valid nickname' : '✓ Takma ad uygun'),
                          style: TextStyle(
                            color: err == null ? c.correct : c.wrong,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Favorite 3 Categories Picker
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isEn ? 'Favorite 3 Categories' : 'Favori 3 Kategori',
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _selectedCategories.length == 3
                              ? c.correct.withValues(alpha: 0.16)
                              : c.brandSoft,
                          borderRadius: BorderRadius.circular(AppTokens.rPill),
                        ),
                        child: Text(
                          '${_selectedCategories.length} / 3',
                          style: TextStyle(
                            color: _selectedCategories.length == 3
                                ? c.correctDark
                                : c.brand,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final cat in _categories)
                        _CategorySelectChip(
                          key: ValueKey('onboarding_cat_${cat.$1}'),
                          emoji: cat.$2,
                          label: isEn ? cat.$4 : cat.$3,
                          selected: _selectedCategories.contains(cat.$1),
                          onTap: () => _toggleCategory(cat.$1),
                        ),
                    ],
                  ),

                  const SizedBox(height: 28),

                  TactileButton(
                    key: const ValueKey('onboarding_start_button'),
                    onPressed: _canSubmit ? _completeOnboarding : null,
                    enabled: _canSubmit,
                    backgroundColor: AppTokens.violet,
                    lipColor: c.brandDark,
                    borderColor: c.brandDark,
                    lipHeight: 3.0,
                    child: Center(
                      child: Text(
                        isEn ? 'Start Competing →' : 'Yarışmaya Başla →',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CategorySelectChip extends StatelessWidget {
  const _CategorySelectChip({
    super.key,
    required this.emoji,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String emoji;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    return Material(
      color: selected ? AppTokens.violet : c.surface,
      borderRadius: BorderRadius.circular(AppTokens.rPill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.rPill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.rPill),
            border: Border.all(
              color: selected ? c.brand : c.border,
              width: 1.4,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 15)),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : c.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                const Icon(Icons.check_rounded, size: 15, color: Colors.white),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
