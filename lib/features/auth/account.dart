import '../privacy/privacy.dart';
import '../../core/services/privacy_notice.dart';
import '../../core/services/message_moderation_service.dart';
import 'package:flutter/material.dart';
import 'package:supabase/supabase.dart';
import '../../core/services/demo_backend.dart';
import '../../core/services/play_mode.dart';

class AccountSheet extends StatefulWidget {
  const AccountSheet({super.key, required this.en, this.link});
  final Uri? link;
  final bool en;
  @override
  State<AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<AccountSheet> {
  final nickname = TextEditingController(),
      email = TextEditingController(),
      secret = TextEditingController();
  bool register = false,
      accepted = false,
      busy = false,
      recovery = false,
      sent = false;
  String? error;
  bool resetting = false;
  @override
  void initState() {
    super.initState();
    if (widget.link != null) {
      busy = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) verifyLink(widget.link!);
      });
    }
  }

  Future<void> verifyLink(Uri link) async {
    try {
      if (link.queryParameters['error'] == 'access_denied') {
        if (mounted) {
          setState(() {
            busy = false;
            error = t('Giriş iptal edildi.', 'Sign-in cancelled.');
          });
        }
        return;
      }
      final code = link.queryParameters['code'];
      if (!isAccountLink(link) || code == null || code.isEmpty) {
        throw const FormatException();
      }
      final result = await accounts.auth.exchangeCodeForSession(code);
      if (!mounted) {
        await logoutOnline();
        return;
      }
      if (result.redirectType == AuthChangeEvent.passwordRecovery.name) {
        setState(() {
          resetting = true;
          recovery = true;
          busy = false;
        });
      } else {
        await finishLogin();
      }
    } catch (_) {
      try {
        await logoutOnline();
      } catch (_) {}
      if (mounted) {
        setState(() {
          busy = false;
          error = t(
            'Bağlantı geçersiz veya süresi dolmuş. Aynı cihazda yeni bir bağlantı iste ya da giriş yap.',
            'Link invalid or expired. Request a new link on this device or sign in.',
          );
        });
      }
    }
  }

  String t(String tr, String en) => widget.en ? en : tr;

  @override
  void dispose() {
    for (final c in [email, secret, nickname]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> finishLogin() async {
    final user = accounts.auth.currentUser!;
    final mail = user.email ?? '';
    final profile = await accounts.rpc('quiz_enter');
    if (profile['id'] != user.id) throw StateError('Invalid profile');
    if (!mounted) {
      await logoutOnline();
      return;
    }
    final b = DemoBackend.instance;
    if (!b.resumeLocal(uid: user.id, email: mail)) {
      final candidate = deriveOAuthNickname(user);
      final safeName = MessageModerationService.instance
              .evaluate(candidate)
              .allowed
          ? candidate
          : 'Sinefil_${user.id.substring(0, 5)}';
      b.signIn(
        username: safeName,
        email: mail,
        accountId: user.id,
        action: 'online',
      );
    }
    Navigator.pop(context, true);
  }

  Future<void> signInWithProvider(OAuthProvider provider) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final callback = await startOAuthSignIn(provider);
      if (callback != null && mounted) {
        await verifyLink(callback);
        return;
      }
      if (mounted) setState(() => busy = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = t(
            'Giriş penceresi açılamadı. İnternet bağlantını kontrol edip tekrar dene.',
            'Could not open sign-in. Check your connection and try again.',
          );
        });
      }
    }
  }

  Future<void> submit() async {
    final mail = email.text.trim();
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (resetting) {
        if (secret.text.length < 8) {
          throw FormatException(
            t('En az 8 karakter kullan.', 'Use at least 8 characters.'),
          );
        }
        await accounts.auth.updateUser(UserAttributes(password: secret.text));
        await finishLogin();
        return;
      }
      if (!RegExp(r'^[^@ ]+@[^@ ]+\.[^@ ]+$').hasMatch(mail)) {
        throw FormatException(t('E-postanı kontrol et.', 'Check your email.'));
      }
      if (recovery && !sent) {
        await accounts.auth.resetPasswordForEmail(
          mail,
          redirectTo: authCallback,
        );
        if (mounted) setState(() => sent = true);
        return;
      }
      if (secret.text.length < 8) {
        throw FormatException(
          t('En az 8 karakter kullan.', 'Use at least 8 characters.'),
        );
      }
      if (register && !sent) {
        final nick = nickname.text.trim();
        if (!RegExp(r'^[a-zA-Z0-9_ğüşöçıİĞÜŞÖÇ]{3,20}$').hasMatch(nick) ||
            !MessageModerationService.instance.evaluate(nick).allowed) {
          throw FormatException(
            t(
              'Takma ad için 3–20 harf, rakam veya alt çizgi kullan.',
              'Choose a nickname with 3–20 letters, numbers or underscores.',
            ),
          );
        }
        final r = await accounts.auth.signUp(
          data: {'nickname': nick, 'notice_version': noticeVersion},
          emailRedirectTo: authCallback,
          email: mail,
          password: secret.text,
        );
        if (r.session == null) {
          if (mounted) setState(() => sent = true);
          return;
        }
      } else {
        await accounts.auth.signInWithPassword(
          email: mail,
          password: secret.text,
        );
      }
      await finishLogin();
    } catch (e) {
      if (!resetting) {
        try {
          await logoutOnline();
        } catch (_) {}
      }
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e.message
              : e is AuthException && e.statusCode == '429'
              ? t(
                  'E-posta sınırına ulaşıldı. Lütfen daha sonra tekrar dene.',
                  'Email limit reached. Please try later.',
                )
              : e is AuthException && e.code == 'email_not_confirmed'
              ? t(
                  'Giriş yapmadan önce e-postandaki bağlantıyı aç.',
                  'Confirm your email before signing in.',
                )
              : t(
                  'İşlem tamamlanamadı. Bağlantını, e-posta ve giriş bilgilerini kontrol et.',
                  'Could not continue. Check your connection, email and credentials.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy && !resetting,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        22,
        6,
        22,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              recovery
                  ? t('Şifremi yenile', 'Reset password')
                  : register
                  ? t('Hesap oluştur', 'Create account')
                  : t('Oyuncu girişi', 'Sign in'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            Text(
              t(
                'Hesap işlemlerinde e-posta, şifre, varsa takma ad ve oturum bilgilerini Almanya’daki Supabase projesinde işleriz. Hesapsız da oynayabilirsin.',
                'For accounts, we process your email, password, nickname if provided and session data via Supabase in Germany. You can also play offline.',
              ),
            ),
            PrivacyLink(en: widget.en),
            if (!sent && !recovery && !resetting) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('oauth_google_button'),
                onPressed: busy || (register && !accepted)
                    ? null
                    : () => signInWithProvider(OAuthProvider.google),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 50),
                ),
                icon: const Icon(Icons.g_mobiledata_rounded, size: 28),
                label: Text(
                  t('Google ile devam et', 'Continue with Google'),
                ),
              ),
              if (appleAuthEnabled) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const ValueKey('oauth_apple_button'),
                  onPressed: busy || (register && !accepted)
                      ? null
                      : () => signInWithProvider(OAuthProvider.apple),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 50),
                  ),
                  icon: const Icon(Icons.apple, size: 22),
                  label: Text(
                    t('Apple ile devam et', 'Continue with Apple'),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        t('veya e-posta ile', 'or with email'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
              ),
            ],
            if (register) ...[
              TextField(
                controller: nickname,
                maxLength: 20,
                enabled: !busy && !sent,
                decoration: InputDecoration(
                  labelText: t('Takma ad', 'Nickname'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (!resetting)
              TextField(
                controller: email,
                enabled: !busy && !sent,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(labelText: t('E-posta', 'Email')),
              ),
            if (sent)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  t(
                    'E-postana gelen bağlantıyı bu cihazda aç. Bağlantı 10 dakika geçerli.',
                    'Open the link in your email on this device within 10 minutes.',
                  ),
                ),
              ),
            if ((!recovery && !sent) || resetting) ...[
              const SizedBox(height: 12),
              TextField(
                controller: secret,
                enabled: !busy && !(register && sent),
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: [
                  register || recovery
                      ? AutofillHints.newPassword
                      : AutofillHints.password,
                ],
                decoration: InputDecoration(
                  labelText: recovery
                      ? t('Yeni şifre', 'New password')
                      : t('Şifre', 'Password'),
                ),
              ),
            ],
            if (register && !sent)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: accepted,
                onChanged: busy
                    ? null
                    : (v) => setState(() => accepted = v == true),
                title: Text(
                  t(
                    'Hakaret, taciz, nefret söylemi, cinsel içerik, spam ve izinsiz kişisel veri paylaşımı yasaktır. Kuralları kabul ediyorum.',
                    'No abuse, harassment, hate speech, sexual content, spam or unauthorized personal data. I accept these rules.',
                  ),
                ),
              ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 16),
            if (!sent)
              FilledButton(
                onPressed: busy || (register && !accepted) ? null : submit,
                child: Text(
                  busy
                      ? t('Bekle…', 'One moment…')
                      : recovery && !resetting
                      ? t('Bağlantı gönder', 'Send link')
                      : t('Devam et', 'Continue'),
                ),
              ),
            if (!sent && !register && !recovery)
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        recovery = true;
                        secret.clear();
                        error = null;
                      }),
                child: Text(t('Şifremi unuttum', 'Forgot password')),
              ),
            if (resetting)
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        try {
                          await logoutOnline();
                        } finally {
                          if (context.mounted) Navigator.pop(context, false);
                        }
                      },
                child: Text(t('Vazgeç', 'Cancel')),
              )
            else
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        register = !register && !recovery;
                        recovery = false;
                        sent = false;
                        secret.clear();
                        error = null;
                      }),
                child: Text(
                  register || recovery
                      ? t('Girişe dön', 'Back to sign in')
                      : t('Hesap oluştur', 'Create account'),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
