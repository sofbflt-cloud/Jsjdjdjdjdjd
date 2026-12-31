import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:awan/features/quran_audio/data/quran_audio_handler.dart';
import 'package:awan/features/quran_audio/data/quran_download_manager.dart';
import 'package:awan/features/quran_audio/presentation/providers/quran_audio_providers.dart';
import 'package:awan/features/quran_tafseer/presentation/providers/quran_providers.dart';
import 'package:awan/features/religious_audio/data/religious_audio_catalog.dart';

class ReligiousAudioHubScreen extends ConsumerStatefulWidget {
  const ReligiousAudioHubScreen({super.key});

  @override
  ConsumerState<ReligiousAudioHubScreen> createState() =>
      _ReligiousAudioHubScreenState();
}

class _ReligiousAudioHubScreenState extends ConsumerState<ReligiousAudioHubScreen> {
  final TextEditingController _search = TextEditingController();
  late Future<List<ReligiousAudioTrack>> _catalog;
  QuranAudioHandler? _handler;
  String _query = '';
  ReligiousAudioCategory _category = ReligiousAudioCategory.podcast;
  String? _collectionId;
  String _sortMode = 'series';
  Set<String> _listenedTrackIds = <String>{};
  String? _playerError;

  @override
  void initState() {
    super.initState();
    _catalog = ReligiousAudioCatalog.load();
    unawaited(_preparePlayer());
    unawaited(_loadListenedState());
  }

  Future<void> _preparePlayer() async {
    try {
      final quran = await ref.read(quranTextProvider.future);
      final QuranAudioHandler handler =
          await ref.read(quranAudioHandlerProvider.future);
      await handler.setCatalog(quran.surahs);
      if (!mounted) return;
      ref.read(activeQuranAudioHandlerProvider.notifier).state = handler;
      setState(() => _handler = handler);
    } catch (error) {
      if (mounted) setState(() => _playerError = error.toString());
    }
  }

  Future<void> _loadListenedState() async {
    try {
      final List<ReligiousAudioTrack> tracks = await _catalog;
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      final Set<String> listened = tracks
          .where((ReligiousAudioTrack track) =>
              preferences.getBool('religious_audio_listened_v1_' + track.id) ??
              false)
          .map((ReligiousAudioTrack track) => track.id)
          .toSet();
      if (mounted) setState(() => _listenedTrackIds = listened);
    } catch (_) {
      // Listening state is optional; the audio catalogue must remain usable.
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _domain =>
      _category == ReligiousAudioCategory.podcast ? 'podcasts' : _category.name;

  AudioDownloadItem _item(ReligiousAudioTrack track) => AudioDownloadItem(
        domain: track.primaryCategory,
        collectionId: track.collectionId,
        itemId: track.id,
        title: track.title,
        creator: track.creator,
        streamUrls: <String>[track.audioUrl],
        category: track.primaryCategory,
        durationMs: track.duration?.inMilliseconds,
        sortOrder: track.episodeNumber ??
            track.publishedAt?.millisecondsSinceEpoch ??
            0,
        publishedAt: track.publishedAt,
      );

  String _duration(Duration? value) {
    if (value == null) return '';
    final String mm = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final String ss = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return value.inHours > 0
        ? value.inHours.toString() + ':' + mm + ':' + ss
        : value.inMinutes.toString() + ':' + ss;
  }

  List<ReligiousAudioTrack> _filter(
    List<ReligiousAudioTrack> tracks,
    QuranAudioDownloadManager manager,
  ) {
    final String query = _query.trim().toLowerCase();
    final List<ReligiousAudioTrack> result = tracks.where((track) {
      final bool category = track.categories.contains(_category);
      final bool collection =
          _collectionId == null || track.collectionId == _collectionId;
      final bool matches = query.isEmpty ||
          track.title.toLowerCase().contains(query) ||
          track.publisher.toLowerCase().contains(query) ||
          track.creator.toLowerCase().contains(query) ||
          track.description.toLowerCase().contains(query);
      return category && collection && matches;
    }).toList();

    result.sort((a, b) {
      if (_sortMode == 'time') {
        return (b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0));
      }
      if (_sortMode == 'duration') {
        return (a.duration?.inSeconds ?? 0)
            .compareTo(b.duration?.inSeconds ?? 0);
      }
      if (_sortMode == 'downloaded') {
        final bool ad = manager.isAudioItemDownloaded(_item(a));
        final bool bd = manager.isAudioItemDownloaded(_item(b));
        if (ad != bd) return ad ? -1 : 1;
      }
      if (_sortMode == 'listened') {
        final bool al = _listenedTrackIds.contains(a.id);
        final bool bl = _listenedTrackIds.contains(b.id);
        if (al != bl) return al ? -1 : 1;
      }
      final int series = a.publisher.compareTo(b.publisher);
      if (series != 0) return series;
      final int ae = a.episodeNumber ?? 0;
      final int be = b.episodeNumber ?? 0;
      if (ae > 0 && be > 0) return ae.compareTo(be);
      return (a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
          .compareTo(b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0));
    });
    return result;
  }

  double _progress(List<ReligiousAudioTrack> tracks,
      QuranAudioDownloadManager manager) {
    if (tracks.isEmpty) return 0;
    double value = 0;
    for (final ReligiousAudioTrack track in tracks) {
      final AudioDownloadItem item = _item(track);
      if (manager.isAudioItemDownloaded(item)) {
        value += 1;
      } else {
        final String key = QuranAudioDownloadManager.storageKeyFor(
          item.domain, item.collectionId, item.itemId,
        );
        final QuranDownloadTask? task = manager.tasks[key];
        if (task != null && task.totalBytes > 0) value += task.progress;
      }
    }
    return (value / tracks.length).clamp(0.0, 1.0).toDouble();
  }

  Widget _chip(ReligiousAudioCategory category, String label) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 7),
        child: ChoiceChip(
          label: Text(label),
          selected: _category == category,
          onSelected: (_) => setState(() {
            _category = category;
            _collectionId = null;
            _sortMode = 'series';
          }),
        ),
      );

  Widget _downloadAction(
    ReligiousAudioTrack track,
    QuranAudioDownloadManager manager,
    bool arabic,
  ) {
    final AudioDownloadItem item = _item(track);
    final String key = QuranAudioDownloadManager.storageKeyFor(
      item.domain, item.collectionId, item.itemId,
    );
    final QuranDownloadTask? task = manager.tasks[key];
    if (manager.isAudioItemDownloaded(item)) {
      return IconButton(
        tooltip: arabic ? 'حذف التنزيل' : 'Delete download',
        onPressed: () => unawaited(manager.deleteDownload(key)),
        icon: const Icon(Icons.download_done_rounded),
      );
    }
    if (task?.status == QuranDownloadStatus.failed) {
      return IconButton(
        tooltip: arabic ? 'إعادة المحاولة' : 'Retry download',
        onPressed: () => manager.retry(key),
        icon: const Icon(Icons.refresh_rounded),
      );
    }
    if (task != null &&
        (task.status == QuranDownloadStatus.downloading ||
            task.status == QuranDownloadStatus.queued)) {
      final double? progress =
          task.totalBytes > 0 ? task.progress : null;
      return IconButton(
        tooltip: arabic
            ? 'إيقاف تنزيل هذه المادة مؤقتاً'
            : 'Pause this download',
        onPressed: () => manager.pauseDownload(key),
        icon: SizedBox(
          width: 21,
          height: 21,
          child: CircularProgressIndicator(
            value: progress,
            strokeWidth: 2,
          ),
        ),
      );
    }
    if (task?.status == QuranDownloadStatus.paused) {
      return IconButton(
        tooltip: arabic ? 'استئناف التنزيل' : 'Resume download',
        onPressed: () => manager.resumeDownload(key),
        icon: const Icon(Icons.play_circle_outline_rounded),
      );
    }
    return IconButton(
      tooltip: arabic ? 'تنزيل الحلقة' : 'Download episode',
      onPressed: () => unawaited(manager.enqueueAudioItem(item)),
      icon: const Icon(Icons.download_for_offline_outlined),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return (bytes / (1024 * 1024 * 1024)).toStringAsFixed(2) + ' GB';
    }
    if (bytes >= 1024 * 1024) {
      return (bytes / (1024 * 1024)).toStringAsFixed(1) + ' MB';
    }
    return (bytes / 1024).toStringAsFixed(0) + ' KB';
  }

  @override
  Widget build(BuildContext context) {
    final bool arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    final QuranAudioDownloadManager manager =
        ref.watch(quranDownloadManagerProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(arabic ? 'مركز الصوتيات الدينية' : 'Religious audio hub'),
        actions: <Widget>[
          IconButton(
            tooltip: arabic ? 'إعادة محاولة الفاشلة' : 'Retry failed',
            onPressed: () => manager.retryFailed(domain: _domain),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<ReligiousAudioTrack>>(
        future: _catalog,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return _errorState(arabic);
          final List<ReligiousAudioTrack> all =
              snapshot.data ?? <ReligiousAudioTrack>[];
          final List<ReligiousAudioTrack> visible = _filter(all, manager);
          final Map<String, String> collections = <String, String>{};
          for (final ReligiousAudioTrack track in all) {
            if (track.categories.contains(_category)) {
              collections.putIfAbsent(track.collectionId, () => track.publisher);
            }
          }
          final double progress = _progress(visible, manager);
          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: TextField(
                  controller: _search,
                  onChanged: (String value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: arabic
                        ? 'ابحث عن حلقة أو سلسلة أو راوٍ'
                        : 'Search episode, series or narrator',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: arabic ? 'مسح البحث' : 'Clear search',
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close),
                          ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    isDense: true,
                  ),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                child: Row(
                  children: <Widget>[
                    _chip(ReligiousAudioCategory.podcast,
                        arabic ? 'البودكاست' : 'Podcasts'),
                    _chip(ReligiousAudioCategory.hadith,
                        arabic ? 'الأحاديث' : 'Hadith'),
                    _chip(ReligiousAudioCategory.stories,
                        arabic ? 'القصص' : 'Stories'),
                    _chip(ReligiousAudioCategory.seerah,
                        arabic ? 'السيرة النبوية' : 'Seerah'),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _collectionId ?? '__all__',
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: arabic ? 'السلسلة' : 'Series',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        items: <DropdownMenuItem<String>>[
                          DropdownMenuItem(
                            value: '__all__',
                            child: Text(arabic ? 'كل السلاسل' : 'All series'),
                          ),
                          for (final MapEntry<String, String> entry
                              in collections.entries)
                            DropdownMenuItem(
                              value: entry.key,
                              child: Text(entry.value,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (String? value) => setState(
                          () => _collectionId =
                              value == '__all__' ? null : value,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _sortMode,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: arabic ? 'الترتيب' : 'Sort',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        items: <DropdownMenuItem<String>>[
                          DropdownMenuItem(
                            value: 'series',
                            child: Text(arabic ? 'السلسلة والتسلسل' : 'Series order'),
                          ),
                          DropdownMenuItem(
                            value: 'time',
                            child: Text(arabic ? 'الأحدث أولاً' : 'Newest first'),
                          ),
                          DropdownMenuItem(
                            value: 'duration',
                            child: Text(arabic ? 'المدة' : 'Duration'),
                          ),
                          DropdownMenuItem(
                            value: 'downloaded',
                            child: Text(arabic ? 'المنزّل أولاً' : 'Downloaded first'),
                          ),
                          DropdownMenuItem(
                            value: 'listened',
                            child: Text(arabic ? 'المستمع إليه أولاً' : 'Listened first'),
                          ),
                        ],
                        onChanged: (String? value) =>
                            setState(() => _sortMode = value ?? 'series'),
                      ),
                    ),
                  ],
                ),
              ),
              Card(
                margin: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              (arabic ? 'التنزيلات · ' : 'Downloads · ') +
                                  (_category == ReligiousAudioCategory.podcast
                                      ? (arabic ? 'البودكاست' : 'Podcasts')
                                      : _category == ReligiousAudioCategory.hadith
                                          ? (arabic ? 'الأحاديث' : 'Hadith')
                                          : _category == ReligiousAudioCategory.stories
                                              ? (arabic ? 'القصص' : 'Stories')
                                              : (arabic ? 'السيرة' : 'Seerah')),
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                          FutureBuilder<int>(
                            future: manager.storageFootprintBytes(domain: _domain),
                            builder: (context, storage) => Text(
                              _formatBytes(storage.data ?? 0),
                              textDirection: TextDirection.ltr,
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      LinearProgressIndicator(value: visible.isEmpty ? 0 : progress),
                      const SizedBox(height: 4),
                      Text(
                        (arabic ? 'التقدم: ' : 'Progress: ') +
                            (progress * 100).toStringAsFixed(0) +
                            '% · ' + visible.length.toString() +
                            (arabic ? ' مادة' : ' items'),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 7,
                        runSpacing: 6,
                        children: <Widget>[
                          FilledButton.icon(
                            onPressed: visible.isEmpty
                                ? null
                                : () => unawaited(manager.enqueueAudioCollection(
                                      visible.map(_item).toList(),
                                    )),
                            icon: const Icon(Icons.download_for_offline_rounded),
                            label: Text(arabic
                                ? 'تنزيل المجموعة الظاهرة'
                                : 'Download visible collection'),
                          ),
                          OutlinedButton.icon(
                            onPressed: manager.isPaused
                                ? manager.resumeAll
                                : manager.isDomainPaused(_domain)
                                    ? () => manager.resumeDomain(_domain)
                                    : () => manager.pauseDomain(_domain),
                            icon: Icon(
                              manager.isPaused ||
                                      manager.isDomainPaused(_domain)
                                  ? Icons.play_arrow_rounded
                                  : Icons.pause_rounded,
                            ),
                            label: Text(
                              manager.isPaused
                                  ? (arabic ? 'استئناف الكل' : 'Resume all')
                                  : manager.isDomainPaused(_domain)
                                      ? (arabic
                                          ? 'استئناف هذا التصنيف'
                                          : 'Resume category')
                                      : (arabic
                                          ? 'إيقاف هذا التصنيف'
                                          : 'Pause category'),
                            ),
                          ),
                        ],
                      ),
                      if (manager.globalError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            manager.globalError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_handler == null)
                const LinearProgressIndicator(minHeight: 2),
              if (_playerError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Text(
                    arabic
                        ? 'يتعذر تهيئة مشغّل الصوت حالياً.'
                        : 'The shared audio player is unavailable.',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              if (_handler != null)
                _ReligiousAudioControls(
                  handler: _handler!,
                  arabic: arabic,
                ),
              Expanded(
                child: visible.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const Icon(Icons.library_music_outlined, size: 38),
                              const SizedBox(height: 10),
                              Text(
                                arabic
                                    ? 'لا توجد مواد في هذا التصنيف أو السلسلة حالياً.'
                                    : 'No audio items match this category or series.',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                        itemCount: visible.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final ReligiousAudioTrack track = visible[index];
                          final AudioDownloadItem item = _item(track);
                          final String key = QuranAudioDownloadManager.storageKeyFor(
                            item.domain, item.collectionId, item.itemId,
                          );
                          final QuranDownloadTask? task = manager.tasks[key];
                          final bool downloaded = manager.isAudioItemDownloaded(item);
                          final bool taskFailed =
                              task?.status == QuranDownloadStatus.failed;
                          final bool taskPaused =
                              task?.status == QuranDownloadStatus.paused;
                          final bool taskDownloading =
                              task?.status == QuranDownloadStatus.downloading;
                          final String taskLabel = downloaded
                              ? (arabic ? 'متاح دون اتصال' : 'Available offline')
                              : taskFailed
                                  ? (task?.error ??
                                      (arabic ? 'فشل التنزيل' : 'Download failed'))
                                  : taskPaused
                                      ? (arabic ? 'متوقف مؤقتاً' : 'Paused')
                                      : taskDownloading
                                          ? (arabic ? 'جارٍ التنزيل' : 'Downloading')
                                          : (arabic ? 'في الانتظار' : 'Queued');
                          final DateTime? publishedAt = track.publishedAt;
                          final String metadata = <String>[
                            track.publisher,
                            if (track.creator.isNotEmpty &&
                                track.creator != track.publisher) track.creator,
                            if (track.duration != null) _duration(track.duration),
                            if (publishedAt != null)
                              publishedAt.toLocal().toString().split(' ').first,
                          ].join(' · ');
                          final bool hadith =
                              track.categories.contains(ReligiousAudioCategory.hadith);
                          final bool seerah =
                              track.categories.contains(ReligiousAudioCategory.seerah);
                          final bool stories =
                              track.categories.contains(ReligiousAudioCategory.stories);
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 4),
                            leading: CircleAvatar(
                              backgroundColor:
                                  Theme.of(context).colorScheme.primaryContainer,
                              child: Icon(
                                hadith
                                    ? Icons.menu_book_rounded
                                    : seerah
                                        ? Icons.history_edu_rounded
                                        : stories
                                            ? Icons.auto_stories_rounded
                                            : Icons.podcasts_rounded,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            title: Text(
                              track.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(metadata,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                if (downloaded || task != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Row(
                                      children: <Widget>[
                                        Icon(
                                          downloaded
                                              ? Icons.download_done_rounded
                                              : taskFailed
                                                  ? Icons.error_outline_rounded
                                                  : Icons.downloading_rounded,
                                          size: 13,
                                          color: downloaded
                                              ? Theme.of(context).colorScheme.primary
                                              : taskFailed
                                                  ? Theme.of(context).colorScheme.error
                                                  : Theme.of(context).colorScheme.primary,
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            taskLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context).textTheme.labelSmall,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (!downloaded && taskDownloading && task != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: LinearProgressIndicator(
                                      value: task.totalBytes > 0 ? task.progress : null,
                                      minHeight: 3,
                                    ),
                                  ),
                              ],
                            ),
                            trailing: Wrap(
                              spacing: 0,
                              children: <Widget>[
                                _downloadAction(track, manager, arabic),
                                IconButton(
                                  tooltip: arabic ? 'تشغيل الحلقة' : 'Play episode',
                                  onPressed: _handler == null
                                      ? null
                                      : () => unawaited(_play(track, visible)),
                                  icon: const Icon(Icons.play_circle_outline_rounded),
                                ),
                              ],
                            ),
                            onTap: _handler == null
                                ? null
                                : () => unawaited(_play(track, visible)),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _errorState(bool arabic) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.cloud_off_rounded, size: 42),
            const SizedBox(height: 12),
            Text(
              arabic
                  ? 'تعذر تحميل المكتبة الصوتية. تحقق من الاتصال ثم أعد المحاولة.'
                  : 'The audio catalog could not be loaded. Check the connection and retry.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => setState(() {
                _catalog = ReligiousAudioCatalog.load();
              }),
              icon: const Icon(Icons.refresh_rounded),
              label: Text(arabic ? 'إعادة المحاولة' : 'Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _play(
    ReligiousAudioTrack selected,
    List<ReligiousAudioTrack> queue,
  ) async {
    final QuranAudioHandler? handler = _handler;
    if (handler == null) return;
    await handler.playReligiousTrack(selected, queue);
  }
}

class _ReligiousAudioControls extends StatelessWidget {
  const _ReligiousAudioControls({
    required this.handler,
    required this.arabic,
  });

  final QuranAudioHandler handler;
  final bool arabic;

  String _format(Duration value) {
    final String minutes =
        value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final String seconds =
        value.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (value.inHours > 0) {
      return value.inHours.toString() + ':' + minutes + ':' + seconds;
    }
    return value.inMinutes.toString().padLeft(2, '0') + ':' + seconds;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      initialData: handler.latestMediaItem,
      builder: (BuildContext context, AsyncSnapshot<MediaItem?> itemSnapshot) {
        final MediaItem? item = itemSnapshot.data;
        if (item == null || item.extras?['kind'] != 'religious_audio') {
          return const SizedBox.shrink();
        }
        return StreamBuilder<PlaybackState>(
          stream: handler.playbackState,
          initialData: handler.latestPlaybackState,
          builder: (BuildContext context, AsyncSnapshot<PlaybackState> stateSnapshot) {
            final PlaybackState state =
                stateSnapshot.data ?? handler.latestPlaybackState;
            final int total = item.duration?.inMilliseconds ?? 0;
            return Card(
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    Text(
                      item.artist ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    StreamBuilder<Duration>(
                      stream: AudioService.position,
                      initialData: state.updatePosition,
                      builder: (BuildContext context, AsyncSnapshot<Duration> positionSnapshot) {
                        final Duration position =
                            positionSnapshot.data ?? Duration.zero;
                        final double maxValue = total > 0 ? total.toDouble() : 1;
                        final double current = total > 0
                            ? position.inMilliseconds.clamp(0, total).toDouble()
                            : 0;
                        return Column(
                          children: <Widget>[
                            Slider(
                              min: 0,
                              max: maxValue,
                              value: current.clamp(0, maxValue).toDouble(),
                              onChanged: total <= 0
                                  ? null
                                  : (double value) => unawaited(
                                        handler.seek(Duration(milliseconds: value.round())),
                                      ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                Text(_format(position),
                                    textDirection: TextDirection.ltr,
                                    style: Theme.of(context).textTheme.labelSmall),
                                Text(
                                  total > 0
                                      ? _format(Duration(milliseconds: total))
                                      : '--:--',
                                  textDirection: TextDirection.ltr,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        IconButton(
                          tooltip: arabic ? 'السابق' : 'Previous',
                          onPressed: handler.skipToPrevious,
                          icon: const Icon(Icons.skip_previous_rounded),
                        ),
                        IconButton.filled(
                          tooltip: state.playing
                              ? (arabic ? 'إيقاف مؤقت' : 'Pause')
                              : (arabic ? 'تشغيل' : 'Play'),
                          onPressed: () => unawaited(
                            state.playing ? handler.pause() : handler.play(),
                          ),
                          icon: Icon(state.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded),
                        ),
                        IconButton(
                          tooltip: arabic ? 'التالي' : 'Next',
                          onPressed: handler.skipToNext,
                          icon: const Icon(Icons.skip_next_rounded),
                        ),
                        PopupMenuButton<double>(
                          tooltip: arabic ? 'سرعة التشغيل' : 'Playback speed',
                          initialValue: state.speed,
                          onSelected: (double speed) =>
                              unawaited(handler.setPlaybackSpeed(speed)),
                          itemBuilder: (BuildContext context) =>
                              <PopupMenuEntry<double>>[
                            for (final double speed in <double>[0.75, 1, 1.25, 1.5, 2])
                              PopupMenuItem<double>(
                                value: speed,
                                child: Text(speed.toString() + 'x'),
                              ),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Text(
                              state.speed.toStringAsFixed(2) + 'x',
                              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                    color: colors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
