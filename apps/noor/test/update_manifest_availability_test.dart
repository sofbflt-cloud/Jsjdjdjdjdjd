import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/updates/data/datasources/apk_installer.dart';
import 'package:awan/features/updates/data/datasources/github_releases.dart';
import 'package:awan/features/updates/data/repositories/update_repository.dart';
import 'package:awan/features/updates/domain/entities/update_entities.dart';

class _FakeReleases extends GithubReleases {
  _FakeReleases(this.failure) : super(repo: 'test/updates');

  final ReleasesUnavailable failure;

  @override
  Future<Map<String, dynamic>> latestManifest() async {
    throw failure;
  }
}

class _FakeInstaller extends ApkInstallerBridge {
  _FakeInstaller(this.info);

  final InstalledAppInfo info;

  @override
  Future<InstalledAppInfo?> installedAppInfo() async => info;
}

void main() {
  const InstalledAppInfo installed = InstalledAppInfo(
    applicationId: 'com.saip.awan',
    versionCode: 4201,
    versionName: '1.2.4',
  );

  test('a missing update manifest is not reported as an internet failure', () async {
    final UpdateRepository repository = UpdateRepository(
      releases: _FakeReleases(const ReleasesUnavailable('manifest_not_found')),
      installer: _FakeInstaller(installed),
    );

    final UpdateCheck result = await repository.check();

    expect(result.status, UpdateStatus.notPublished);
    expect(result.message, 'manifest_not_published');
    expect(result.currentVersion, '1.2.4');
    expect(result.currentVersionCode, 4201);
  });

  test('temporary HTTP failures remain distinguishable from an unpublished channel', () async {
    final UpdateRepository repository = UpdateRepository(
      releases: _FakeReleases(const ReleasesUnavailable('temporarily_unavailable')),
      installer: _FakeInstaller(installed),
    );

    final UpdateCheck result = await repository.check();

    expect(result.status, UpdateStatus.failed);
    expect(result.message, 'temporarily_unavailable');
  });
}
