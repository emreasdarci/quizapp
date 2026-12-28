import 'dart:convert';
import 'dart:io';
import 'package:dizi_film_quiz/core/services/play_mode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase/supabase.dart';

void main() {
  test('Only the registered app callback opens account confirmation', () {
    expect(isAccountLink(Uri.parse('$authCallback?code=example')), isTrue);
    for (final url in [
      'https://auth/callback',
      'com.dizifilmquiz.quizapp://bad/callback',
      'com.dizifilmquiz.quizapp://auth/wrong',
    ]) {
      expect(isAccountLink(Uri.parse(url)), isFalse);
    }
  });
  test('Google and Apple OAuth URLs include PKCE challenge and app callback', () async {
    final client = createAccounts(
      'https://example.supabase.co',
      'sb_publishable_fixture',
    );
    try {
      for (final provider in [OAuthProvider.google, OAuthProvider.apple]) {
        final res = await client.auth.getOAuthSignInUrl(
          provider: provider,
          redirectTo: authCallback,
        );
        final uri = Uri.parse(res.url.toString());
        expect(uri.path, '/auth/v1/authorize');
        expect(uri.queryParameters['provider'], provider.name);
        expect(uri.queryParameters['redirect_to'], authCallback);
        expect(uri.queryParameters['code_challenge'], isNotEmpty);
      }
    } finally {
      await client.dispose();
    }
  });
  test('OAuth nickname derivation sanitizes full name and falls back safely', () {
    final named = User(
      id: '12345678-abcd',
      appMetadata: const {},
      userMetadata: const {'full_name': 'Emre Asdarci!'},
      aud: 'authenticated',
      createdAt: '2026-12-27T00:00:00Z',
    );
    expect(deriveOAuthNickname(named), 'Emre_Asdarci');
    final anonymous = User(
      id: '98765432-abcd',
      appMetadata: const {},
      userMetadata: const {'full_name': '!!'},
      aud: 'authenticated',
      createdAt: '2026-12-27T00:00:00Z',
    );
    expect(deriveOAuthNickname(anonymous), 'Sinefil_98765');
  });
  test(
    'Supabase signup, code verification, recovery and authenticated RPC use the intended endpoints',
    () async {
      final api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final client = createAccounts(
        'http://127.0.0.1:${api.port}',
        'sb_publishable_fixture',
      );
      const user = {
        'id': 'player',
        'aud': 'authenticated',
        'created_at': '2026-12-01T00:00:00Z',
        'email': 'user@example.com',
      };
      const session = {
        'access_token': 'fixture',
        'refresh_token': 'refresh',
        'expires_in': 3600,
        'token_type': 'bearer',
        'user': user,
      };
      final paths = <String>[];
      api.listen((req) async {
        final path = req.uri.path;
        paths.add(path);
        final raw = await utf8.decoder.bind(req).join();
        if (path.endsWith('signup') || path.endsWith('recover')) {
          expect(jsonDecode(raw)['code_challenge'], isNotEmpty);
        }
        if (path.endsWith('quiz_enter')) {
          expect(req.headers.value('authorization'), 'Bearer fixture');
        }
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(switch (path) {
            '/auth/v1/signup' => user,
            '/auth/v1/token' => session,
            '/rest/v1/rpc/quiz_enter' => {'id': 'player'},
            _ => <String, dynamic>{},
          }),
        );
        await req.response.close();
      });
      try {
        final auth = client.auth;
        const mail = 'user@example.com';
        final signup = await auth.signUp(
          email: mail,
          password: 'fixture-password',
        );
        expect(signup.session, isNull);
        await auth.exchangeCodeForSession('signup-fixture');
        expect(auth.currentUser?.id, 'player');
        expect((await client.rpc('quiz_enter'))['id'], 'player');
        await auth.resetPasswordForEmail(mail, redirectTo: authCallback);
        final recovery = await auth.exchangeCodeForSession('recovery-fixture');
        expect(recovery.redirectType, AuthChangeEvent.passwordRecovery.name);
        await auth.signInWithPassword(
          email: mail,
          password: 'fixture-password',
        );
        expect(
          paths,
          containsAll([
            '/auth/v1/signup',
            '/auth/v1/recover',
            '/auth/v1/token',
          ]),
        );
      } finally {
        await client.dispose();
        await api.close(force: true);
      }
    },
  );
}
