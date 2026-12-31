import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/updates/domain/entities/update_manifest.dart';

Map<String, dynamic> validManifest({
  Map<String, dynamic> overrides = const <String, dynamic>{},
}) {
  return <String, dynamic>{
    'schemaVersion': 1,
    'appId': 'com.saip.awan',
    'versionCode': 4201,
    'versionName': '1.2.4',
    'apkUrl': 'https://example.test/releases/v1.2.4/app-release.apk',
    'apkSizeBytes': 25 * 1024 * 1024,
    'sha256': List<String>.filled(64, 'a').join(),
    'minSupportedVersionCode': 4200,
    'forceUpdate': false,
    'releaseNotes': <String>['تحسين الأداء.', 'إصلاح الأخطاء.'],
    'publishedAt': '2026-12-31T12:00:00Z',
    ...overrides,
  };
}

void main() {
  group('UpdateManifest', () {
    test('parses a valid release manifest', () {
      final UpdateManifest manifest =
          UpdateManifest.fromJson(validManifest());

      expect(manifest.schemaVersion, 1);
      expect(manifest.appId, 'com.saip.awan');
      expect(manifest.versionCode, 4201);
      expect(manifest.versionName, '1.2.4');
      expect(manifest.apkUrl.scheme, 'https');
      expect(manifest.apkSizeBytes, 25 * 1024 * 1024);
      expect(manifest.sha256, List<String>.filled(64, 'a').join());
      expect(manifest.minSupportedVersionCode, 4200);
      expect(manifest.forceUpdate, isFalse);
      expect(manifest.releaseNotes, <String>['تحسين الأداء.', 'إصلاح الأخطاء.']);
    });

    test('rejects an unsupported schema version', () {
      expect(
        () => UpdateManifest.fromJson(
          validManifest(overrides: <String, dynamic>{'schemaVersion': 2}),
        ),
        throwsFormatException,
      );
    });

    test('rejects an application id mismatch at schema parsing boundary', () {
      final UpdateManifest manifest = UpdateManifest.fromJson(
        validManifest(overrides: <String, dynamic>{'appId': 'com.other.app'}),
      );
      expect(manifest.appId, 'com.other.app');
    });

    test('rejects non-HTTPS APK URLs', () {
      expect(
        () => UpdateManifest.fromJson(
          validManifest(
            overrides: <String, dynamic>{
              'apkUrl': 'http://example.test/app-release.apk',
            },
          ),
        ),
        throwsFormatException,
      );
    });

    test('rejects a missing or malformed SHA-256 digest', () {
      for (final String digest in <String>['', 'abc', List<String>.filled(64, 'z').join()]) {
        expect(
          () => UpdateManifest.fromJson(
            validManifest(overrides: <String, dynamic>{'sha256': digest}),
          ),
          throwsFormatException,
        );
      }
    });

    test('rejects missing size, invalid minimum version and wrong field types', () {
      expect(
        () => UpdateManifest.fromJson(
          validManifest(overrides: <String, dynamic>{'apkSizeBytes': 0}),
        ),
        throwsFormatException,
      );
      expect(
        () => UpdateManifest.fromJson(
          validManifest(
            overrides: <String, dynamic>{'minSupportedVersionCode': 4202},
          ),
        ),
        throwsFormatException,
      );
      expect(
        () => UpdateManifest.fromJson(
          validManifest(overrides: <String, dynamic>{'forceUpdate': 'false'}),
        ),
        throwsFormatException,
      );
    });

    test('rejects blank release notes and malformed timestamps', () {
      expect(
        () => UpdateManifest.fromJson(
          validManifest(overrides: <String, dynamic>{'releaseNotes': <String>[' ']}),
        ),
        throwsFormatException,
      );
      expect(
        () => UpdateManifest.fromJson(
          validManifest(overrides: <String, dynamic>{'publishedAt': 'not-a-date'}),
        ),
        throwsFormatException,
      );
    });

    test('compares remote and installed version codes', () {
      final UpdateManifest manifest =
          UpdateManifest.fromJson(validManifest());
      expect(manifest.isNewerThan(4200), isTrue);
      expect(manifest.isNewerThan(4201), isFalse);
      expect(manifest.isNewerThan(4202), isFalse);
    });

    test('applies optional and minimum-supported update policy', () {
      final UpdateManifest optional =
          UpdateManifest.fromJson(validManifest());
      expect(optional.requiresForcedUpdate(4200), isFalse);
      expect(optional.requiresForcedUpdate(4199), isTrue);

      final UpdateManifest forced = UpdateManifest.fromJson(
        validManifest(overrides: <String, dynamic>{'forceUpdate': true}),
      );
      expect(forced.requiresForcedUpdate(4200), isTrue);
    });

    test('normalizes SHA-256 and publication time', () {
      final UpdateManifest manifest = UpdateManifest.fromJson(
        validManifest(
          overrides: <String, dynamic>{
            'sha256': List<String>.filled(64, 'A').join(),
            'publishedAt': '2026-12-31T12:00:00+01:00',
          },
        ),
      );
      expect(manifest.sha256, List<String>.filled(64, 'a').join());
      expect(manifest.publishedAt.isUtc, isTrue);
    });
  });
}
