/// Strictly validated release metadata fetched from the public update manifest.
class UpdateManifest {
  const UpdateManifest({
    required this.schemaVersion,
    required this.appId,
    required this.versionCode,
    required this.versionName,
    required this.apkUrl,
    required this.apkSizeBytes,
    required this.sha256,
    required this.minSupportedVersionCode,
    required this.forceUpdate,
    required this.releaseNotes,
    required this.publishedAt,
  });

  final int schemaVersion;
  final String appId;
  final int versionCode;
  final String versionName;
  final Uri apkUrl;
  final int apkSizeBytes;
  final String sha256;
  final int minSupportedVersionCode;
  final bool forceUpdate;
  final List<String> releaseNotes;
  final DateTime publishedAt;

  bool isNewerThan(int installedVersionCode) =>
      versionCode > installedVersionCode;

  bool requiresForcedUpdate(int installedVersionCode) =>
      forceUpdate || installedVersionCode < minSupportedVersionCode;

  factory UpdateManifest.fromJson(Map<String, dynamic> json) {
    int readInt(String key) {
      final Object? value = json[key];
      if (value is int) return value;
      if (value is num && value.isFinite && value == value.roundToDouble()) {
        return value.toInt();
      }
      throw FormatException('Invalid $key');
    }

    String readString(String key) {
      final Object? value = json[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      throw FormatException('Invalid $key');
    }

    final int schemaVersion = readInt('schemaVersion');
    if (schemaVersion != 1) {
      throw FormatException('Unsupported manifest schema: $schemaVersion');
    }

    final String appId = readString('appId');
    final int versionCode = readInt('versionCode');
    final String versionName = readString('versionName');
    final Uri apkUrl = Uri.tryParse(readString('apkUrl')) ?? Uri();
    final int apkSizeBytes = readInt('apkSizeBytes');
    final String sha256 = readString('sha256').toLowerCase();
    final int minSupportedVersionCode = readInt('minSupportedVersionCode');
    final Object? forceValue = json['forceUpdate'];
    final Object? notesValue = json['releaseNotes'];
    final DateTime? publishedAt =
        DateTime.tryParse(readString('publishedAt'))?.toUtc();

    if (appId.isEmpty ||
        versionCode <= 0 ||
        versionName.isEmpty ||
        apkUrl.scheme != 'https' ||
        apkUrl.host.isEmpty ||
        apkSizeBytes <= 0 ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha256) ||
        minSupportedVersionCode < 0 ||
        minSupportedVersionCode > versionCode ||
        forceValue is! bool ||
        notesValue is! List<dynamic> ||
        publishedAt == null) {
      throw const FormatException('Invalid update manifest');
    }

    final List<String> notes = <String>[];
    for (final Object? item in notesValue) {
      if (item is! String || item.trim().isEmpty || item.length > 1000) {
        throw const FormatException('Invalid release notes');
      }
      notes.add(item.trim());
    }

    return UpdateManifest(
      schemaVersion: schemaVersion,
      appId: appId,
      versionCode: versionCode,
      versionName: versionName,
      apkUrl: apkUrl,
      apkSizeBytes: apkSizeBytes,
      sha256: sha256,
      minSupportedVersionCode: minSupportedVersionCode,
      forceUpdate: forceValue,
      releaseNotes: List<String>.unmodifiable(notes),
      publishedAt: publishedAt,
    );
  }
}
