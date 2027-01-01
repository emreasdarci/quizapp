import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'features/auth/account.dart';
import 'core/services/ota_content_service.dart';
import 'core/services/play_mode.dart';
import 'core/services/rewarded_ad_service.dart';
import 'core/widgets/projection.dart';
import 'core/services/studio.dart';
import 'core/widgets/motion.dart';
import 'package:flutter/material.dart';
import 'core/l10n/app_translations.dart';
import 'core/services/demo_backend.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  checkConfiguration();
  await Future.wait([
    Studio.instance.init(),
    ThemeModeController.instance.load(),
    AppTranslations.instance.loadAll(),
    DemoBackend.instance.loadPack(),
    DemoBackend.instance.initStorage(),
  ]);
  DemoBackend.instance.restoreActiveSession();
  runApp(const DiziFilmQuizApp());
}

class DiziFilmQuizApp extends StatefulWidget {
  const DiziFilmQuizApp({super.key});

  @override
  State<DiziFilmQuizApp> createState() => _DiziFilmQuizAppState();
}

class _DiziFilmQuizAppState extends State<DiziFilmQuizApp> {
  final _observer = SceneObserver();
  final _nav = GlobalKey<NavigatorState>();
  StreamSubscription<Uri>? _links;
  bool _processing = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(RewardedAdService.instance.init());
      if (accountsEnabled && !kIsWeb) {
        unawaited(_restoreOnline());
        unawaited(OtaContentService.instance.syncNow());
        _links = AppLinks().uriLinkStream.listen(
          _handleLink,
          onError: (Object _) {},
        );
      }
    });
  }

  Future<void> _restoreOnline() async {
    final user = await restoreOnlineSession();
    if (!mounted || user == null) return;
    final b = DemoBackend.instance;
    if (b.currentUser == null) {
      if (!b.resumeLocal(uid: user.id, email: user.email ?? '')) {
        b.signIn(
          username: deriveOAuthNickname(user),
          email: user.email ?? '',
          accountId: user.id,
          action: 'online',
        );
      }
      if (mounted) setState(() {});
    }
  }

  Future<void> _handleLink(Uri uri) async {
    final nav = _nav.currentState;
    if (!mounted ||
        nav == null ||
        _processing ||
        !isAccountLink(uri) ||
        signedInOnline ||
        DemoBackend.instance.currentUser != null) {
      return;
    }
    _processing = true;
    try {
      nav.popUntil((route) => route.isFirst);
      final ok = await showModalBottomSheet<bool>(
        context: nav.overlay!.context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        isDismissible: false,
        enableDrag: false,
        builder: (_) =>
            AccountSheet(en: DemoBackend.instance.language == 'en', link: uri),
      );
      if (ok == true && mounted) setState(() {});
    } finally {
      _processing = false;
    }
  }

  @override
  void dispose() {
    _links?.cancel();
    super.dispose();
  }

  void _setLanguage(String lang) {
    setState(() {
      DemoBackend.instance.language = lang;
      if (DemoBackend.instance.currentUser != null) {
        DemoBackend.instance.currentUser!.language = lang;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isSignedIn = DemoBackend.instance.currentUser != null;

    return AnimatedBuilder(
      animation: Listenable.merge([
        ThemeModeController.instance,
        Studio.instance,
        OtaContentService.instance.revision,
      ]),
      builder: (context, _) {
        return MaterialApp(
          title: 'QuiZapp',
          navigatorKey: _nav,
          navigatorObservers: [_observer],
          themeAnimationDuration: Studio.instance.motion
              ? kThemeAnimationDuration
              : Duration.zero,
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                disableAnimations:
                    media.disableAnimations || !Studio.instance.motion,
              ),
              child: Projection(child: child!),
            );
          },
          debugShowCheckedModeBanner: false,
          themeMode: ThemeModeController.instance.mode,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          home: Flourish(
            key: ValueKey(isSignedIn),
            child: isSignedIn
                ? HomeScreen(
                    onLoggedOut: () => setState(() {}),
                    onLanguageChanged: _setLanguage,
                  )
                : LoginScreen(
                    onSignedIn: () => setState(() {}),
                    onLanguageChanged: _setLanguage,
                  ),
          ),
        );
      },
    );
  }
}
