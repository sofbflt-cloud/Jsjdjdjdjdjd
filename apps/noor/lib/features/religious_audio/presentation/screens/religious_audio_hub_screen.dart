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
import 'religious_audio_player_screen.dart';

class ReligiousAudioHubScreen extends ConsumerStatefulWidget {
  const ReligiousAudioHubScreen({super.key});

  @override
  ConsumerState<ReligiousAudioHubScreen> createState() =>
      _ReligiousAudioHubScreenState();
}

class _ReligiousAudioHubScreenState
    extends ConsumerState<ReligiousAudioHubScreen> {
  final TextEditingController _search = TextEditingController();
  late Future<List<ReligiousAudioTrack>> _catalog;
  QuranAudioHandler? _handler;
  String _query = '';
  Set<String> _listenedTrackIds = <String>{};
  ReligiousAudioCategory _category = ReligiousAudioCategory.podcast;
  String? _collectionId;
  String _sortMode = 'series';

  @override
  void initState() {
    super.initState();
    _catalog = ReligiousAudioCatalog.load();
    unawaited(_loadListenedState());
    unawaited(_preparePlayer());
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
      debugPrint('Religious audio player setup failed: ' + error.toString());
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
      // Listening history is optional.
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _domain =>
      _category == ReligiousAudioCategory.podcast ? 'podcasts' : _category.name;

  String _categoryLabel(bool arabic, ReligiousAudioCategory category) {
    switch (category) {
      case ReligiousAudioCategory.podcast:
        return arabic ? 'البودكاست' : 'Podcasts';
      case ReligiousAudioCategory.hadith:
        return arabic ? 'الأحاديث النبوية' : 'Hadith';
      case ReligiousAudioCategory.stories:
        return arabic ? 'القصص النبوية' : 'Prophetic stories';
      case ReligiousAudioCategory.seerah:
        return arabic ? 'السيرة النبوية' : 'Prophetic seerah';
    }
  }

  IconData _categoryIcon(ReligiousAudioCategory category) {
    switch (category) {
      case ReligiousAudioCategory.podcast:
        return Icons.podcasts_rounded;
      case ReligiousAudioCategory.hadith:
        return Icons.menu_book_rounded;
      case ReligiousAudioCategory.stories:
        return Icons.auto_stories_rounded;
      case ReligiousAudioCategory.seerah:
        return Icons.history_edu_rounded;
    }
  }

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
    final String hours = value.inHours > 0
        ? value.inHours.toString().padLeft(2, '0') + ':'
        : '';
    final String minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final String seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours + minutes + ':' + seconds;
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
        final bool aListened = _listenedTrackIds.contains(a.id);
        final bool bListened = _listenedTrackIds.contains(b.id);
        if (aListened != bListened) return aListened ? -1 : 1;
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

  double _progress(
    List<ReligiousAudioTrack> tracks,
    QuranAudioDownloadManager manager,
  ) {
    if (tracks.isEmpty) return 0;
    double value = 0;
    for (final ReligiousAudioTrack track in tracks) {
      final AudioDownloadItem item = _item(track);
      if (manager.isAudioItemDownloaded(item)) {
        value += 1;
      } else {
        final String key = QuranAudioDownloadManager.storageKeyFor(
          item.domain,
          item.collectionId,
          item.itemId,
        );
        final QuranDownloadTask? task = manager.tasks[key];
        if (task != null && task.totalBytes > 0) value += task.progress;
      }
    }
    return (value / tracks.length).clamp(0.0, 1.0).toDouble();
  }

  Future<void> _refresh() async {
    final Future<List<ReligiousAudioTrack>> next =
        ReligiousAudioCatalog.refresh();
    setState(() => _catalog = next);
    try {
      await next;
      await _loadListenedState();
    } catch (_) {
      // Cached items remain available if every feed is offline.
    }
  }

  Future<void> _play(
    ReligiousAudioTrack selected,
    List<ReligiousAudioTrack> queue,
  ) async {
    final QuranAudioHandler? handler = _handler;
    if (handler == null) return;
    try {
      await handler.playReligiousTrack(selected, queue);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر تشغيل المادة الصوتية: ' + error.toString())),
      );
    }
  }

  void _openPlayer() {
    final QuranAudioHandler? handler = _handler;
    if (handler == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReligiousAudioPlayerScreen(handler: handler),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(2, 20, 2, 10),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
      ),
    );
  }

  Widget _hero(BuildContext context, bool arabic, int total) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: <Color>[
            colors.primaryContainer,
            colors.secondaryContainer.withOpacity(0.78),
            colors.surfaceContainerHighest,
          ],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: colors.outlineVariant.withOpacity(0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: colors.surface.withOpacity(0.72),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(Icons.spa_rounded, color: colors.primary, size: 25),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: colors.surface.withOpacity(0.72),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  total.toString() + (arabic ? ' مادة صوتية' : ' audio items'),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            arabic ? 'أنصت… وتعلّم… وارتقِ' : 'Listen, learn and reflect',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  height: 1.2,
                  letterSpacing: -0.5,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            arabic
                ? 'مكتبة صوتية تجمع البودكاست والأحاديث والقصص والسيرة النبوية في مكان واحد.'
                : 'A curated listening space for Islamic podcasts, hadith, prophetic stories and seerah.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.55,
                ),
          ),
        ],
      ),
    );
  }

  Widget _categoryCarousel(
    BuildContext context,
    bool arabic,
    List<ReligiousAudioTrack> tracks,
  ) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: ReligiousAudioCategory.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final ReligiousAudioCategory category =
              ReligiousAudioCategory.values[index];
          final int count =
              tracks.where((t) => t.categories.contains(category)).length;
          final bool selected = _category == category;
          return SizedBox(
            width: 154,
            child: Material(
              color: selected ? colors.primaryContainer : colors.surfaceContainer,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => setState(() {
                  _category = category;
                  _collectionId = null;
                  _sortMode = 'series';
                }),
                child: Padding(
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(
                        _categoryIcon(category),
                        color: selected ? colors.primary : colors.onSurfaceVariant,
                        size: 22,
                      ),
                      const Spacer(),
                      Text(
                        _categoryLabel(arabic, category),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        count.toString() + (arabic ? ' حلقة' : ' episodes'),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _featuredCarousel(
    BuildContext context,
    List<ReligiousAudioTrack> all,
  ) {
    final List<ReligiousAudioTrack> featured = all.toList()
      ..sort((a, b) =>
          (b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
              .compareTo(a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0)));
    final List<ReligiousAudioTrack> items = featured.take(8).toList();
    if (items.isEmpty) return const SizedBox.shrink();

    final ColorScheme colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 162,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final ReligiousAudioTrack track = items[index];
          return SizedBox(
            width: 230,
            child: Material(
              color: colors.surfaceContainer,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: _handler == null
                    ? null
                    : () => unawaited(_play(track, items)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              _categoryIcon(track.categories.first),
                              color: colors.primary,
                              size: 18,
                            ),
                          ),
                          const Spacer(),
                          Icon(Icons.headphones_rounded,
                              color: colors.onSurfaceVariant, size: 18),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        track.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              height: 1.25,
                            ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        track.publisher,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _seriesCarousel(
    BuildContext context,
    bool arabic,
    List<ReligiousAudioTrack> tracks,
  ) {
    final Map<String, ({String title, int count})> series =
        <String, ({String title, int count})>{};
    for (final ReligiousAudioTrack track in tracks) {
      final String id = track.collectionId;
      final ({String title, int count})? current = series[id];
      series[id] = (
        title: current?.title ?? track.publisher,
        count: (current?.count ?? 0) + 1,
      );
    }
    final List<MapEntry<String, ({String title, int count})>> values =
        series.entries.toList()
          ..sort((a, b) => b.value.count.compareTo(a.value.count));
    if (values.isEmpty) return const SizedBox.shrink();

    final ColorScheme colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 86,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 9),
        itemBuilder: (context, index) {
          final MapEntry<String, ({String title, int count})> entry =
              values[index];
          final bool selected = _collectionId == entry.key;
          return SizedBox(
            width: 182,
            child: Material(
              color: selected ? colors.secondaryContainer : colors.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() {
                  _collectionId = selected ? null : entry.key;
                }),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        entry.value.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        entry.value.count.toString() +
                            (arabic ? ' حلقة' : ' episodes'),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _downloadPanel(
    BuildContext context,
    bool arabic,
    List<ReligiousAudioTrack> visible,
    QuranAudioDownloadManager manager,
  ) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final double progress = _progress(visible, manager);
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withOpacity(0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.download_for_offline_outlined, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  arabic ? 'التنزيلات دون اتصال' : 'Offline downloads',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              FutureBuilder<int>(
                future: manager.storageFootprintBytes(domain: _domain),
                builder: (context, snapshot) => Text(
                  _formatBytes(snapshot.data ?? 0),
                  textDirection: TextDirection.ltr,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: visible.isEmpty ? 0 : progress,
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            (progress * 100).toStringAsFixed(0) +
                '% · ' +
                visible.length.toString() +
                (arabic ? ' مادة' : ' items'),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.icon(
                onPressed: visible.isEmpty
                    ? null
                    : () => unawaited(manager.enqueueAudioCollection(
                          visible.map(_item).toList(),
                        )),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(arabic ? 'تنزيل الظاهر' : 'Download visible'),
              ),
              OutlinedButton.icon(
                onPressed: manager.isPaused
                    ? manager.resumeAll
                    : manager.isDomainPaused(_domain)
                        ? () => manager.resumeDomain(_domain)
                        : () => manager.pauseDomain(_domain),
                icon: Icon(
                  manager.isPaused || manager.isDomainPaused(_domain)
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                ),
                label: Text(
                  manager.isPaused
                      ? (arabic ? 'استئناف الكل' : 'Resume all')
                      : manager.isDomainPaused(_domain)
                          ? (arabic ? 'استئناف التصنيف' : 'Resume category')
                          : (arabic ? 'إيقاف التصنيف' : 'Pause category'),
                ),
              ),
            ],
          ),
          if (manager.globalError != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              manager.globalError!,
              style: TextStyle(color: colors.error, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _downloadAction(
    ReligiousAudioTrack track,
    QuranAudioDownloadManager manager,
    bool arabic,
  ) {
    final AudioDownloadItem item = _item(track);
    final String key = QuranAudioDownloadManager.storageKeyFor(
      item.domain,
      item.collectionId,
      item.itemId,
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
      return IconButton(
        tooltip: arabic ? 'إيقاف مؤقت' : 'Pause download',
        onPressed: () => manager.pauseDownload(key),
        icon: SizedBox(
          width: 21,
          height: 21,
          child: CircularProgressIndicator(
            value: task.totalBytes > 0 ? task.progress : null,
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

  Widget _trackTile(
    BuildContext context,
    ReligiousAudioTrack track,
    List<ReligiousAudioTrack> queue,
    QuranAudioDownloadManager manager,
    bool arabic,
  ) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final AudioDownloadItem item = _item(track);
    final String key = QuranAudioDownloadManager.storageKeyFor(
      item.domain,
      item.collectionId,
      item.itemId,
    );
    final QuranDownloadTask? task = manager.tasks[key];
    final bool downloaded = manager.isAudioItemDownloaded(item);
    final String metadata = <String>[
      track.publisher,
      if (track.creator.isNotEmpty && track.creator != track.publisher)
        track.creator,
      if (track.duration != null) _duration(track.duration),
      if (track.language.isNotEmpty) track.language.toUpperCase(),
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: colors.outlineVariant.withOpacity(0.45)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 7, 8, 7),
        leading: Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            _categoryIcon(track.categories.first),
            color: colors.primary,
          ),
        ),
        title: Text(
          track.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                metadata,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (downloaded || task != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        downloaded
                            ? Icons.check_circle
                            : task?.status == QuranDownloadStatus.failed
                                ? Icons.error_outline
                                : Icons.downloading_rounded,
                        size: 13,
                        color: downloaded ? colors.primary : colors.outline,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          downloaded
                              ? (arabic ? 'متاحة دون اتصال' : 'Available offline')
                              : task?.status == QuranDownloadStatus.failed
                                  ? (arabic ? 'فشل التنزيل' : 'Download failed')
                                  : task?.status == QuranDownloadStatus.paused
                                      ? (arabic ? 'متوقف مؤقتاً' : 'Paused')
                                      : (arabic ? 'جارٍ التنزيل' : 'Downloading'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!downloaded &&
                  task?.status == QuranDownloadStatus.downloading &&
                  task != null)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: LinearProgressIndicator(
                    value: task.totalBytes > 0 ? task.progress : null,
                    minHeight: 3,
                  ),
                ),
            ],
          ),
        ),
        trailing: Wrap(
          spacing: 0,
          children: <Widget>[
            _downloadAction(track, manager, arabic),
            IconButton(
              tooltip: arabic ? 'تشغيل الحلقة' : 'Play episode',
              onPressed: _handler == null
                  ? null
                  : () => unawaited(_play(track, queue)),
              icon: Icon(Icons.play_circle_fill_rounded,
                  color: colors.primary, size: 27),
            ),
          ],
        ),
        onTap: _handler == null ? null : () => unawaited(_play(track, queue)),
      ),
    );
  }

  Widget _errorState(bool arabic) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.cloud_off_rounded, size: 48, color: colors.outline),
            const SizedBox(height: 14),
            Text(
              arabic
                  ? 'تعذّر تحميل المكتبة الصوتية. تحقق من الاتصال أو أعد المحاولة.'
                  : 'The audio catalogue is unavailable. Check your connection and retry.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => setState(() {
                _catalog = ReligiousAudioCatalog.refresh();
              }),
              icon: const Icon(Icons.refresh_rounded),
              label: Text(arabic ? 'إعادة المحاولة' : 'Retry'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    final QuranAudioDownloadManager manager =
        ref.watch(quranDownloadManagerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(arabic ? 'الصوتيات الإسلامية' : 'Islamic audio'),
        actions: <Widget>[
          IconButton(
            tooltip: arabic ? 'تحديث المصادر' : 'Refresh sources',
            onPressed: () => unawaited(_refresh()),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<ReligiousAudioTrack>>(
        future: _catalog,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError && !snapshot.hasData) {
            return _errorState(arabic);
          }
          final List<ReligiousAudioTrack> all =
              snapshot.data ?? <ReligiousAudioTrack>[];
          final List<ReligiousAudioTrack> visible = _filter(all, manager);

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
              children: <Widget>[
                _hero(context, arabic, all.length),
                _sectionTitle(context,
                    arabic ? 'تصفّح حسب المحتوى' : 'Explore categories'),
                _categoryCarousel(context, arabic, all),
                if (_handler != null) ...<Widget>[
                  _sectionTitle(
                      context, arabic ? 'يُشغّل الآن' : 'Now playing'),
                  _ReligiousNowPlayingCard(
                    handler: _handler!,
                    arabic: arabic,
                    onOpen: _openPlayer,
                  ),
                ],
                _sectionTitle(
                    context, arabic ? 'مختارات حديثة' : 'Recently published'),
                _featuredCarousel(context, all),
                _sectionTitle(context, arabic ? 'السلاسل الصوتية' : 'Series'),
                _seriesCarousel(
                  context,
                  arabic,
                  all.where((track) =>
                      track.categories.contains(_category)).toList(),
                ),
                _sectionTitle(context, _categoryLabel(arabic, _category)),
                TextField(
                  controller: _search,
                  onChanged: (String value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: arabic
                        ? 'ابحث عن حلقة أو سلسلة أو راوٍ'
                        : 'Search episodes, series or speakers',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: arabic ? 'مسح البحث' : 'Clear search',
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _collectionId ?? '__all__',
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: arabic ? 'السلسلة' : 'Series',
                          isDense: true,
                          filled: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items: <DropdownMenuItem<String>>[
                          DropdownMenuItem(
                            value: '__all__',
                            child: Text(arabic ? 'كل السلاسل' : 'All series'),
                          ),
                          for (final ReligiousAudioTrack track in all
                              .where((t) => t.categories.contains(_category))
                              .fold<Map<String, ReligiousAudioTrack>>(
                                <String, ReligiousAudioTrack>{},
                                (map, value) {
                                  map.putIfAbsent(value.collectionId, () => value);
                                  return map;
                                },
                              )
                              .values)
                            DropdownMenuItem(
                              value: track.collectionId,
                              child: Text(
                                track.publisher,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (String? value) => setState(
                          () => _collectionId =
                              value == null || value == '__all__' ? null : value,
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
                          filled: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items: <DropdownMenuItem<String>>[
                          DropdownMenuItem(
                            value: 'series',
                            child: Text(arabic ? 'السلسلة' : 'Series'),
                          ),
                          DropdownMenuItem(
                            value: 'time',
                            child: Text(arabic ? 'الأحدث' : 'Newest'),
                          ),
                          DropdownMenuItem(
                            value: 'duration',
                            child: Text(arabic ? 'المدة' : 'Duration'),
                          ),
                          DropdownMenuItem(
                            value: 'downloaded',
                            child: Text(arabic ? 'المنزّل' : 'Downloaded'),
                          ),
                          DropdownMenuItem(
                            value: 'listened',
                            child: Text(arabic ? 'المستمع إليه' : 'Listened'),
                          ),
                        ],
                        onChanged: (String? value) =>
                            setState(() => _sortMode = value ?? 'series'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _downloadPanel(context, arabic, visible, manager),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                _sectionTitle(
                    context,
                    (arabic ? 'الحلقات · ' : 'Episodes · ') +
                        visible.length.toString()),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 35),
                    child: Column(
                      children: <Widget>[
                        Icon(
                          Icons.library_music_outlined,
                          size: 42,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          arabic
                              ? 'لا توجد مواد مطابقة لهذا البحث أو التصنيف.'
                              : 'No episodes match this search or category.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                else
                  for (final ReligiousAudioTrack track in visible)
                    _trackTile(context, track, visible, manager, arabic),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ReligiousNowPlayingCard extends StatelessWidget {
  const _ReligiousNowPlayingCard({
    required this.handler,
    required this.arabic,
    required this.onOpen,
  });

  final QuranAudioHandler handler;
  final bool arabic;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      initialData: handler.latestMediaItem,
      builder: (context, itemSnapshot) {
        final MediaItem? item = itemSnapshot.data;
        if (item == null || item.extras?['kind'] != 'religious_audio') {
          return const SizedBox.shrink();
        }
        return StreamBuilder<PlaybackState>(
          stream: handler.playbackState,
          initialData: handler.latestPlaybackState,
          builder: (context, stateSnapshot) {
            final PlaybackState state =
                stateSnapshot.data ?? handler.latestPlaybackState;
            final int total = item.duration?.inMilliseconds ?? 0;
            final double progress = total > 0
                ? (state.updatePosition.inMilliseconds / total)
                    .clamp(0.0, 1.0)
                    .toDouble()
                : 0;
            return Material(
              color: colors.surfaceContainer,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onOpen,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Container(
                            width: 43,
                            height: 43,
                            decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(Icons.graphic_eq_rounded,
                                color: colors.primary),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  item.artist ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton.filledTonal(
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
                            tooltip: arabic ? 'المشغل الكامل' : 'Full player',
                            onPressed: onOpen,
                            icon: const Icon(Icons.open_in_full_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 11),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
