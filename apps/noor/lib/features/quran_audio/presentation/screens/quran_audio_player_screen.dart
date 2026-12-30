import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/features/quran_audio/data/quran_audio_catalog.dart';
import 'package:awan/features/quran_audio/data/quran_audio_handler.dart';
import 'package:awan/features/quran_audio/presentation/screens/quran_downloads_screen.dart';
import 'package:awan/features/quran_audio/presentation/providers/quran_audio_providers.dart';
import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';
import 'package:awan/features/quran_tafseer/presentation/providers/quran_providers.dart';

class QuranAudioPlayerScreen extends ConsumerStatefulWidget {
  const QuranAudioPlayerScreen({super.key});

  @override
  ConsumerState<QuranAudioPlayerScreen> createState() =>
      _QuranAudioPlayerScreenState();
}

class _QuranAudioPlayerScreenState extends ConsumerState<QuranAudioPlayerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _reciterSearchController = TextEditingController();
  QuranText? _quran;
  QuranAudioHandler? _handler;
  QuranReciter _reciter = QuranReciter.all.first;
  List<QuranReciter> _reciters = QuranReciter.all;
  String _reciterQuery = '';
  String _query = '';
  String? _loadError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_initialise());
    unawaited(_loadReciters());
  }

  Future<void> _initialise() async {
    try {
      final QuranText quran = await ref.read(quranTextProvider.future);
      final QuranAudioHandler handler =
          await ref.read(quranAudioHandlerProvider.future);
      await handler.setCatalog(quran.surahs);
      if (!mounted) return;
      ref.read(activeQuranAudioHandlerProvider.notifier).state = handler;
      final QuranReciter selectedReciter = _reciters.firstWhere(
        (QuranReciter item) => item.id == handler.reciter.id,
        orElse: () => _reciter,
      );
      setState(() {
        _quran = quran;
        _handler = handler;
        _reciter = selectedReciter;
        _loading = false;
      });
      // The catalogue request and player initialization run in parallel.
      // Apply a dynamically selected reciter even if the API completed first.
      if (selectedReciter.id != handler.reciter.id) {
        await handler.selectReciter(selectedReciter);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = 'تعذّر تهيئة مشغّل القرآن: ' + error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadReciters() async {
    final List<QuranReciter> loaded = await QuranReciter.loadCurated();
    if (!mounted || loaded.isEmpty) return;
    final QuranReciter selected = loaded.firstWhere(
      (QuranReciter item) =>
          item.id == _reciter.id ||
          item.nameEn.toLowerCase().contains('mishary'),
      orElse: () => loaded.first,
    );
    setState(() {
      _reciters = loaded;
      _reciter = selected;
    });
    final QuranAudioHandler? handler = _handler;
    if (handler != null) await handler.selectReciter(selected);
  }

  List<QuranReciter> _filterReciters() {
    final String query = _reciterQuery.trim().toLowerCase();
    if (query.isEmpty) return _reciters;
    return _reciters.where((QuranReciter item) =>
      item.nameAr.contains(query) ||
      item.nameEn.toLowerCase().contains(query) ||
      item.displayRiwayah.toLowerCase().contains(query)
    ).toList(growable: false);
  }

  @override
  void dispose() {
    _reciterSearchController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _selectReciter(QuranReciter reciter) async {
    final QuranAudioHandler? handler = _handler;
    if (handler == null) return;
    setState(() => _reciter = reciter);
    await handler.selectReciter(reciter);
  }

  List<Surah> _filterSurahs(List<Surah> surahs) {
    final String query = _query.trim().toLowerCase();
    return surahs.where((Surah surah) {
      if (!_reciter.supportsSurah(surah.id)) return false;
      if (query.isEmpty) return true;
      return surah.id.toString() == query ||
          surah.nameAr.contains(query) ||
          surah.nameEn.toLowerCase().contains(query) ||
          surah.translatedName.toLowerCase().contains(query);
    }).toList(growable: false);
  }

  Future<void> _playSurah(Surah surah) async {
    final QuranAudioHandler? handler = _handler;
    if (handler != null) await handler.playSurah(surah.id);
  }

  @override
  Widget build(BuildContext context) {
    final bool arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    final String title = arabic ? 'القرآن الكريم · استماع' : 'Quran · Listen';

    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(Icons.cloud_off_rounded, size: 42),
                const SizedBox(height: 12),
                Text(_loadError!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    setState(() {
                      _loadError = null;
                      _loading = true;
                    });
                    unawaited(_initialise());
                  },
                  icon: const Icon(Icons.refresh),
                  label: Text(arabic ? 'إعادة المحاولة' : 'Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final QuranAudioHandler handler = _handler!;
    final ColorScheme colors = Theme.of(context).colorScheme;
    final List<Surah> visibleSurahs = _filterSurahs(_quran!.surahs);
    final List<QuranReciter> visibleReciters = _filterReciters();

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: <Widget>[
          IconButton(
            tooltip: arabic ? 'إدارة التنزيلات' : 'Manage downloads',
            icon: const Icon(Icons.download_for_offline_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => QuranDownloadsScreen(reciter: _reciter),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  arabic ? 'اختر القارئ' : 'Choose reciter',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _reciterSearchController,
                  onChanged: (String value) => setState(() => _reciterQuery = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: arabic ? 'ابحث عن قارئ أو رواية' : 'Search reciter or riwayah',
                    prefixIcon: const Icon(Icons.person_search_rounded),
                    suffixIcon: _reciterQuery.isEmpty
                        ? null
                        : IconButton(
                            tooltip: arabic ? 'مسح البحث' : 'Clear search',
                            onPressed: () {
                              _reciterSearchController.clear();
                              setState(() => _reciterQuery = '');
                            },
                            icon: const Icon(Icons.close),
                          ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                if (visibleReciters.isEmpty)
                  Text(arabic ? 'لا يوجد قارئ مطابق.' : 'No matching reciter.')
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: <Widget>[
                      for (final QuranReciter reciter in visibleReciters)
                        ChoiceChip(
                          selected: _reciter.id == reciter.id,
                          label: Text(
                            (arabic ? reciter.nameAr : reciter.nameEn) +
                                '\n' + reciter.displayRiwayah,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10),
                          ),
                          onSelected: (_) => unawaited(_selectReciter(reciter)),
                        ),
                    ],
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: _searchController,
                  onChanged: (String value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: arabic
                        ? 'ابحث برقم السورة أو اسمها'
                        : 'Search by surah number or name',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: arabic ? 'مسح البحث' : 'Clear search',
                            onPressed: () {
                              _searchController.clear();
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
              ],
            ),
          ),
          _NowPlayingCard(handler: handler, arabic: arabic),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    arabic ? 'السور الـ114' : 'All 114 surahs',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                Text(
                  visibleSurahs.length.toString() + ' / 114',
                  textDirection: TextDirection.ltr,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
          Expanded(
            child: visibleSurahs.isEmpty
                ? Center(
                    child: Text(
                      arabic ? 'لا توجد سورة مطابقة للبحث.' : 'No matching surah.',
                    ),
                  )
                : StreamBuilder<MediaItem?>(
                    stream: handler.mediaItem,
                    initialData: handler.latestMediaItem,
                    builder: (BuildContext context,
                        AsyncSnapshot<MediaItem?> mediaSnapshot) {
                      final int? currentSurah =
                          mediaSnapshot.data?.extras?['surah'] as int?;
                      final Duration? currentDuration =
                          mediaSnapshot.data?.duration;

                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 16),
                        itemCount: visibleSurahs.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (BuildContext context, int index) {
                          final Surah surah = visibleSurahs[index];
                          final bool selected = currentSurah == surah.id;
                          final String place = surah.isMeccan
                              ? (arabic ? 'مكية' : 'Meccan')
                              : (arabic ? 'مدنية' : 'Medinan');
                          String subtitle =
                              place + ' · ' + surah.ayahCount.toString();
                          subtitle += arabic ? ' آية' : ' ayahs';
                          if (selected && currentDuration != null) {
                            subtitle += ' · ' + _formatDuration(currentDuration);
                          }

                          return ListTile(
                            dense: true,
                            selected: selected,
                            selectedTileColor: colors.primary.withOpacity(0.08),
                            onTap: () => unawaited(_playSurah(surah)),
                            leading: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: selected
                                    ? colors.primary
                                    : colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Center(
                                child: Text(
                                  surah.id.toString(),
                                  style: TextStyle(
                                    color: selected
                                        ? colors.onPrimary
                                        : colors.onSurface,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            title: Text(
                              surah.nameAr,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(subtitle),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                IconButton(
                                  tooltip: arabic ? 'تنزيل السورة' : 'Download surah',
                                  onPressed: () => unawaited(
                                    ref.read(quranDownloadManagerProvider).enqueueSurah(
                                      _reciter,
                                      surah.id,
                                      priorityHigh: true,
                                    ),
                                  ),
                                  icon: const Icon(Icons.download_rounded, size: 20),
                                ),
                                Icon(
                                  selected
                                      ? Icons.graphic_eq_rounded
                                      : Icons.play_circle_outline_rounded,
                                  color: selected
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _NowPlayingCard extends StatelessWidget {
  const _NowPlayingCard({required this.handler, required this.arabic});

  final QuranAudioHandler handler;
  final bool arabic;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;

    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      initialData: handler.latestMediaItem,
      builder: (BuildContext context, AsyncSnapshot<MediaItem?> mediaSnapshot) {
        final MediaItem? item = mediaSnapshot.data;
        return StreamBuilder<PlaybackState>(
          stream: handler.playbackState,
          initialData: handler.latestPlaybackState,
          builder: (BuildContext context,
              AsyncSnapshot<PlaybackState> stateSnapshot) {
            final PlaybackState state =
                stateSnapshot.data ?? handler.latestPlaybackState;
            final bool busy =
                state.processingState == AudioProcessingState.loading ||
                state.processingState == AudioProcessingState.buffering;
            final Duration duration = item?.duration ?? Duration.zero;

            return Card(
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 2),
              clipBehavior: Clip.antiAlias,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      colors.primaryContainer,
                      colors.surfaceContainerHighest,
                    ],
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(14, 13, 14, 10),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            color: colors.primary.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            Icons.menu_book_rounded,
                            color: colors.primary,
                            size: 30,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                item?.title ??
                                    (arabic ? 'اختر سورة للاستماع' : 'Select a surah'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                item?.artist ??
                                    (arabic ? handler.reciter.nameAr : handler.reciter.nameEn),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                busy
                                    ? (arabic ? 'جارٍ تحميل التلاوة…' : 'Buffering…')
                                    : state.playing
                                        ? (arabic ? 'قيد التشغيل' : 'Playing')
                                        : (arabic ? 'جاهز للاستماع' : 'Ready to listen'),
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    StreamBuilder<Duration>(
                      stream: AudioService.position,
                      initialData: Duration.zero,
                      builder: (BuildContext context,
                          AsyncSnapshot<Duration> snapshot) {
                        return _AudioSeekSlider(
                          duration: duration,
                          position: snapshot.data ?? Duration.zero,
                          onSeek: handler.seek,
                        );
                      },
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        StreamBuilder<Duration>(
                          stream: AudioService.position,
                          initialData: Duration.zero,
                          builder: (_, snapshot) => Text(
                            _formatDuration(snapshot.data ?? Duration.zero),
                            textDirection: TextDirection.ltr,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                        Text(
                          duration == Duration.zero
                              ? '--:--'
                              : _formatDuration(duration),
                          textDirection: TextDirection.ltr,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                    ValueListenableBuilder<String?>(
                      valueListenable: handler.errorListenable,
                      builder: (BuildContext context, String? error, Widget? child) {
                        if (error == null) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  error,
                                  style: TextStyle(
                                    color: colors.error,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: item == null
                                    ? null
                                    : () {
                                        final int id = item.extras?['surah'] as int;
                                        unawaited(handler.playSurah(id));
                                      },
                                child: Text(arabic ? 'إعادة' : 'Retry'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        IconButton(
                          tooltip: arabic ? 'تكرار السورة' : 'Repeat surah',
                          onPressed: () =>
                              unawaited(handler.setRepeatOne(!handler.repeatOne)),
                          color: handler.repeatOne ? colors.primary : null,
                          icon: const Icon(Icons.repeat_one_rounded),
                        ),
                        IconButton(
                          tooltip: arabic ? 'السابق' : 'Previous',
                          onPressed: item == null ? null : handler.skipToPrevious,
                          icon: const Icon(Icons.skip_previous_rounded, size: 30),
                        ),
                        SizedBox(
                          width: 54,
                          height: 54,
                          child: FilledButton(
                            onPressed: item == null || busy
                                ? null
                                : () => unawaited(
                                      state.playing ? handler.pause() : handler.play(),
                                    ),
                            style: FilledButton.styleFrom(
                              shape: const CircleBorder(),
                              padding: EdgeInsets.zero,
                            ),
                            child: busy
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : Icon(
                                    state.playing
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 32,
                                  ),
                          ),
                        ),
                        IconButton(
                          tooltip: arabic ? 'التالي' : 'Next',
                          onPressed: item == null ? null : handler.skipToNext,
                          icon: const Icon(Icons.skip_next_rounded, size: 30),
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
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              state.speed.toStringAsFixed(2) + 'x',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      arabic
                          ? 'مصدر التلاوة: MP3Quran.net'
                          : 'Audio source: MP3Quran.net',
                      style: Theme.of(context).textTheme.labelSmall,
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

class _AudioSeekSlider extends StatefulWidget {
  const _AudioSeekSlider({
    required this.duration,
    required this.position,
    required this.onSeek,
  });

  final Duration duration;
  final Duration position;
  final Future<void> Function(Duration) onSeek;

  @override
  State<_AudioSeekSlider> createState() => _AudioSeekSliderState();
}

class _AudioSeekSliderState extends State<_AudioSeekSlider> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final int total = widget.duration.inMilliseconds;
    if (total <= 0) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(),
      );
    }
    final double current =
        widget.position.inMilliseconds.clamp(0, total).toDouble();
    final double value = (_dragValue ?? current).clamp(0, total.toDouble());
    return Slider(
      min: 0,
      max: total.toDouble(),
      value: value,
      onChanged: (double next) => setState(() => _dragValue = next),
      onChangeEnd: (double next) {
        setState(() => _dragValue = null);
        unawaited(widget.onSeek(Duration(milliseconds: next.round())));
      },
    );
  }
}

String _formatDuration(Duration duration) {
  final int hours = duration.inHours;
  final String minutes =
      duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final String seconds =
      duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (hours > 0) return hours.toString() + ':' + minutes + ':' + seconds;
  return duration.inMinutes.remainder(60).toString().padLeft(2, '0') +
      ':' + seconds;
}
