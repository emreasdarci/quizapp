export 'privacy_notice.dart'
    show privacyUrl, supportEmail, websiteDomain, websiteUrl;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart';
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
const liveEnabled = (accountsEnabled && serverUrl != '') || networkPreview;

const authCallback = 'com.dizifilmquiz.quizapp://auth/callback';
bool isAccountLink(Uri uri) =>
    uri.scheme == 'com.dizifilmquiz.quizapp' &&
    uri.host == 'auth' &&
    uri.path == '/callback' &&
    !uri.hasPort &&
    uri.userInfo.isEmpty;

// Keep the PKCE verifier available if the OS closes the app during verification.
class _VerifierStorage implements GotrueAsyncStorage {
  static const storage = FlutterSecureStorage();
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
SupabaseClient get accounts =>
    _client ??= createAccounts(databaseUrl, publicKey);
bool get signedInOnline =>
    accountsEnabled && _client?.auth.currentSession != null;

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
  if (!signedInOnline) return;
  await accounts.auth.signOut(scope: SignOutScope.local);
}
