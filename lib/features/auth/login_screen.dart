import '../privacy/privacy.dart';
import 'account.dart';
import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/services/play_mode.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/projection.dart';
import '../../core/widgets/motion.dart';
import 'quick_onboarding_screen.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({
    super.key,
    required this.onSignedIn,
    required this.onLanguageChanged,
  });
  final VoidCallback onSignedIn;
  final ValueChanged<String> onLanguageChanged;

  void _play(BuildContext context, bool personalize) {
    final b = DemoBackend.instance;
    if (b.localName != null) {
      if (b.resumeLocal()) {
        onSignedIn();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              b.language == 'en'
                  ? 'Unable to read profile'
                  : 'Profil okunamadı',
            ),
          ),
        );
      }
    } else if (personalize) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (page) => QuickOnboardingScreen(
            initialEmail: '',
            provider: 'local',
            onCompleted: () {
              Navigator.pop(page);
              onSignedIn();
            },
          ),
        ),
      );
    } else {
      b.signIn(
        username: b.language == 'en' ? 'Player' : 'Oyuncu',
        email: '',
        action: 'local',
        avatarAsset: 'assets/images/avatars/av_001.jpg',
      );
      onSignedIn();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final en = DemoBackend.instance.language == 'en';
    final name = DemoBackend.instance.localName;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final height = MediaQuery.sizeOf(context).height;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -.36),
            radius: .9,
            colors: [
              dark ? const Color(0xff442878) : const Color(0xffded5ff),
              c.bg,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 510),
              child: CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 10, 22, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const BrandMark(size: 38),
                              const SizedBox(width: 9),
                              const Expanded(
                                child: Text(
                                  'QuiZapp',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 21,
                                    letterSpacing: -.9,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    onLanguageChanged(en ? 'tr' : 'en'),
                                style: TextButton.styleFrom(
                                  foregroundColor: c.textPrimary,
                                  minimumSize: const Size(48, 48),
                                ),
                                child: Text(en ? 'EN' : 'TR'),
                              ),
                              IconButton(
                                tooltip: en
                                    ? 'Switch theme'
                                    : 'Temayı değiştir',
                                onPressed: ThemeModeController
                                    .instance
                                    .toggleLightDark,
                                icon: Icon(
                                  dark
                                      ? Icons.light_mode_outlined
                                      : Icons.dark_mode_outlined,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 22),
                            child: Flourish(
                              accent: Accent.pulse,
                              child: Image.asset(
                                'assets/images/logo/cinema.png',
                                height: (height * .335).clamp(168, 360),
                                cacheWidth: 960,
                                excludeFromSemantics: true,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            en ? 'MOVIE & TV QUIZ' : 'DİZİ & FİLM YARIŞMASI',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: c.gold,
                              fontWeight: FontWeight.w900,
                              fontSize: 12,
                              letterSpacing: 2,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            name != null
                                ? (en
                                      ? 'Welcome back, $name!'
                                      : 'Tekrar merhaba, $name!')
                                : (en
                                      ? 'Remember the scene?'
                                      : 'Sahneyi hatırladın mı?'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: height < 690 ? 29 : 32,
                              letterSpacing: -1.6,
                              height: 1.08,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            en
                                ? 'Pick a title, spot the clues and beat the clock.'
                                : 'Yapımını seç, ipuçlarını yakala ve süre dolmadan cevabı bul.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 16,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 28),
                          FilledButton.icon(
                            key: const ValueKey('login_guest_button'),
                            onPressed: () => _play(context, false),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 56),
                            ),
                            icon: const Icon(
                              Icons.play_arrow_rounded,
                              size: 26,
                            ),
                            label: Text(
                              name == null
                                  ? (en ? 'Play offline' : 'Çevrimdışı oyna')
                                  : (en
                                        ? 'Continue offline'
                                        : 'Çevrimdışı devam et'),
                            ),
                          ),
                          if (accountsEnabled) ...[
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final ok = await showModalBottomSheet<bool>(
                                  context: context,
                                  isScrollControlled: true,
                                  showDragHandle: true,
                                  useSafeArea: true,
                                  builder: (_) => AccountSheet(en: en),
                                );
                                if (ok == true && context.mounted) onSignedIn();
                              },
                              icon: const Icon(Icons.alternate_email_rounded),
                              label: Text(
                                en
                                    ? 'Sign in or register'
                                    : 'Giriş yap veya kayıt ol',
                              ),
                            ),
                          ],
                          if (name == null && !accountsEnabled) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              key: const Key('local_profile'),
                              onPressed: () => _play(context, true),
                              icon: const Icon(Icons.face_outlined),
                              label: Text(
                                en ? 'Customize my player' : 'Oyuncumu oluştur',
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          TextButton.icon(
                            onPressed: () => showPrivacy(context, en),
                            icon: const Icon(Icons.shield_outlined, size: 17),
                            style: TextButton.styleFrom(
                              foregroundColor: c.textSecondary,
                            ),
                            label: Text(
                              en ? 'Privacy & data' : 'Gizlilik ve veriler',
                            ),
                          ),
                        ],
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
