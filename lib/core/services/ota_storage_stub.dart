import 'dart:typed_data';

Future<({int version, String sha256, String? coversBaseUrl, String rawJson})?>
readCachedPack() async => null;

Future<void> writeCachedPack({
  required int version,
  required String sha256,
  required String coversBaseUrl,
  required String rawJson,
}) async {}

Uint8List gunzipBytes(Uint8List bytes) =>
    throw UnsupportedError('Gzip decode is not supported on web stub');
