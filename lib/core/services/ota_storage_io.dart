import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

Future<Directory> _otaDir() async {
  final base = await getApplicationSupportDirectory();
  final dir = Directory('${base.path}${Platform.pathSeparator}ota_content');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

Future<({int version, String sha256, String? coversBaseUrl, String rawJson})?>
readCachedPack() async {
  try {
    final dir = await _otaDir();
    final metaFile = File('${dir.path}${Platform.pathSeparator}meta.json');
    final packFile = File('${dir.path}${Platform.pathSeparator}quiz_pack.json');
    if (!await metaFile.exists() || !await packFile.exists()) return null;
    final meta = jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>;
    final version = (meta['version'] as num?)?.toInt() ?? 0;
    final sha = (meta['sha256'] as String?) ?? '';
    if (version <= 0 || sha.isEmpty) return null;
    final rawJson = await packFile.readAsString();
    if (rawJson.isEmpty) return null;
    return (
      version: version,
      sha256: sha,
      coversBaseUrl: meta['coversBaseUrl'] as String?,
      rawJson: rawJson,
    );
  } catch (_) {
    return null;
  }
}

Future<void> writeCachedPack({
  required int version,
  required String sha256,
  required String coversBaseUrl,
  required String rawJson,
}) async {
  final dir = await _otaDir();
  final packTmp = File('${dir.path}${Platform.pathSeparator}quiz_pack.json.tmp');
  final packFile = File('${dir.path}${Platform.pathSeparator}quiz_pack.json');
  final metaTmp = File('${dir.path}${Platform.pathSeparator}meta.json.tmp');
  final metaFile = File('${dir.path}${Platform.pathSeparator}meta.json');

  await packTmp.writeAsString(rawJson, flush: true);
  await packTmp.rename(packFile.path);

  await metaTmp.writeAsString(
    jsonEncode({
      'version': version,
      'sha256': sha256,
      'coversBaseUrl': coversBaseUrl,
      'savedAt': DateTime.now().toUtc().toIso8601String(),
    }),
    flush: true,
  );
  await metaTmp.rename(metaFile.path);
}

Uint8List gunzipBytes(Uint8List bytes) => Uint8List.fromList(gzip.decode(bytes));
