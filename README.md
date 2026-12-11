# م | مسلم | نور

A Flutter Islamic application workspace assembled from pinned open-source projects.

## Android build

The workflow **م | مسلم Android and iOS source build** downloads the pinned upstream sources, places the complete source trees in `apps/muslim`, applies م | مسلم display branding, resolves Flutter packages, builds an APK and Android App Bundle, and publishes both to GitHub Actions artifacts and GitHub Releases.

- [Latest CI runs](https://github.com/sofbflt-cloud/Jsjdjdjdjdjd/actions)
- [Releases](https://github.com/sofbflt-cloud/Jsjdjdjdjdjd/releases)

After the first source-assembly workflow has committed `apps/muslim`, clone and build locally:

```bash
git clone https://github.com/sofbflt-cloud/Jsjdjdjdjdjd.git
cd Jsjdjdjdjdjd/apps/muslim
flutter pub get
flutter analyze
flutter test
flutter build apk --release
flutter build appbundle --release
```

## Pinned upstream sources

| Component | Upstream | Pinned commit |
|---|---|---|
| Flutter application base | [omaryounesEG/awan](https://github.com/omaryounesEG/awan) | `71a553afbd54a2b2408ee61c070c7b191be280a4` |
| Qur'an Library source | [alheekmahlib/quran_library](https://github.com/alheekmahlib/quran_library) | `a292b6da4e74e6c1f7d8093b08b3c423a74d7c69` |
| AI/RAG backend source | [iaser-ai/ansari](https://github.com/iaser-ai/ansari) | `6805cc45474fc3bcb28bddf0b7ccaf23557f17c9` |

The upstream projects are retained under `apps/muslim`; see their included license notices and documentation. The Quran Library and Ansari source trees are included for integration/deployment work. Their inclusion alone does not mean every API/backend service is already configured or running.

## Release and security notes

- The CI workflow produces Android release-mode packages. Google Play distribution requires a private upload keystore and signing secrets; do not commit keystores or passwords into the repository.
- The AI/RAG backend requires its own deployment and provider credentials. Configure secrets in the hosting platform or GitHub Actions secrets; never hard-code API keys in Flutter source.
- Check the included upstream licenses and third-party content rights before distributing Qur'an audio, tafsir, translations, hadith databases, or book scans.
- Prayer calculations and notification schedules must be verified on physical devices and against the target region's trusted prayer timetable before broad release.
- iOS source is included with the Flutter application, but this workflow builds Android packages only. iOS signing and App Store builds require macOS runners and Apple Developer signing configuration.

## Repository layout

```text
.github/workflows/muslim-build.yml
apps/noor/                  # full Flutter source (assembled by CI)
apps/muslim/third_party/      # Quran Library source
apps/muslim/backend/          # Ansari AI/RAG backend source
release/                    # generated CI outputs (not committed)
```
