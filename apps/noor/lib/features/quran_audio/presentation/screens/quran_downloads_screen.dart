import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/features/quran_audio/data/quran_audio_catalog.dart';
import 'package:awan/features/quran_audio/data/quran_download_manager.dart';
import 'package:awan/features/quran_audio/presentation/providers/quran_audio_providers.dart';

class QuranDownloadsScreen extends ConsumerStatefulWidget {
  const QuranDownloadsScreen({super.key, required this.reciter});

  final QuranReciter reciter;

  @override
  ConsumerState<QuranDownloadsScreen> createState() => _QuranDownloadsScreenState();
}

class _QuranDownloadsScreenState extends ConsumerState<QuranDownloadsScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(ref.read(quranDownloadManagerProvider).initialize());
  }

  String _bytes(int value) {
    if (value >= 1024 * 1024 * 1024) {
      return (value / (1024 * 1024 * 1024)).toStringAsFixed(2) + ' GB';
    }
    if (value >= 1024 * 1024) {
      return (value / (1024 * 1024)).toStringAsFixed(1) + ' MB';
    }
    return (value / 1024).toStringAsFixed(0) + ' KB';
  }

  @override
  Widget build(BuildContext context) {
    final bool arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    final QuranAudioDownloadManager manager =
        ref.watch(quranDownloadManagerProvider);
    final List<QuranDownloadTask> tasks = manager.tasks.values
        .where((QuranDownloadTask task) =>
            task.domain == 'quran' && task.reciter?.id == widget.reciter.id)
        .toList(growable: true)
      ..sort((QuranDownloadTask a, QuranDownloadTask b) =>
          (a.surahId ?? 0).compareTo(b.surahId ?? 0));

    return Scaffold(
      appBar: AppBar(
        title: Text(arabic ? 'إدارة تنزيلات القرآن' : 'Quran downloads'),
        actions: <Widget>[
          IconButton(
            tooltip: arabic ? 'إعادة محاولة الفاشلة' : 'Retry failed',
            onPressed: () => manager.retryFailed(reciterId: widget.reciter.id),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    arabic ? widget.reciter.nameAr : widget.reciter.nameEn,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(widget.reciter.displayRiwayah,
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  FutureBuilder<int>(
                    future: manager.storageFootprintBytes(domain: 'quran'),
                    builder: (BuildContext context, AsyncSnapshot<int> snapshot) {
                      return Text(
                        (arabic ? 'المساحة المستخدمة: ' : 'Storage used: ') +
                            _bytes(snapshot.data ?? 0),
                        style: Theme.of(context).textTheme.labelLarge,
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Builder(
                    builder: (BuildContext context) {
                      final double progress =
                          manager.progressForReciter(widget.reciter);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          LinearProgressIndicator(value: progress),
                          const SizedBox(height: 5),
                          Text(
                            (arabic ? 'تقدم التنزيل: ' : 'Download progress: ') +
                                (progress * 100).toStringAsFixed(0) + '%',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      FilledButton.icon(
                        onPressed: () => unawaited(
                          manager.enqueueFullQuran(widget.reciter),
                        ),
                        icon: const Icon(Icons.download_for_offline_rounded),
                        label: Text(arabic ? 'تنزيل القرآن كاملاً' : 'Download full Quran'),
                      ),
                      OutlinedButton.icon(
                        onPressed: manager.isPaused ? manager.resumeAll : manager.pauseAll,
                        icon: Icon(manager.isPaused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded),
                        label: Text(manager.isPaused
                            ? (arabic ? 'استئناف' : 'Resume')
                            : (arabic ? 'إيقاف مؤقت' : 'Pause')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  arabic ? 'قائمة التنزيلات' : 'Download queue',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text(tasks.length.toString(),
                  style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
          const SizedBox(height: 8),
          if (tasks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(arabic
                    ? 'لا توجد تنزيلات بعد. ابدأ بتنزيل سورة أو القرآن كاملاً.'
                    : 'No downloads yet. Start with a surah or the full Quran.'),
              ),
            ),
          for (final QuranDownloadTask task in tasks)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  (arabic ? 'السورة رقم ' : 'Surah ') + (task.surahId ?? 0).toString(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const SizedBox(height: 5),
                    LinearProgressIndicator(
                      value: task.status == QuranDownloadStatus.completed
                          ? 1
                          : task.totalBytes > 0
                              ? task.progress
                              : task.status == QuranDownloadStatus.queued ||
                                      task.status ==
                                          QuranDownloadStatus.downloading
                                  ? null
                                  : 0,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _statusLabel(task, arabic) +
                          (task.totalBytes > 0
                              ? ' · ' + (task.progress * 100).toStringAsFixed(0) + '%'
                              : ''),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    if (task.error != null)
                      Text(task.error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 11,
                          )),
                  ],
                ),
                trailing: _taskAction(task, manager, arabic),
              ),
            ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: manager.downloadedForReciter(widget.reciter.id),
            builder: (BuildContext context,
                AsyncSnapshot<List<Map<String, dynamic>>> snapshot) {
              final List<Map<String, dynamic>> entries =
                  snapshot.data ?? <Map<String, dynamic>>[];
              if (entries.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const SizedBox(height: 10),
                  Text(
                    arabic ? 'الملفات المحفوظة' : 'Saved files',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final Map<String, dynamic> entry in entries)
                    ListTile(
                      dense: true,
                      title: Text((arabic ? 'السورة ' : 'Surah ') +
                          entry['surahId'].toString()),
                      subtitle: Text(_bytes((entry['bytes'] as num).toInt())),
                      trailing: IconButton(
                        tooltip: arabic ? 'حذف' : 'Delete',
                        onPressed: () => unawaited(
                          manager.deleteDownload(entry['key'] as String),
                        ),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _taskAction(
    QuranDownloadTask task,
    QuranAudioDownloadManager manager,
    bool arabic,
  ) {
    if (task.status == QuranDownloadStatus.failed) {
      return IconButton(
        tooltip: arabic ? 'إعادة المحاولة' : 'Retry',
        onPressed: () => manager.retry(task.storageKey),
        icon: const Icon(Icons.refresh_rounded),
      );
    }
    if (task.status == QuranDownloadStatus.downloading ||
        task.status == QuranDownloadStatus.queued) {
      return IconButton(
        tooltip: arabic ? 'إيقاف السورة مؤقتاً' : 'Pause surah',
        onPressed: () => manager.pauseDownload(task.storageKey),
        icon: const Icon(Icons.pause_circle_outline_rounded),
      );
    }
    if (task.status == QuranDownloadStatus.paused) {
      final int surahId = task.surahId ?? 0;
      return IconButton(
        tooltip: arabic ? 'استئناف تنزيل السورة' : 'Resume surah',
        onPressed: surahId < 1
            ? null
            : () => unawaited(manager.enqueueSurah(
                  widget.reciter,
                  surahId,
                  priorityHigh: true,
                )),
        icon: const Icon(Icons.play_circle_outline_rounded),
      );
    }
    return IconButton(
      tooltip: arabic ? 'حذف التنزيل' : 'Delete download',
      onPressed: () =>
          unawaited(manager.deleteDownload(task.storageKey)),
      icon: const Icon(Icons.delete_outline_rounded),
    );
  }

  String _statusLabel(QuranDownloadTask task, bool arabic) {
    switch (task.status) {
      case QuranDownloadStatus.queued:
        return arabic ? 'في قائمة الانتظار' : 'Queued';
      case QuranDownloadStatus.downloading:
        return arabic ? 'جارٍ التنزيل' : 'Downloading';
      case QuranDownloadStatus.paused:
        return arabic ? 'متوقف مؤقتاً' : 'Paused';
      case QuranDownloadStatus.completed:
        return arabic ? 'مكتمل' : 'Completed';
      case QuranDownloadStatus.failed:
        return arabic ? 'فشل التنزيل' : 'Failed';
    }
  }
}
