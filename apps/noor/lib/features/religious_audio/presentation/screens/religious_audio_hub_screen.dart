import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/features/quran_audio/data/quran_audio_handler.dart';
import 'package:awan/features/quran_audio/presentation/providers/quran_audio_providers.dart';
import 'package:awan/features/quran_tafseer/presentation/providers/quran_providers.dart';
import 'package:awan/features/religious_audio/data/religious_audio_catalog.dart';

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
  ReligiousAudioCategory _category = ReligiousAudioCategory.podcast;
  String? _playerError;

  @override
  void initState() {
    super.initState();
    _catalog = ReligiousAudioCatalog.load();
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
      if (mounted) setState(() => _playerError = error.toString());
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<ReligiousAudioTrack> _filter(List<ReligiousAudioTrack> tracks) {
    final String query = _query.trim().toLowerCase();
    return tracks.where((ReligiousAudioTrack track) {
      final bool categoryMatches =
          _category == ReligiousAudioCategory.podcast ||
              track.categories.contains(_category);
      final bool textMatches = query.isEmpty ||
          track.title.toLowerCase().contains(query) ||
          track.publisher.toLowerCase().contains(query) ||
          track.description.toLowerCase().contains(query);
      return categoryMatches && textMatches;
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final bool arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    return Scaffold(
      appBar: AppBar(
        title: Text(arabic ? 'مركز الصوتيات الدينية' : 'Religious audio hub'),
      ),
      body: FutureBuilder<List<ReligiousAudioTrack>>(
        future: _catalog,
        builder: (BuildContext context,
            AsyncSnapshot<List<ReligiousAudioTrack>> snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return _errorState(arabic);
          final List<ReligiousAudioTrack> visible =
              _filter(snapshot.data ?? <ReligiousAudioTrack>[]);
          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: TextField(
                  controller: _search,
                  onChanged: (String value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: arabic ? 'ابحث في الحلقات الصوتية' : 'Search audio episodes',
                    prefixIcon: const Icon(Icons.search),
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
                    _categoryChip(
                      ReligiousAudioCategory.podcast,
                      arabic ? 'البودكاست' : 'Podcasts',
                    ),
                    _categoryChip(
                      ReligiousAudioCategory.hadith,
                      arabic ? 'الحديث' : 'Hadith',
                    ),
                    _categoryChip(
                      ReligiousAudioCategory.stories,
                      arabic ? 'القصص والسيرة' : 'Stories & Seerah',
                    ),
                  ],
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
                        child: Text(arabic
                            ? 'لا توجد حلقات في هذا التصنيف حالياً.'
                            : 'No episodes in this category yet.'),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                        itemCount: visible.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (BuildContext context, int index) {
                          final ReligiousAudioTrack track = visible[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            leading: CircleAvatar(
                              backgroundColor:
                                  Theme.of(context).colorScheme.primaryContainer,
                              child: Icon(
                                track.categories.contains(ReligiousAudioCategory.hadith)
                                    ? Icons.menu_book_rounded
                                    : track.categories.contains(ReligiousAudioCategory.stories)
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
                            subtitle: Text(
                              track.publisher +
                                  (track.publishedAt == null
                                      ? ''
                                      : ' · ' +
                                          track.publishedAt!.toLocal().toString().split(' ').first),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: IconButton(
                              tooltip: arabic ? 'تشغيل الحلقة' : 'Play episode',
                              onPressed: _handler == null
                                  ? null
                                  : () => unawaited(_play(track, visible)),
                              icon: const Icon(Icons.play_circle_outline_rounded),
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

  Widget _categoryChip(ReligiousAudioCategory category, String label) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 7),
      child: ChoiceChip(
        label: Text(label),
        selected: _category == category,
        onSelected: (_) => setState(() => _category = category),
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
