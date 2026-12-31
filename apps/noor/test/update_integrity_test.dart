import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/updates/data/repositories/update_repository.dart';
import 'package:awan/features/updates/domain/entities/update_entities.dart';

AppRelease testRelease({
  required int bytes,
  required String digest,
}) {
  return AppRelease(
    version: '1.2.4',
    tag: 'v1.2.4',
    notes: 'test',
    apkUrl: 'https://example.test/app-release.apk',
    apkBytes: bytes,
    sha256: digest,
    publishedAt: DateTime.utc(2026, 12, 31),
    appId: 'com.saip.awan',
    versionCode: 4201,
    minSupportedVersionCode: 4200,
  );
}

void main() {
  group('UpdateRepository APK integrity', () {
    late Directory temp;
    late UpdateRepository repository;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('rafiqak-updater-test-');
      repository = UpdateRepository();
    });

    tearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    test('accepts a file only when byte count and streaming SHA-256 match', () async {
      final List<int> bytes = utf8.encode('verified-package-payload');
      final File file = File('${temp.path}/app-release.apk');
      await file.writeAsBytes(bytes);
      final String digest = sha256.convert(bytes).toString();

      expect(
        await repository.verify(
          file,
          testRelease(bytes: bytes.length, digest: digest),
        ),
        isTrue,
      );
      expect(await file.exists(), isTrue);
    });

    test('deletes a file whose SHA-256 does not match', () async {
      final List<int> bytes = utf8.encode('tampered-package-payload');
      final File file = File('${temp.path}/tampered.apk');
      await file.writeAsBytes(bytes);

      await expectLater(
        repository.verify(
          file,
          testRelease(
            bytes: bytes.length,
            digest: sha256.convert(utf8.encode('expected-other-content')).toString(),
          ),
        ),
        throwsA(isA<ChecksumMismatch>()),
      );
      expect(await file.exists(), isFalse);
    });

    test('deletes an APK whose byte count differs from the manifest', () async {
      final List<int> bytes = utf8.encode('truncated-package');
      final File file = File('${temp.path}/truncated.apk');
      await file.writeAsBytes(bytes);

      await expectLater(
        repository.verify(
          file,
          testRelease(
            bytes: bytes.length + 1,
            digest: sha256.convert(bytes).toString(),
          ),
        ),
        throwsA(isA<DownloadValidationException>()),
      );
      expect(await file.exists(), isFalse);
    });

    test('rejects missing SHA-256 instead of treating the file as verified', () async {
      final List<int> bytes = utf8.encode('package-without-digest');
      final File file = File('${temp.path}/missing-digest.apk');
      await file.writeAsBytes(bytes);

      await expectLater(
        repository.verify(
          file,
          testRelease(bytes: bytes.length, digest: ''),
        ),
        throwsA(isA<DownloadValidationException>()),
      );
      expect(await file.exists(), isFalse);
    });
  });
}
