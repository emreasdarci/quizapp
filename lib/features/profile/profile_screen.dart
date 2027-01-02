import 'dart:async';
import '../social/dm_client.dart';
import '../privacy/privacy.dart';
import '../../core/services/ota_content_service.dart';
import '../../core/services/play_mode.dart';
import '../../core/services/social_hub_service.dart';
import '../../core/widgets/cover_image.dart';
import '../../core/widgets/screen_print.dart';
import '../home/marquee.dart';
import 'social_links.dart';
import '../../core/widgets/projection.dart';
import '../../core/services/studio.dart';
import '../../core/widgets/motion.dart';
import 'package:flutter/material.dart';
import '../../core/l10n/app_translations.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/theme/theme_controller.dart';
import 'avatar_picker_sheet.dart';
import 'favorite_shows_picker.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.onSignedOut,
    required this.onLanguageChanged,
  });
  final ValueChanged<String> onLanguageChanged;
  final VoidCallback? onSignedOut;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _t(String key) =>
      AppTranslations.instance.t(DemoBackend.instance.language, key);

  void _leave() {
    if (widget.onSignedOut != null) {
      widget.onSignedOut!();
    } else {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _editFavoriteShows() async {
    final backend = DemoBackend.instance;
    final currentIds = backend.currentUser?.favoriteShowIds ?? const <String>[];
    final picked = await FavoriteShowsPickerSheet.show(
      context,
      initialSelectedIds: currentIds,
    );
    if (picked != null && picked.isNotEmpty && mounted) {
      backend.updateFavoriteShows(picked);
      unawaited(SocialHubService.instance.syncMyProfile());
      setState(() {});
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final online =
        accountsEnabled && DemoBackend.instance.currentUser!.uid != 'local';
    final en = DemoBackend.instance.language == 'en';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          online
              ? _t('account_deletion.confirm_title')
              : (en ? 'Delete local profile?' : 'Yerel profil silinsin mi?'),
        ),
        content: Text(
          online
              ? _t('account_deletion.confirm_body')
              : (en
                    ? 'All local player data and events will be deleted.'
                    : 'Bu cihazdaki oyuncu kaydın ve etkinliklerin silinir. Bu işlem geri alınamaz.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_t('account_deletion.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTokens.wrong),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_t('account_deletion.confirm_action')),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final uid = DemoBackend.instance.currentUser!.uid;
      try {
        if (online) {
          if (!signedInOnline || accounts.auth.currentUser?.id != uid) {
            throw StateError('Session changed');
          }
          await accounts.rpc('quiz_delete_me');
          try {
            await DmClient.erase(uid);
          } catch (_) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    en
                        ? 'Device key removal failed'
                        : 'Cihazdaki anahtar silinemedi',
                  ),
                ),
              );
            }
          }
          try {
            await logoutOnline();
          } catch (_) {}
        }
        if (!await DemoBackend.instance.removeLocal(uid)) {
          throw StateError('Storage');
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                en
                    ? 'Deletion incomplete. Try again or contact $supportEmail'
                    : 'Silme tamamlanamadı. Tekrar dene veya $supportEmail adresine yaz.',
              ),
            ),
          );
        }
        return;
      }
      if (!mounted) return;
      _leave();
    }
  }

  @override
  Widget build(BuildContext context) {
    final backend = DemoBackend.instance;
    final user = backend.currentUser!;
    final lang = backend.language;
    final isEn = lang == 'en';
    final favorites = backend.favoriteShows;

    final c = QuiZappColors.of(context);
    final isDark = ThemeModeController.instance.isDark;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(title: StudioTitle(_t('profile.title'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              ScreenPrint(
                asset: favorites.isNotEmpty
                    ? favorites.first.coverAsset
                    : 'assets/images/covers/movie_047.jpg',
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(17, 24, 17, 18),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Flourish(
                            key: ValueKey(user.avatarAsset),
                            accent: Accent.pulse,
                            child: CircleAvatar(
                              radius: 34,
                              backgroundColor: amber,
                              child: CircleAvatar(
                                radius: 31,
                                backgroundImage: AssetImage(user.avatarAsset),
                              ),
                            ),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.username,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: posterType.copyWith(
                                    color: Colors.white,
                                    fontSize: 26,
                                  ),
                                ),
                                Text(
                                  user.league,
                                  style: const TextStyle(
                                    color: amber,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton.filled(
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black45,
                              foregroundColor: Colors.white,
                            ),
                            tooltip: isEn ? 'Choose avatar' : 'Avatar seç',
                            onPressed: () async {
                              final picked =
                                  await showModalBottomSheet<DemoAvatar>(
                                    context: context,
                                    isScrollControlled: true,
                                    backgroundColor: c.surface,
                                    shape: const RoundedRectangleBorder(
                                      borderRadius: BorderRadius.vertical(
                                        top: Radius.circular(22),
                                      ),
                                    ),
                                    builder: (_) => const AvatarPickerSheet(),
                                  );
                              if (picked != null && mounted) {
                                backend.updateUserAvatar(picked.assetPath);
                                unawaited(SocialHubService.instance.syncMyProfile());
                                setState(() {});
                              }
                            },
                            icon: const Icon(Icons.edit_outlined, size: 19),
                          ),
                        ],
                      ),
                      const Divider(height: 26, color: Colors.white30),
                      Row(
                        children: [
                          for (final item in [
                            ('${user.coins}', _t('profile.coins')),
                            ('${user.points}', _t('profile.points')),
                            (
                              '${user.totalCorrect}',
                              isEn ? 'Correct' : 'Doğru',
                            ),
                          ])
                            Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    item.$1,
                                    style: posterType.copyWith(
                                      fontSize: 26,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Text(
                                    item.$2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Text(
                  user.email.isEmpty
                      ? (isEn ? 'Offline player' : 'Çevrimdışı oyuncu')
                      : user.email,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
              ),
              const SizedBox(height: 12),
              if (signedInOnline || networkPreview)
                SocialLinks(key: ValueKey(user.uid), uid: user.uid),
              const SizedBox(height: 12),

              // Favori Yapımlarım Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.favorite_outline_rounded,
                            color: AppTokens.gold,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isEn
                                      ? 'My Favorite Titles'
                                      : 'Favori Yapımlarım',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  isEn
                                      ? 'Pinned to your home screen'
                                      : 'Ana sayfada görünür',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: c.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _editFavoriteShows,
                            icon: const Icon(Icons.edit_rounded, size: 16),
                            label: Text(isEn ? 'Change' : 'Değiştir'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 132,
                        child: Row(
                          children: List.generate(4, (index) {
                            final show = index < favorites.length
                                ? favorites[index]
                                : null;
                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: index < 3 ? 10 : 0,
                                ),
                                child: GestureDetector(
                                  onTap: _editFavoriteShows,
                                  child: _buildFavoriteCoverTile(show, isEn),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              Text(
                isEn ? 'Studio settings' : 'Stüdyo ayarları',
                style: TextStyle(
                  fontSize: 21,
                  fontFamily: 'DM',
                  fontWeight: FontWeight.bold,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              ListenableBuilder(
                listenable: Studio.instance,
                builder: (context, _) => Column(
                  children: [
                    SwitchListTile(
                      key: const Key('sound'),
                      title: Text(isEn ? 'Sound' : 'Ses'),
                      secondary: Icon(
                        Studio.instance.sound
                            ? Icons.volume_up_outlined
                            : Icons.volume_off_outlined,
                      ),
                      value: Studio.instance.sound,
                      onChanged: Studio.instance.setSound,
                    ),
                    const Divider(),
                    SwitchListTile(
                      key: const Key('motion'),
                      title: Text(isEn ? 'Animations' : 'Animasyonlar'),
                      secondary: const Icon(Icons.motion_photos_on_outlined),
                      value: Studio.instance.motion,
                      onChanged: Studio.instance.setMotion,
                    ),
                    const Divider(),
                    SwitchListTile(
                      title: Text(isEn ? 'Dark theme' : 'Koyu tema'),
                      secondary: const Icon(Icons.dark_mode_outlined),
                      value: isDark,
                      onChanged: (on) {
                        ThemeModeController.instance.setMode(
                          on ? ThemeMode.dark : ThemeMode.light,
                        );
                        setState(() {});
                      },
                    ),
                    if (accountsEnabled && signedInOnline) ...[
                      const Divider(),
                      SwitchListTile(
                        title: Text(
                          isEn
                              ? 'Open to random duel invites'
                              : 'Rastgele düello davetlerine açığım',
                        ),
                        subtitle: Text(
                          isEn
                              ? 'Online players can invite you when you are not in a match'
                              : 'Yarışmada değilken çevrimiçi oyuncular seni düelloya davet edebilir',
                        ),
                        secondary: const Icon(Icons.bolt_rounded),
                        value: SocialHubService.instance.allowRandomInvites,
                        onChanged: (on) async {
                          await SocialHubService.instance.syncMyProfile(
                            allowRandomInvites: on,
                          );
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ],
                ),
              ),
              Card(
                child: ListTile(
                  title: Text(_t('profile.language')),
                  trailing: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'tr', label: Text('TR')),
                      ButtonSegment(value: 'en', label: Text('EN')),
                    ],
                    selected: {lang},
                    onSelectionChanged: (s) {
                      widget.onLanguageChanged(s.first);
                      setState(() {});
                    },
                  ),
                ),
              ),
              if (accountsEnabled) ...[
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.cloud_download_outlined),
                    title: Text(
                      isEn ? 'Question pack updates' : 'Soru paketi güncellemeleri',
                    ),
                    subtitle: Text(
                      isEn
                          ? 'v${backend.packVersion} · ${backend.shows.length} titles · ${backend.questions.length} questions'
                          : 'v${backend.packVersion} · ${backend.shows.length} yapım · ${backend.questions.length} soru',
                    ),
                    trailing: const Icon(Icons.refresh_rounded),
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final res = await OtaContentService.instance.syncNow(
                        force: true,
                      );
                      if (!mounted) return;
                      setState(() {});
                      final msg = switch (res.status) {
                        OtaSyncStatus.updated =>
                          isEn
                              ? 'Updated to v${res.version} (${res.questionCount} questions).'
                              : 'Soru paketi v${res.version} olarak güncellendi (${res.questionCount} soru).',
                        OtaSyncStatus.upToDate =>
                          isEn
                              ? 'Questions are already up to date (v${res.version}).'
                              : 'Soru paketi zaten güncel (v${res.version}).',
                        OtaSyncStatus.offlineOrFailed =>
                          isEn
                              ? 'Could not reach update server. Check your connection.'
                              : 'Güncelleme kontrol edilemedi. İnternetini kontrol et.',
                        OtaSyncStatus.disabled =>
                          isEn
                              ? 'Cloud updates unavailable.'
                              : 'Bulut güncellemesi kullanılamıyor.',
                      };
                      messenger.showSnackBar(SnackBar(content: Text(msg)));
                    },
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: Text(
                    isEn ? 'Privacy & support' : 'Gizlilik ve destek',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showPrivacy(context, isEn),
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () async {
                  if (signedInOnline) {
                    try {
                      await logoutOnline();
                    } catch (_) {
                      if (signedInOnline) return;
                    }
                  }
                  if (!mounted) return;
                  unawaited(backend.clearActiveSession());
                  backend.endSession();
                  _leave();
                },
                icon: const Icon(Icons.logout),
                label: Text(_t('profile.logout')),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppTokens.wrong),
                onPressed: _confirmDeleteAccount,
                icon: const Icon(Icons.delete_forever),
                label: Text(
                  signedInOnline
                      ? _t('account_deletion.button')
                      : (isEn ? 'Delete local profile' : 'Yerel profili sil'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFavoriteCoverTile(DemoShow? show, bool isEn) {
    final c = QuiZappColors.of(context);
    if (show == null) {
      return Container(
        decoration: BoxDecoration(
          color: c.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Center(child: Icon(Icons.add_rounded, color: c.textSecondary)),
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
              color: c.surfaceMuted,
              alignment: Alignment.center,
              child: Icon(Icons.movie_rounded, color: c.textSecondary),
            ),
          ),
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
                stops: [0.35, 0.65, 1.0],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border),
            ),
          ),
          Positioned(
            left: 6,
            right: 6,
            bottom: 6,
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 1.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
