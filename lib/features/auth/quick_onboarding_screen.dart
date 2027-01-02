import '../../core/widgets/projection.dart';
import '../../core/widgets/motion.dart';
import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/tactile_button.dart';
import '../../core/services/message_moderation_service.dart';
import '../profile/avatar_picker_sheet.dart';
import '../profile/favorite_shows_picker.dart';
import '../profile/social_links.dart';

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

  late final TextEditingController _usernameCtrl;
  late final DemoUser? _account;
  late String _selectedAvatar;
  late List<String> _favorites;
  Map<String, String>? _links;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _account = widget.provider == 'local'
        ? null
        : DemoBackend.instance.currentUser;
    _usernameCtrl = TextEditingController(text: _account?.username ?? '');
    _selectedAvatar =
        _account?.avatarAsset ?? 'assets/images/avatars/av_002.jpg';
    _favorites = List.of(_account?.favoriteShowIds ?? const <String>[]);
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
    if (_takenUsernames.contains(raw.toLowerCase()) ||
        !MessageModerationService.instance.evaluate(raw).allowed) {
      return _isEn ? 'Choose a different nickname' : 'Başka bir takma ad seç';
    }
    return null;
  }

  bool get _canSubmit =>
      !_saving && _usernameError() == null && _favorites.isNotEmpty;

  Future<void> _pickFavorites() async {
    FocusScope.of(context).unfocus();
    final selected = await FavoriteShowsPickerSheet.show(
      context,
      initialSelectedIds: _favorites,
    );
    if (mounted && selected != null) setState(() => _favorites = selected);
  }

  Future<void> _pickLinks() async {
    FocusScope.of(context).unfocus();
    final values = _links ?? await profileLinks(_account?.uid ?? 'local');
    if (!mounted) return;
    final edited = await editProfileLinks(context, values, _isEn);
    if (mounted && edited != null) setState(() => _links = edited);
  }

  Future<void> _pickAvatar() async {
    final picked = await showModalBottomSheet<DemoAvatar>(
      context: context,
      isScrollControlled: true,
      backgroundColor: QuiZappColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => AvatarPickerSheet(selectedAsset: _selectedAvatar),
    );
    if (picked != null && mounted) {
      setState(() => _selectedAvatar = picked.assetPath);
    }
  }

  Future<void> _completeOnboarding() async {
    if (!_canSubmit) return;
    final backend = DemoBackend.instance;
    final name = _usernameCtrl.text.trim();
    setState(() => _saving = true);
    try {
      if (_links != null &&
          !await saveProfileLinks(_account?.uid ?? 'local', _links!)) {
        throw StateError('Could not save links');
      }
      if (!mounted || backend.currentUser != _account) return;
      if (_account == null) {
        backend.signIn(
          username: name,
          email: widget.initialEmail,
          action: 'signup_local',
          avatarAsset: _selectedAvatar,
          favoriteShowIds: _favorites,
        );
      } else {
        backend.completeProfile(
          username: name,
          avatar: _selectedAvatar,
          favorites: _favorites,
        );
      }
      AppHaptics.correct();
      widget.onCompleted();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEn
                ? 'Could not save your profile. Try again.'
                : 'Profil kaydedilemedi. Tekrar dene.',
          ),
        ),
      );
    }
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
        title: StudioTitle(isEn ? 'Create profile' : 'Profilini oluştur'),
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
                        ? 'Choose a name, an avatar and up to four favorite titles.'
                        : 'Kullanıcı adını yaz, avatarını ve en sevdiğin yapımları seç.',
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
                                onTap: _saving ? null : _pickAvatar,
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
                                enabled: !_saving,
                                autocorrect: false,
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

                  TextButton.icon(
                    onPressed: _saving ? null : _pickAvatar,
                    icon: const Icon(Icons.face_outlined),
                    label: Text(isEn ? 'Choose avatar' : 'Avatar seç'),
                  ),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          key: const ValueKey('onboarding_favorites'),
                          leading: Icon(
                            Icons.favorite_border_rounded,
                            color: c.brand,
                          ),
                          title: Text(
                            isEn ? 'Favorite titles' : 'Favori yapımlar',
                          ),
                          subtitle: Text(
                            _favorites.isEmpty
                                ? (isEn
                                      ? 'Pick 1 to 4 films or series'
                                      : '1–4 film veya dizi seç')
                                : DemoBackend.instance.shows
                                      .where((s) => _favorites.contains(s.id))
                                      .map((s) => isEn ? s.titleEn : s.titleTr)
                                      .join(' • '),
                          ),
                          trailing: Text('${_favorites.length}/4'),
                          onTap: _saving ? null : _pickFavorites,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          key: const ValueKey('onboarding_social'),
                          leading: Icon(
                            Icons.alternate_email_rounded,
                            color: c.brand,
                          ),
                          title: Text(
                            isEn ? 'Social accounts' : 'Sosyal hesaplar',
                          ),
                          subtitle: Text(
                            _links?.isNotEmpty == true
                                ? _links!.keys.join(' • ')
                                : (isEn
                                      ? 'Optional · stored on this device'
                                      : 'İsteğe bağlı · bu cihazda saklanır'),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: _saving ? null : _pickLinks,
                        ),
                      ],
                    ),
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
                        isEn ? 'Save and continue' : 'Kaydet ve devam et',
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
