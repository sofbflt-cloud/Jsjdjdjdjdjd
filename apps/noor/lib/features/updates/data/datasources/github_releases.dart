import 'dart:convert';

import 'package:dio/dio.dart';

import 'package:awan/core/constants/app_constants.dart';

/// GitHub Releases, read directly.
///
/// One unauthenticated `GET` when the user taps "check", and nothing else ever
/// leaves the device. No Firebase, no store SDK, no analytics: the release is
/// the update channel. The endpoint is rate-limited per IP (60/hour) which is
/// far more than a manual button can spend.
class GithubReleases {
  GithubReleases({
    Dio? dio,
    required this.repo,
    String? manifestUrl,
  })  : _manifestUrl = manifestUrl ?? AppConstants.updateManifestUrl,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 25),
                headers: <String, String>{
                  'Accept': 'application/json',
                  'User-Agent': 'Rafeeqak-Updater',
                  'Cache-Control': 'no-cache',
                  'Pragma': 'no-cache',
                },
                validateStatus: (int? code) => code != null && code < 500,
              ),
            );

  final Dio _dio;
  final String _manifestUrl;

  /// `owner/repo`, or empty when this build has no channel configured.
  final String repo;

  bool get isConfigured => repo.contains('/') && !repo.startsWith('OWNER');

  /// Reads the static release manifest. Runtime clients never call a
  /// repository API or open an external page.
  Future<Map<String, dynamic>> latestManifest() async {
    final Uri uri = Uri.tryParse(_manifestUrl) ?? Uri();
    if (uri.scheme != 'https' || uri.host.isEmpty) {
      throw const ReleasesUnavailable('invalid_manifest_url');
    }

    final Response<dynamic> response = await _dio.get<dynamic>(
      _manifestUrl,
      options: Options(
        responseType: ResponseType.json,
        headers: const <String, String>{
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
      ),
    );

    if (response.statusCode == 404) {
      throw const ReleasesUnavailable('manifest_not_found');
    }
    if (response.statusCode == 403 || response.statusCode == 429) {
      throw const ReleasesUnavailable('temporarily_unavailable');
    }
    if (response.statusCode != 200) {
      throw const ReleasesUnavailable('manifest_unavailable');
    }

    final Object? data = response.data;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String) {
      final Object? decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    }
    throw const ReleasesUnavailable('invalid_manifest');
  }

  Future<Map<String, dynamic>> latestRelease() async {
    final Response<dynamic> res = await _dio.get<dynamic>('/repos/$repo/releases/latest');
    if (res.statusCode == 404) {
      // Two very different 404s share this status: a repository that does not
      // exist (or is private) and a repository that simply has no release yet.
      // Telling the user "no releases yet" when `owner/repo` is wrong sends
      // them looking in the wrong place, so ask which one it is.
      final Response<dynamic> probe = await _dio.get<dynamic>('/repos/$repo');
      throw ReleasesUnavailable(probe.statusCode == 404 ? 'repo_not_found' : 'no_release');
    }
    if (res.statusCode == 403 || res.statusCode == 429) {
      throw const ReleasesUnavailable('rate_limited');
    }
    if (res.statusCode != 200 || res.data is! Map<String, dynamic>) {
      throw ReleasesUnavailable('http_${res.statusCode}');
    }
    return res.data! as Map<String, dynamic>;
  }

  /// A published checksum file, if the release carries one.
  Future<String?> fetchTextAsset(String url) async {
    try {
      final Response<String> res = await _dio.get<String>(
        url,
        options: Options(responseType: ResponseType.plain),
      );
      return res.statusCode == 200 ? res.data : null;
    } catch (_) {
      return null;
    }
  }
}

class ReleasesUnavailable implements Exception {
  const ReleasesUnavailable(this.code);
  final String code;

  @override
  String toString() => 'ReleasesUnavailable($code)';
}
