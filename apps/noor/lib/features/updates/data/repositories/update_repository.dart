import 'dart:io';

import 'package:crypto/crypto.dart' show Digest, sha256;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/features/updates/data/datasources/apk_installer.dart';
import 'package:awan/features/updates/data/datasources/chunk_patch.dart';
import 'package:awan/features/updates/data/datasources/github_releases.dart';
import 'package:awan/features/updates/domain/entities/update_entities.dart';
import 'package:awan/features/updates/domain/entities/update_manifest.dart';

/// The update pipeline: read a static manifest, decide, download, verify,
/// validate the package identity/signature, then submit it to Android.
///
/// Runtime updates require an exact APK byte count and SHA-256. Missing or
/// mismatched integrity metadata is rejected rather than treated as optional.
/// The installer is never asked to install a package that failed validation.
class UpdateRepository {
  UpdateRepository({
    GithubReleases? releases,
    ApkInstallerBridge installer = const ApkInstallerBridge(),
    Dio? dio,
  })  : _releases = releases ?? GithubReleases(repo: AppConstants.updateRepo),
        _installer = installer,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(minutes: 10),
              ),
            );

  final GithubReleases _releases;
  final ApkInstallerBridge _installer;
  final Dio _dio;

  String get currentVersion => AppConstants.appVersion;

  Future<UpdateCheck> check() async {
    // Read the installed package first. Even when the manifest has not been
    // published yet, the UI can still report the actual installed version.
    InstalledAppInfo installed = const InstalledAppInfo(
      applicationId: AppConstants.packageId,
      versionCode: AppConstants.currentVersionCode,
      versionName: AppConstants.appVersion,
    );

    try {
      final InstalledAppInfo? nativeInstalled = await _installer.installedAppInfo();
      if (nativeInstalled == null && Platform.isAndroid) {
        return UpdateCheck(
          status: UpdateStatus.failed,
          currentVersion: installed.versionName,
          currentVersionCode: installed.versionCode,
          message: 'package_info_unavailable',
        );
      }
      if (nativeInstalled != null) installed = nativeInstalled;

      final UpdateManifest manifest =
          UpdateManifest.fromJson(await _releases.latestManifest());

      if (installed.applicationId != AppConstants.packageId ||
          manifest.appId != installed.applicationId) {
        return UpdateCheck(
          status: UpdateStatus.failed,
          currentVersion: installed.versionName,
          currentVersionCode: installed.versionCode,
          message: 'invalid_manifest',
        );
      }

      if (!manifest.isNewerThan(installed.versionCode)) {
        return UpdateCheck(
          status: UpdateStatus.upToDate,
          currentVersion: installed.versionName,
          currentVersionCode: installed.versionCode,
        );
      }

      final bool forced = manifest.requiresForcedUpdate(installed.versionCode);
      final AppRelease release = AppRelease(
        version: manifest.versionName,
        tag: 'v${manifest.versionName}',
        notes: manifest.releaseNotes.join('\n'),
        apkUrl: manifest.apkUrl.toString(),
        apkBytes: manifest.apkSizeBytes,
        sha256: manifest.sha256,
        publishedAt: manifest.publishedAt,
        appId: manifest.appId,
        versionCode: manifest.versionCode,
        minSupportedVersionCode: manifest.minSupportedVersionCode,
        forceUpdate: forced,
        releaseNotes: manifest.releaseNotes,
      );
      return UpdateCheck(
        status: UpdateStatus.available,
        release: release,
        currentVersion: installed.versionName,
        currentVersionCode: installed.versionCode,
        isForced: forced,
      );
    } on ReleasesUnavailable catch (error) {
      debugPrint('UPDATE_CHECK ${error.code}');
      if (error.code == 'manifest_not_found') {
        return UpdateCheck(
          status: UpdateStatus.notPublished,
          currentVersion: installed.versionName,
          currentVersionCode: installed.versionCode,
          message: 'manifest_not_published',
        );
      }
      return UpdateCheck(
        status: UpdateStatus.failed,
        currentVersion: installed.versionName,
        currentVersionCode: installed.versionCode,
        message: error.code,
      );
    } catch (error, stackTrace) {
      debugPrint('UPDATE_CHECK manifest processing failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return UpdateCheck(
        status: UpdateStatus.failed,
        currentVersion: installed.versionName,
        currentVersionCode: installed.versionCode,
        message: 'network',
      );
    }
  }

  /// Pure parsing, unit-tested against real GitHub payload shapes.
  static AppRelease? parseRelease(
    Map<String, dynamic> json, {
    String? checksumsText,
    String? abi,
  }) {
    final List<dynamic> assets = (json['assets'] as List<dynamic>?) ?? <dynamic>[];
    // A release carries one APK per ABI. Picking by name alone hands a 32-bit
    // phone a 64-bit build, which downloads fine and fails at install time.
    final String device = (abi ?? '').toLowerCase();
    final String? preferred = device.isEmpty
        ? null
        : (device.contains('64') ? 'arm64' : 'armeabi-v7a');
    Map<String, dynamic>? apk;
    for (final dynamic raw in assets) {
      if (raw is! Map<String, dynamic>) continue;
      final String name = (raw['name'] as String? ?? '').toLowerCase();
      if (!name.endsWith('.apk')) continue;
      // Remember the first APK as the last resort, then insist on the one this
      // device can actually run.
      apk ??= raw;
      if (preferred != null && name.contains(preferred)) {
        apk = raw;
        break;
      }
      // Unknown ABI (tests, desktop): keep the old arm64 default.
      if (preferred == null && name.contains('arm64')) {
        apk = raw;
        break;
      }
    }
    if (apk == null) return null;

    final String tag = (json['tag_name'] as String? ?? '').trim();
    final String version = tag.replaceFirst(RegExp(r'^[vV]'), '');
    final String body = (json['body'] as String? ?? '').trim();
    final String? url = apk['browser_download_url'] as String?;
    if (url == null || version.isEmpty) return null;

    final Map<String, PatchAsset> patches = <String, PatchAsset>{};
    for (final dynamic raw in assets) {
      if (raw is! Map<String, dynamic>) continue;
      final String name = raw['name'] as String? ?? '';
      if (!name.toLowerCase().endsWith('.patch')) continue;
      final String? patchUrl = raw['browser_download_url'] as String?;
      if (patchUrl == null) continue;
      patches[name] = PatchAsset(
        name: name,
        url: patchUrl,
        bytes: (raw['size'] as num?)?.toInt() ?? 0,
      );
    }

    final String? apkName = apk['name'] as String?;
    return AppRelease(
      version: version,
      tag: tag,
      notes: body,
      apkUrl: url,
      apkBytes: (apk['size'] as num?)?.toInt() ?? 0,
      sha256: _findChecksum(checksumsText, apkName) ?? _findChecksum(body, apkName),
      publishedAt: DateTime.tryParse(json['published_at'] as String? ?? ''),
      patches: patches,
    );
  }

  /// Accepts `sha256: <hex>`, `<hex>  file.apk`, or a bare 64-hex line.
  static String? _findChecksum(String? text, String? apkName) {
    if (text == null || text.isEmpty) return null;
    final RegExp hex = RegExp(r'\b([a-fA-F0-9]{64})\b');
    String? bare;
    for (final String line in text.split('\n')) {
      final RegExpMatch? m = hex.firstMatch(line);
      if (m == null) continue;
      final String candidate = m.group(1)!.toLowerCase();
      if (apkName != null && line.contains(apkName)) return candidate;
      bare ??= candidate;
    }
    return bare;
  }

  Future<File> download(
    AppRelease release, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final Directory dir = Directory(p.join((await getTemporaryDirectory()).path, 'updates'));
    await dir.create(recursive: true);
    final File out = File(p.join(dir.path, 'awan-${release.version}.apk'));
    final File partial = File('${out.path}.part');
    if (await out.exists()) await out.delete();

    int offset = await partial.exists() ? await partial.length() : 0;
    if (offset >= release.apkBytes) {
      if (offset == release.apkBytes) return await partial.rename(out.path);
      await partial.delete();
      offset = 0;
    }

    final int? availableBytes = await _installer.availableStorageBytes();
    const int installationReserveBytes = 32 * 1024 * 1024;
    final int requiredBytes = release.apkBytes - offset + installationReserveBytes;
    if (availableBytes != null && availableBytes < requiredBytes) {
      throw const DownloadValidationException('insufficient_storage');
    }

    Future<Response<dynamic>> transfer({required bool append, required int startAt}) {
      return _dio.download(
        release.apkUrl,
        partial.path,
        onReceiveProgress: (int received, int total) {
          onProgress?.call(startAt + received, release.apkBytes);
        },
        cancelToken: cancelToken,
        deleteOnError: false,
        fileAccessMode: append ? FileAccessMode.append : FileAccessMode.write,
        options: Options(
          followRedirects: true,
          receiveTimeout: const Duration(minutes: 10),
          headers: <String, String>{
            'Accept': 'application/octet-stream',
            if (startAt > 0) 'Range': 'bytes=$startAt-',
          },
        ),
      );
    }

    try {
      Response<dynamic> response = await transfer(
        append: offset > 0,
        startAt: offset,
      );

      // Some mirrors ignore Range and return the whole file with HTTP 200.
      // Discard that appended result and perform one clean full download.
      if (offset > 0) {
        final String? contentRange = response.headers.value('content-range');
        if (response.statusCode != 206 ||
            contentRange == null ||
            !contentRange.startsWith('bytes $offset-')) {
          await partial.delete();
          offset = 0;
          response = await transfer(append: false, startAt: 0);
        }
      }

      if (response.statusCode != 200 && response.statusCode != 206) {
        if (await partial.exists()) await partial.delete();
        throw const DownloadValidationException('http_download_failed');
      }

      if (!await partial.exists()) {
        throw const DownloadValidationException('empty_download');
      }

      final int completedBytes = await partial.length();
      if (completedBytes != release.apkBytes) {
        if (completedBytes > release.apkBytes) {
          await partial.delete();
        }
        // A short file is retained so the next attempt can resume with Range.
        throw const DownloadValidationException('incomplete_download');
      }

      return await partial.rename(out.path);
    } catch (_) {
      // Keep a short partial file for a later Range request. Integrity checks
      // still run against the complete file before it can be installed.
      rethrow;
    }
  }

  /// Returns true when a published checksum was verified.
  ///
  /// Throws [ChecksumMismatch] when a checksum exists and does not match — the
  /// file is deleted first, because a corrupt APK lying around is a trap.
  Future<bool> verify(File file, AppRelease release) async {
    final int actualSize = await file.length();
    if (release.apkBytes <= 0 || actualSize != release.apkBytes) {
      await file.delete();
      throw const DownloadValidationException('size_mismatch');
    }

    final String? expected = release.sha256;
    if (expected == null || expected.isEmpty) {
      await file.delete();
      throw const DownloadValidationException('missing_checksum');
    }

    final Digest actual = await _digest(file);
    if (actual.toString().toLowerCase() == expected.toLowerCase()) return true;
    await file.delete();
    throw const ChecksumMismatch();
  }

  Future<void> validateApk(File file, AppRelease release) async {
    try {
      await _installer.validateApk(
        file.path,
        expectedPackageId: release.appId,
        expectedVersionCode: release.versionCode,
      );
    } catch (_) {
      if (await file.exists()) await file.delete();
      throw const DownloadValidationException('apk_validation_failed');
    }
  }

  /// Path of the APK this process runs from — the input of every delta.
  Future<String?> installedApkPath() => _installer.installedApkPath();

  /// Downloads a delta and rebuilds the new APK from the installed one.
  ///
  /// The rebuilt file is verified against the release's published SHA-256
  /// *before* it is returned, and [PatchUnusable] is thrown otherwise — an APK
  /// that does not match the published build is not something to hand to an
  /// installer. Callers fall back to the full download.
  Future<File> patchToApk(
    AppRelease release,
    PatchAsset patch,
    String installedPath, {
    void Function(int received, int total)? onProgress,
  }) async {
    final String? expected = release.sha256;
    if (expected == null) {
      // Without a published hash the rebuilt APK cannot be proven to be the
      // published build, which is the whole point of patching locally.
      throw const PatchUnusable('no_checksum');
    }

    final Directory dir = Directory(p.join((await getTemporaryDirectory()).path, 'updates'));
    await dir.create(recursive: true);
    final File patchFile = File(p.join(dir.path, patch.name));
    if (await patchFile.exists()) await patchFile.delete();

    await _dio.download(
      patch.url,
      patchFile.path,
      onReceiveProgress: onProgress,
      options: Options(
        followRedirects: true,
        receiveTimeout: const Duration(minutes: 10),
        headers: const <String, String>{'Accept': 'application/octet-stream'},
      ),
    );

    final File out = File(p.join(dir.path, 'awan-${release.version}.apk'));
    if (await out.exists()) await out.delete();

    try {
      await applyChunkPatch(
        oldFile: File(installedPath),
        patch: await patchFile.readAsBytes(),
        newFile: out,
      );
    } on ChunkPatchException catch (e) {
      if (await out.exists()) await out.delete();
      throw PatchUnusable(e.message);
    } finally {
      if (await patchFile.exists()) await patchFile.delete();
    }

    final Digest actual = await _digest(out);
    if (actual.toString().toLowerCase() != expected.toLowerCase()) {
      await out.delete();
      throw const PatchUnusable('rebuilt_apk_mismatch');
    }
    return out;
  }

  /// Streams the file through SHA-256 instead of loading 93 MB into memory.
  Future<Digest> _digest(File file) async {
    final _DigestSink sink = _DigestSink();
    final input = sha256.startChunkedConversion(sink);
    await for (final List<int> chunk in file.openRead()) {
      input.add(chunk);
    }
    input.close();
    return sink.digest!;
  }

  Future<bool> canInstall() => _installer.canInstall();

  Future<void> install(String path) => _installer.install(path);

  Future<void> openInstallSettings() => _installer.openInstallSettings();
}

/// A delta that cannot be trusted or cannot be applied — the caller must fall
/// back to the full APK rather than retry the same patch.
class PatchUnusable implements Exception {
  const PatchUnusable(this.reason);
  final String reason;
  @override
  String toString() => 'PatchUnusable($reason)';
}

class _DigestSink implements Sink<Digest> {
  Digest? digest;
  @override
  void add(Digest data) => digest = data;
  @override
  void close() {}
}

class DownloadValidationException implements Exception {
  const DownloadValidationException(this.reason);
  final String reason;

  @override
  String toString() => 'DownloadValidationException($reason)';
}

class ChecksumMismatch implements Exception {
  const ChecksumMismatch();
  @override
  String toString() => 'ChecksumMismatch';
}
