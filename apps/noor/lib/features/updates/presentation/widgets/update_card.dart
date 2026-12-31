import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/features/updates/domain/entities/update_entities.dart';
import 'package:awan/features/updates/presentation/providers/updates_providers.dart';

/// Shows the shared update flow from startup checks and settings.
Future<void> showUpdateDialog(
  BuildContext context, {
  required bool forced,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: !forced,
    builder: (_) => const _UpdateDialog(),
  );
}

/// In-app update entry point. No browser, external URL, or distribution source
/// is exposed to the user.
class UpdateCard extends ConsumerWidget {
  const UpdateCard({super.key});

  Future<void> _showUpdate(BuildContext context, WidgetRef ref) async {
    final bool forced = ref.read(updateControllerProvider).check?.isForced ?? false;
    await showUpdateDialog(context, forced: forced);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final UpdateState state = ref.watch(updateControllerProvider);
    final UpdateController controller = ref.read(updateControllerProvider.notifier);
    final bool ar = Localizations.localeOf(context).languageCode == 'ar';
    final UpdateCheck? check = state.check;
    final AppRelease? release = check?.release;

    String subtitle;
    if (state.checking) {
      subtitle = ar ? 'جارٍ التحقق من توفر إصدار جديد…' : 'Checking for a new version…';
    } else if (check?.status == UpdateStatus.upToDate) {
      subtitle = ar ? 'تستخدم أحدث إصدار متاح.' : 'You are using the latest version.';
    } else if (check?.status == UpdateStatus.available && release != null) {
      subtitle = ar
          ? 'يتوفر الإصدار ${release.version}${check!.isForced ? ' — تحديث مطلوب' : ''}'
          : 'Version ${release.version} is available${check!.isForced ? ' — required update' : ''}';
    } else if (check?.status == UpdateStatus.notPublished) {
      subtitle = ar
          ? 'لا يوجد تحديث منشور حالياً. حاول مرة أخرى لاحقاً.'
          : 'No update has been published yet. Please check again later.';
    } else if (check?.status == UpdateStatus.failed) {
      subtitle = ar
          ? 'تعذر التحقق حالياً. تحقق من اتصال الإنترنت وحاول مرة أخرى.'
          : 'Could not check right now. Check your connection and try again.';
    } else {
      subtitle = ar
          ? 'تحقق من توفر آخر إصدار وثبّته مباشرة من داخل التطبيق.'
          : 'Check for the latest version and install it in the app.';
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.system_update_alt_rounded,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    ar ? 'تحديث التطبيق' : 'App updates',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                if (state.checking)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
            if (release != null && check?.status == UpdateStatus.available) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                ar
                    ? 'الحجم: ${release.sizeLabel.isEmpty ? 'غير معروف' : release.sizeLabel}'
                    : 'Download size: ${release.sizeLabel.isEmpty ? 'Unknown' : release.sizeLabel}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.tonalIcon(
                onPressed: state.checking
                    ? null
                    : check?.status == UpdateStatus.available
                        ? () => _showUpdate(context, ref)
                        : controller.checkNow,
                icon: Icon(
                  check?.status == UpdateStatus.available
                      ? Icons.download_rounded
                      : Icons.refresh_rounded,
                ),
                label: Text(
                  check?.status == UpdateStatus.available
                      ? (ar ? 'عرض التحديث' : 'View update')
                      : (ar ? 'التحقق من التحديثات' : 'Check for updates'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpdateDialog extends ConsumerWidget {
  const _UpdateDialog();

  String _bytes(int value) {
    if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(0)} KB';
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _startDownload(WidgetRef ref, AppRelease release) =>
      ref.read(updateControllerProvider.notifier).downloadAndInstall(
            expectedSha: release.sha256,
          );

  Future<void> _startInstall(
    BuildContext context,
    WidgetRef ref,
    String path,
  ) async {
    final UpdateController controller = ref.read(updateControllerProvider.notifier);
    try {
      final bool allowed = await controller.canInstall();
      if (!context.mounted) return;
      if (!allowed) {
        await controller.openInstallSettings();
        return;
      }
      await controller.install(path);
    } catch (_) {
      if (!context.mounted) return;
      final bool ar = Localizations.localeOf(context).languageCode == 'ar';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ar
                ? 'تعذر بدء التثبيت. تحقق من أذونات تثبيت التطبيقات ثم أعد المحاولة.'
                : 'Could not start installation. Check app-install permission and try again.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final UpdateState state = ref.watch(updateControllerProvider);
    final UpdateCheck? check = state.check;
    final AppRelease? release = check?.release;
    final DownloadState download = state.download;
    final bool ar = Localizations.localeOf(context).languageCode == 'ar';
    final bool forced = check?.isForced ?? false;
    final ColorScheme colors = Theme.of(context).colorScheme;

    if (release == null) {
      return AlertDialog(
        title: Text(ar ? 'تحديث التطبيق' : 'App update'),
        content: Text(
          ar
              ? 'تعذر قراءة معلومات الإصدار. حاول التحقق مرة أخرى.'
              : 'Release information could not be read. Check again.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(ar ? 'إغلاق' : 'Close'),
          ),
        ],
      );
    }

    final bool downloading = download.phase == DownloadPhase.downloading;
    final bool verifying = download.phase == DownloadPhase.verifying;
    final bool ready = download.phase == DownloadPhase.ready &&
        download.verified &&
        download.path != null;
    final double progress = download.progress.clamp(0.0, 1.0).toDouble();
    final String progressLabel = '${(progress * 100).round()}%';

    return PopScope(
      canPop: !forced,
      child: AlertDialog(
        scrollable: true,
        title: Row(
          children: <Widget>[
            Icon(Icons.system_update_alt_rounded, color: colors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                forced
                    ? (ar ? 'تحديث مطلوب' : 'Update required')
                    : (ar ? 'يتوفر تحديث جديد' : 'A new update is available'),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _VersionLine(
                label: ar ? 'الإصدار الحالي' : 'Current version',
                value: check?.currentVersion ?? '',
              ),
              const SizedBox(height: 6),
              _VersionLine(
                label: ar ? 'الإصدار الجديد' : 'New version',
                value: release.version,
                emphasized: true,
              ),
              const SizedBox(height: 12),
              Text(
                ar ? 'ما الجديد؟' : 'What’s new',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 6),
              if (release.releaseNotes.isNotEmpty)
                ...release.releaseNotes.map(
                  (String note) => Padding(
                    padding: const EdgeInsetsDirectional.only(bottom: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text('• '),
                        Expanded(child: Text(note)),
                      ],
                    ),
                  ),
                )
              else
                Text(ar ? 'تحسينات وإصلاحات عامة.' : 'General improvements and fixes.'),
              const SizedBox(height: 8),
              Text(
                ar
                    ? 'حجم الملف: ${_bytes(release.apkBytes)}'
                    : 'Package size: ${_bytes(release.apkBytes)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (forced) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  ar
                      ? 'هذا الإصدار مطلوب للاستمرار في استخدام التطبيق. سيطلب Android تأكيد التثبيت.'
                      : 'This update is required to continue using the app. Android will ask you to confirm installation.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.error,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
              if (downloading) ...<Widget>[
                const SizedBox(height: 18),
                LinearProgressIndicator(value: download.total > 0 ? progress : null),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '${_bytes(download.received)} / ${_bytes(download.total > 0 ? download.total : release.apkBytes)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    Text(progressLabel, style: Theme.of(context).textTheme.labelLarge),
                  ],
                ),
                const SizedBox(height: 4),
                Text(ar ? 'جارٍ تنزيل التحديث…' : 'Downloading update…'),
              ],
              if (verifying) ...<Widget>[
                const SizedBox(height: 18),
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
                Text(ar ? 'جارٍ التحقق من سلامة الملف والحزمة…' : 'Verifying file integrity and package…'),
              ],
              if (ready) ...<Widget>[
                const SizedBox(height: 18),
                Row(
                  children: <Widget>[
                    Icon(Icons.verified_rounded, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        ar
                            ? 'تم التحقق من الحجم والبصمة والحزمة والتوقيع.'
                            : 'File size, checksum, package and signature verified.',
                      ),
                    ),
                  ],
                ),
              ],
              if (download.phase == DownloadPhase.failed) ...<Widget>[
                const SizedBox(height: 14),
                Text(
                  ar
                      ? download.error == 'storage'
                          ? 'مساحة التخزين غير كافية لتنزيل التحديث. وفّر مساحة ثم أعد المحاولة.'
                          : download.error == 'checksum' || download.error == 'validation'
                              ? 'تعذر التحقق من ملف التحديث. تم رفض التثبيت.'
                              : 'حدث خطأ أثناء تنزيل التحديث. يرجى إعادة المحاولة.'
                      : download.error == 'storage'
                          ? 'There is not enough free storage. Free up space and retry.'
                          : download.error == 'checksum' || download.error == 'validation'
                              ? 'The downloaded package could not be verified. Installation was blocked.'
                              : 'The update could not be downloaded. Please try again.',
                  style: TextStyle(color: colors.error),
                ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          if (!forced && !downloading)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(ar ? 'لاحقاً' : 'Later'),
            ),
          if (downloading && !forced)
            TextButton(
              onPressed: () => ref.read(updateControllerProvider.notifier).cancelDownload(),
              child: Text(ar ? 'إلغاء التنزيل' : 'Cancel download'),
            ),
          if (ready)
            FilledButton.icon(
              onPressed: () => _startInstall(context, ref, download.path!),
              icon: const Icon(Icons.install_mobile_rounded),
              label: Text(ar ? 'تثبيت التحديث' : 'Install update'),
            )
          else if (!downloading && !verifying)
            FilledButton.icon(
              onPressed: () => _startDownload(ref, release),
              icon: Icon(download.phase == DownloadPhase.failed
                  ? Icons.refresh_rounded
                  : Icons.download_rounded),
              label: Text(
                download.phase == DownloadPhase.failed
                    ? (ar ? 'إعادة المحاولة' : 'Retry')
                    : (ar ? 'تحديث الآن' : 'Update now'),
              ),
            ),
        ],
      ),
    );
  }
}

class _VersionLine extends StatelessWidget {
  const _VersionLine({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final TextStyle? style = emphasized
        ? Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: Theme.of(context).colorScheme.primary,
            )
        : Theme.of(context).textTheme.bodyMedium;
    return Row(
      children: <Widget>[
        Expanded(child: Text(label)),
        const SizedBox(width: 12),
        Text(value, style: style, textDirection: TextDirection.ltr),
      ],
    );
  }
}
