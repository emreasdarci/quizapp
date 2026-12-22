import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';

typedef Frame = Map<String, dynamic>;
final _random = Random.secure();
List<int> randomBytes(int n) => List.generate(n, (_) => _random.nextInt(256));
String randomId() =>
    randomBytes(16).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
String _encode(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');
bool validAddress(String id) {
  if (!RegExp(r'^[a-zA-Z0-9_-]{86}$').hasMatch(id)) return false;
  return _encode(base64Url.decode(base64Url.normalize(id))) == id;
}

List<int> _keys(String id) => base64Url.decode(base64Url.normalize(id));
List<int> _header(Frame f) => utf8.encode(
  jsonEncode([
    'QuiZapp/dm/v1',
    f['from'],
    f['to'],
    f['id'],
    f['op'],
    f['time'],
  ]),
);
List<int> _signed(Frame f) => [..._header(f), ...utf8.encode(f['box'])];
List<int> _challenge(String id, String nonce) =>
    utf8.encode(jsonEncode(['QuiZapp/login/v1', id, nonce]));
Future<bool> _verify(String id, List<int> data, String signature) async {
  if (!validAddress(id) || signature.length != 88) return false;
  return Ed25519().verify(
    data,
    signature: Signature(
      base64Decode(signature),
      publicKey: SimplePublicKey(
        _keys(id).take(32).toList(),
        type: KeyPairType.ed25519,
      ),
    ),
  );
}

Future<bool> verifyLogin(String id, String nonce, String signature) =>
    _verify(id, _challenge(id, nonce), signature);
Future<bool> verifyFrame(Frame f) async {
  if (f.length != 7 ||
      !validAddress(f['to']) ||
      f['from'] == f['to'] ||
      !RegExp(r'^[a-f0-9]{32}$').hasMatch(f['id']) ||
      f['time'] is! int ||
      !['send', 'undo', 'delivered', 'read'].contains(f['op']) ||
      f['box'] is! String ||
      f['box'].length > 6000 ||
      (f['op'] == 'send' || f['op'] == 'undo') != (f['box'] != '')) {
    return false;
  }
  return _verify(f['from'], _signed(f), f['sig']);
}

class DmIdentity {
  DmIdentity._(this.address, this._signer, this._exchange);
  final String address;
  final SimpleKeyPair _signer, _exchange;
  final _keysByPeer = <String, SecretKey>{};
  static Future<DmIdentity> restore(List<int> seed) async {
    if (seed.length != 64) throw const FormatException();
    final signer = await Ed25519().newKeyPairFromSeed(seed.sublist(0, 32));
    final exchange = await X25519().newKeyPairFromSeed(seed.sublist(32));
    return DmIdentity._(
      _encode([
        ...(await signer.extractPublicKey()).bytes,
        ...(await exchange.extractPublicKey()).bytes,
      ]),
      signer,
      exchange,
    );
  }

  Future<String> _sign(List<int> data) async =>
      base64Encode((await Ed25519().sign(data, keyPair: _signer)).bytes);
  Future<Frame> login(String nonce) async => {
    'address': address,
    'proof': await _sign(_challenge(address, nonce)),
  };
  Future<SecretKey> _key(String peer) async {
    if (!validAddress(peer) || peer == address) throw const FormatException();
    if (_keysByPeer.containsKey(peer)) return _keysByPeer[peer]!;
    final raw = await X25519().sharedSecretKey(
      keyPair: _exchange,
      remotePublicKey: SimplePublicKey(
        _keys(peer).sublist(32),
        type: KeyPairType.x25519,
      ),
    );
    try {
      if ((await raw.extractBytes()).every((b) => b == 0)) {
        throw const FormatException();
      }
      final pair = [address, peer]..sort();
      return _keysByPeer[peer] =
          await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
            secretKey: raw,
            nonce: utf8.encode('QuiZapp/dm/v1'),
            info: utf8.encode(jsonEncode(pair)),
          );
    } finally {
      raw.destroy();
    }
  }

  Future<Frame> event(
    String peer,
    String op, {
    String? id,
    String name = '',
    String text = '',
  }) async {
    final f = <String, dynamic>{
      'id': id ?? randomId(),
      'from': address,
      'to': peer,
      'op': op,
      'time': DateTime.now().millisecondsSinceEpoch,
      'box': '',
    };
    if (op == 'send' || op == 'undo') {
      if (text.length > 500 || op == 'send' && text.trim().isEmpty) {
        throw const FormatException();
      }
      final box = await AesGcm.with256bits().encrypt(
        utf8.encode(jsonEncode([name, op == 'undo' ? '' : text])),
        secretKey: await _key(peer),
        aad: _header(f),
      );
      f['box'] = base64Encode(box.concatenation());
    }
    f['sig'] = await _sign(_signed(f));
    return f;
  }

  Future<List<String>> open(Frame f) async {
    if ((f['from'] != address && f['to'] != address) || !await verifyFrame(f)) {
      throw const FormatException();
    }
    final peer = f['from'] == address ? f['to'] : f['from'];
    final box = SecretBox.fromConcatenation(
      base64Decode(f['box']),
      nonceLength: 12,
      macLength: 16,
    );
    final data = await AesGcm.with256bits().decrypt(
      box,
      secretKey: await _key(peer),
      aad: _header(f),
    );
    final result = List<String>.from(jsonDecode(utf8.decode(data)));
    if (result.length != 2 || result[0].length > 80 || result[1].length > 500) {
      throw const FormatException();
    }
    return result;
  }

  void dispose() {
    _signer.destroy();
    _exchange.destroy();
    for (final k in _keysByPeer.values) {
      k.destroy();
    }
    _keysByPeer.clear();
  }
}
