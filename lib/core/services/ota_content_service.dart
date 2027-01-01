import 'dart:async';
import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'demo_backend.dart';
import 'ota_storage_stub.dart' if (dart.library.io) 'ota_storage_io.dart';
import 'play_mode.dart';

enum OtaSyncStatus { updated, upToDate, offlineOrFailed, disabled }

class OtaSyncResult {
  const OtaSyncResult({
    required this.status,
    required this.version,
    this.showCount = 0,
    this.questionCount = 0,
    this.notesTr = '',
    this.notesEn = '',
  });
  final OtaSyncStatus status;
  final int version;
  final int showCount;
  final int questionCount;
  final String notesTr;
  final String notesEn;
}

/// Over-The-Air (OTA) Supabase content sync for quiz packs and cover images.
/// Allows publishing new questions, shows, and covers directly via Supabase
/// without shipping a new App Store or Google Play app update.
class OtaContentService {
  OtaContentService._();
  static final OtaContentService instance = OtaContentService._();

  static const String bucketName = 'quiz-content';

  /// Increments whenever a newer OTA pack is applied in memory so UI rebuilds.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  int activeVersion = 1;
  String? activeSha256;
  String _coversBaseUrl =
      '$databaseUrl/storage/v1/object/public/$bucketName/covers';
  bool _syncing = false;

  String get coversBaseUrl => _coversBaseUrl;

  /// Resolves a cover asset path to a Supabase Storage public CDN URL when the
  /// file was delivered via OTA and is not bundled in the app's AssetManifest.
  String? remoteCoverUrl(String assetPath) {
    if (!accountsEnabled) return null;
    if (assetPath.startsWith('https://')) return assetPath;
    final clean = assetPath.trim();
    if (clean.isEmpty) return null;
    final fileName = clean.split('/').last;
    if (!RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(fileName)) return null;
    return '$_coversBaseUrl/$fileName';
  }

  /// Checks local disk cache during startup. Returns cached JSON only if its
  /// version is strictly newer than the bundled asset pack.
  Future<({int version, String rawJson})?> loadNewerCachedPack({
    required int bundledVersion,
  }) async {
    activeVersion = bundledVersion;
    final cached = await readCachedPack();
    if (cached == null || cached.version <= bundledVersion) return null;
    activeVersion = cached.version;
    activeSha256 = cached.sha256;
    if (cached.coversBaseUrl != null && cached.coversBaseUrl!.isNotEmpty) {
      _coversBaseUrl = cached.coversBaseUrl!;
    }
    return (version: cached.version, rawJson: cached.rawJson);
  }

  static bool isValidStoragePath(String path) =>
      RegExp(r'^[a-zA-Z0-9._/-]+$').hasMatch(path) && !path.contains('..');

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  /// Checks Supabase `public.quiz_content_releases` for a newer published quiz
  /// pack, downloads it from Storage, verifies SHA-256, caches atomically on
  /// disk, and hot-reloads `DemoBackend` without requiring an app restart.
  Future<OtaSyncResult> syncNow({bool force = false}) async {
    if (!accountsEnabled || kIsWeb) {
      return OtaSyncResult(
        status: OtaSyncStatus.disabled,
        version: activeVersion,
      );
    }
    if (_syncing) {
      return OtaSyncResult(
        status: OtaSyncStatus.upToDate,
        version: activeVersion,
      );
    }
    _syncing = true;
    try {
      final row = await accounts
          .from('quiz_content_releases')
          .select(
            'version, pack_path, covers_prefix, sha256, show_count, question_count, notes_tr, notes_en',
          )
          .eq('published', true)
          .order('version', ascending: false)
          .limit(1)
          .maybeSingle()
          .timeout(const Duration(seconds: 12));

      if (row == null) {
        return OtaSyncResult(
          status: OtaSyncStatus.upToDate,
          version: activeVersion,
        );
      }

      final remoteVersion = (row['version'] as num).toInt();
      final packPath = (row['pack_path'] as String? ?? '').trim();
      final coversPrefix = (row['covers_prefix'] as String? ?? 'covers')
          .trim()
          .replaceAll(RegExp(r'^/+|/+$'), '');
      final expectedSha = (row['sha256'] as String? ?? '').trim().toLowerCase();
      final notesTr = (row['notes_tr'] as String? ?? '').trim();
      final notesEn = (row['notes_en'] as String? ?? '').trim();

      if (!isValidStoragePath(packPath) ||
          !isValidStoragePath(coversPrefix) ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(expectedSha)) {
        return OtaSyncResult(
          status: OtaSyncStatus.offlineOrFailed,
          version: activeVersion,
        );
      }

      final nextCoversBase =
          '$databaseUrl/storage/v1/object/public/$bucketName/$coversPrefix';
      _coversBaseUrl = nextCoversBase;

      if (!force &&
          remoteVersion <= activeVersion &&
          (activeSha256 == null || activeSha256 == expectedSha)) {
        return OtaSyncResult(
          status: OtaSyncStatus.upToDate,
          version: activeVersion,
          showCount: DemoBackend.instance.shows.length,
          questionCount: DemoBackend.instance.questions.length,
        );
      }

      final downloaded = await accounts.storage
          .from(bucketName)
          .download(packPath)
          .timeout(const Duration(seconds: 45));

      final digest = await Sha256().hash(downloaded);
      final actualSha = _hex(digest.bytes);
      if (actualSha != expectedSha) {
        return OtaSyncResult(
          status: OtaSyncStatus.offlineOrFailed,
          version: activeVersion,
        );
      }

      final rawBytes = packPath.endsWith('.gz')
          ? gunzipBytes(downloaded)
          : downloaded;
      final jsonStr = utf8.decode(rawBytes);

      // Parse & apply atomically in DemoBackend before persisting to disk.
      final applied = await DemoBackend.instance.applyPackJsonString(
        jsonStr,
        packVersion: remoteVersion,
      );
      if (!applied) {
        return OtaSyncResult(
          status: OtaSyncStatus.offlineOrFailed,
          version: activeVersion,
        );
      }

      await writeCachedPack(
        version: remoteVersion,
        sha256: expectedSha,
        coversBaseUrl: nextCoversBase,
        rawJson: jsonStr,
      );

      activeVersion = remoteVersion;
      activeSha256 = expectedSha;
      revision.value++;

      return OtaSyncResult(
        status: OtaSyncStatus.updated,
        version: remoteVersion,
        showCount: DemoBackend.instance.shows.length,
        questionCount: DemoBackend.instance.questions.length,
        notesTr: notesTr,
        notesEn: notesEn,
      );
    } catch (_) {
      return OtaSyncResult(
        status: OtaSyncStatus.offlineOrFailed,
        version: activeVersion,
      );
    } finally {
      _syncing = false;
    }
  }
}
