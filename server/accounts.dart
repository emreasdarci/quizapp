import 'dart:async';
import 'dart:convert';
import 'dart:io';

class Membership {
  const Membership(this.player, this.blocked);
  final String player;
  final Set<String> blocked;
  bool excludes(Membership other) =>
      player == other.player ||
      blocked.contains(other.player) ||
      other.blocked.contains(player);
}

typedef Authenticate = Future<Membership> Function(String token);

Authenticate verifier(Map<String, String> env) {
  final origin = Uri.parse(env['SUPABASE_URL'] ?? '');
  final key = env['SUPABASE_PUBLISHABLE_KEY'] ?? '';
  if (origin.scheme != 'https' ||
      origin.host.isEmpty ||
      origin.userInfo.isNotEmpty ||
      !key.startsWith('sb_publishable_')) {
    throw StateError('Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY.');
  }
  return (token) async {
    if (token.isEmpty || token.length > 8192) throw const FormatException();
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final req = await http.postUrl(origin.resolve('/rest/v1/rpc/quiz_enter'));
      req.followRedirects = false;
      req.headers.set('apikey', key);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;
      req.write('{}');
      final response = await req.close().timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) throw const FormatException();
      final data = jsonDecode(
        await utf8.decoder
            .bind(response)
            .join()
            .timeout(const Duration(seconds: 3)),
      );
      return Membership(data['player'], Set<String>.from(data['blocked']));
    } finally {
      http.close(force: true);
    }
  };
}

// Only the standalone relay reads this server-side key.
class InboxStore {
  InboxStore(Map<String, String> env)
    : _url = Uri.parse(env['SUPABASE_URL']!),
      _secret = env['SUPABASE_SECRET_KEY'] ?? '' {
    if (_url.scheme != 'https' || !_secret.startsWith('sb_secret_')) {
      throw StateError('Server inbox credentials missing.');
    }
  }
  final Uri _url;
  final String _secret;
  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  Future<dynamic> call(String method, Map<String, dynamic> params) async {
    final req = await _http.postUrl(_url.resolve('/rest/v1/rpc/$method'));
    req.followRedirects = false;
    req.headers.set('apikey', _secret);
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(params));
    final response = await req.close().timeout(const Duration(seconds: 8));
    final content = await utf8.decoder
        .bind(response)
        .join()
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) throw StateError('Inbox unavailable');
    return content.isEmpty ? null : jsonDecode(content);
  }
}
