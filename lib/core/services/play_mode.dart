export 'privacy_notice.dart'
    show privacyUrl, supportEmail, websiteDomain, websiteUrl;
import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase/supabase.dart';

const serverUrl = String.fromEnvironment('QUIZ_SERVER');
const databaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://oeudnurtkhxxjivmmowj.supabase.co',
);
const publicKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_iUbk04CK96WOFgnH6SaIaA_GuXEzwoL',
);

const networkPreview =
    kDebugMode && bool.fromEnvironment('QUIZ_NETWORK_PREVIEW');
const accountsEnabled = databaseUrl != '' && publicKey != '';
const appleAuthEnabled = bool.fromEnvironment(
  'APPLE_AUTH_ENABLED',
  defaultValue: true,
);
const hasWssServer = serverUrl != '';
const liveEnabled = accountsEnabled || networkPreview;

const authCallback = 'com.dizifilmquiz.quizapp://auth/callback';
const _authBrowserChannel = MethodChannel('blog.quizapp.app/auth_browser');

bool isAccountLink(Uri uri) =>
    uri.scheme == 'com.dizifilmquiz.quizapp' &&
    uri.host == 'auth' &&
    uri.path == '/callback' &&
    !uri.hasPort &&
    uri.userInfo.isEmpty;

Future<Uri?> startOAuthSignIn(
  OAuthProvider provider, {
  SupabaseClient? client,
}) async {
  final res = await (client ?? accounts).auth.getOAuthSignInUrl(
    provider: provider,
    redirectTo: authCallback,
  );
  final callback = await _authBrowserChannel.invokeMethod<String>('openUrl', {
    'url': res.url.toString(),
    'callbackScheme': 'com.dizifilmquiz.quizapp',
  });
  if (callback != null && callback.isNotEmpty) {
    return Uri.tryParse(callback);
  }
  return null;
}

String deriveOAuthNickname(User user) {
  final meta = user.userMetadata;
  final candidates = [
    meta?['nickname'],
    meta?['full_name'],
    meta?['name'],
    meta?['preferred_username'],
  ];
  for (final raw in candidates) {
    if (raw is! String) continue;
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_ğüşöçıİĞÜŞÖÇ]'), '');
    if (cleaned.length >= 3) {
      return cleaned.length > 20 ? cleaned.substring(0, 20) : cleaned;
    }
  }
  final suffix = user.id.length >= 5 ? user.id.substring(0, 5) : user.id;
  return 'Sinefil_$suffix';
}

const _sessionStorageKey = 'quiz_supabase_session_v1';
const _secureStorage = FlutterSecureStorage();
StreamSubscription<AuthState>? _authSubscription;

// Keep the PKCE verifier available if the OS closes the app during verification.
class _VerifierStorage implements GotrueAsyncStorage {
  static const storage = _secureStorage;
  @override
  Future<String?> getItem({required String key}) =>
      storage.read(key: 'quiz_auth_$key');
  @override
  Future<void> setItem({required String key, required String value}) =>
      storage.write(key: 'quiz_auth_$key', value: value);
  @override
  Future<void> removeItem({required String key}) =>
      storage.delete(key: 'quiz_auth_$key');
}

class _SessionStorage implements GotrueAsyncStorage {
  final _values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => _values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    _values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _values.remove(key);
  }
}

Future<void> _persistSession(Session? session) async {
  try {
    if (session == null) {
      await _secureStorage.delete(key: _sessionStorageKey);
    } else {
      await _secureStorage.write(
        key: _sessionStorageKey,
        value: jsonEncode(session.toJson()),
      );
    }
  } catch (_) {}
}

SupabaseClient createAccounts(String url, String key) => SupabaseClient(
  url,
  key,
  authOptions: AuthClientOptions(
    pkceAsyncStorage: url == databaseUrl
        ? _VerifierStorage()
        : _SessionStorage(),
  ),
);
SupabaseClient? _client;
SupabaseClient get accounts {
  if (_client == null) {
    final client = createAccounts(databaseUrl, publicKey);
    _authSubscription?.cancel();
    _authSubscription = client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedOut) {
        unawaited(_persistSession(null));
      } else if (state.session != null) {
        unawaited(_persistSession(state.session));
      }
    });
    _client = client;
  }
  return _client!;
}

bool get signedInOnline =>
    accountsEnabled && _client?.auth.currentSession != null;

Future<User?> restoreOnlineSession() async {
  if (!accountsEnabled) return null;
  String? raw;
  try {
    raw = await _secureStorage.read(key: _sessionStorageKey);
  } catch (_) {
    return null;
  }
  if (raw == null || raw.isEmpty) return null;
  try {
    final res = await accounts.auth.recoverSession(raw);
    if (res.session != null) {
      await _persistSession(res.session);
    }
    return res.user ?? accounts.auth.currentUser;
  } on AuthException catch (e) {
    final status = e.statusCode;
    if (status == '400' || status == '401' || status == '403') {
      await _persistSession(null);
    }
    return null;
  } catch (_) {
    // Keep stored session on transient network/offline errors.
    return accounts.auth.currentUser;
  }
}

Map<String, dynamic>? unwrapRealtimePayload(dynamic raw) {
  if (raw is! Map) return null;
  final inner = raw['payload'];
  if (inner is Map) return Map<String, dynamic>.from(inner);
  return Map<String, dynamic>.from(raw);
}

bool validService(String url, String scheme) {
  final u = Uri.tryParse(url);
  return u != null &&
      u.scheme == scheme &&
      u.host.isNotEmpty &&
      u.userInfo.isEmpty &&
      !u.hasQuery &&
      !u.hasFragment &&
      (u.path.isEmpty || u.path == '/');
}

void checkConfiguration() {
  if (accountsEnabled &&
      (!validService(databaseUrl, 'https') ||
          !publicKey.startsWith('sb_publishable_'))) {
    throw StateError('Expected HTTPS Supabase URL and publishable key');
  }
  if (serverUrl.isNotEmpty && !validService(serverUrl, 'wss')) {
    throw StateError('Expected a WSS origin');
  }
}

Future<void> logoutOnline() async {
  await _persistSession(null);
  if (!signedInOnline) return;
  await accounts.auth.signOut(scope: SignOutScope.local);
}
