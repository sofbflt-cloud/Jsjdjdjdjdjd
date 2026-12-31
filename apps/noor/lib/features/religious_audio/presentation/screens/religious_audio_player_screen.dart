import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';

import 'package:awan/features/quran_audio/data/quran_audio_handler.dart';

class ReligiousAudioPlayerScreen extends StatefulWidget {
  const ReligiousAudioPlayerScreen({
    required this.handler,
    super.key,
  });

  final QuranAudioHandler handler;

  @override
  State<ReligiousAudioPlayerScreen> createState() =>
      _ReligiousAudioPlayerScreenState();
}

class _ReligiousAudioPlayerScreenState
    extends State<ReligiousAudioPlayerScreen> {
  Timer? _clock;
  DateTime? _sleepTimerEndsAt;

  @override
  void initState() {
    super.initState();
    _sleepTimerEndsAt = widget.handler.sleepTimerEnd;
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _sleepTimerEndsAt != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  String _format(Duration value) {
    final String hours = value.inHours > 0
        ? value.inHours.toString().padLeft(2, '0') + ':'
        : '';
    final String minutes =
        value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final String seconds =
        value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours + minutes + ':' + seconds;
  }

  String _remainingTimer(DateTime? end) {
    if (end == null) return '';
    final Duration left = end.difference(DateTime.now());
    if (left <= Duration.zero) return '';
    return _format(left);
  }

  Future<void> _chooseSleepTimer(bool arabic) async {
    final Duration? selected = await showModalBottomSheet<Duration?>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        final ColorScheme colors = Theme.of(sheetContext).colorScheme;
        final List<Duration> values = <Duration>[
          const Duration(minutes: 15),
          const Duration(minutes: 30),
          const Duration(minutes: 45),
          const Duration(minutes: 60),
          const Duration(minutes: 90),
        ];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  arabic ? 'مؤقّت إيقاف التشغيل' : 'Sleep timer',
                  style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  arabic
                      ? 'سيتم إيقاف الصوت تلقائياً عند انتهاء المدة.'
                      : 'Audio will pause automatically when the timer ends.',
                  style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 12),
                for (final Duration duration in values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.timer_outlined),
                    title: Text(
                      duration.inMinutes.toString() +
                          (arabic ? ' دقيقة' : ' minutes'),
                    ),
                    onTap: () => Navigator.of(sheetContext).pop(duration),
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.timer_off_outlined),
                  title: Text(arabic ? 'إلغاء المؤقّت' : 'Cancel timer'),
                  onTap: () => Navigator.of(sheetContext).pop(Duration.zero),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || selected == null) return;
    if (selected == Duration.zero) {
      await widget.handler.setSleepTimer(null);
      setState(() => _sleepTimerEndsAt = null);
    } else {
      await widget.handler.setSleepTimer(selected);
      setState(() => _sleepTimerEndsAt = DateTime.now().add(selected));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final bool arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';

    return Scaffold(
      appBar: AppBar(
        title: Text(arabic ? 'المشغل الصوتي' : 'Audio player'),
        actions: <Widget>[
          IconButton(
            tooltip: arabic ? 'مؤقّت النوم' : 'Sleep timer',
            onPressed: () => _chooseSleepTimer(arabic),
            icon: const Icon(Icons.bedtime_outlined),
          ),
        ],
      ),
      body: StreamBuilder<MediaItem?>(
        stream: widget.handler.mediaItem,
        initialData: widget.handler.latestMediaItem,
        builder: (context, itemSnapshot) {
          final MediaItem? item = itemSnapshot.data;
          if (item == null) {
            return Center(
              child:
                  Text(arabic ? 'لا توجد مادة قيد التشغيل.' : 'Nothing is playing.'),
            );
          }

          return StreamBuilder<PlaybackState>(
            stream: widget.handler.playbackState,
            initialData: widget.handler.latestPlaybackState,
            builder: (context, stateSnapshot) {
              final PlaybackState state =
                  stateSnapshot.data ?? widget.handler.latestPlaybackState;
              final int total = item.duration?.inMilliseconds ?? 0;

              return LayoutBuilder(
                builder: (context, constraints) {
                  final double artSize =
                      (constraints.maxWidth * 0.64).clamp(210.0, 290.0);
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Center(
                          child: Container(
                            width: artSize,
                            height: artSize,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: <Color>[
                                  colors.primaryContainer,
                                  colors.secondaryContainer,
                                  colors.surfaceContainerHighest,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(32),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: colors.shadow.withOpacity(0.12),
                                  blurRadius: 30,
                                  offset: const Offset(0, 14),
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.auto_stories_rounded,
                              color: colors.primary,
                              size: artSize * 0.34,
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          item.title,
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w900,
                                height: 1.2,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.artist ?? '',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 26),
                        StreamBuilder<Duration>(
                          stream: AudioService.position,
                          initialData: state.updatePosition,
                          builder: (context, positionSnapshot) {
                            final Duration position =
                                positionSnapshot.data ?? state.updatePosition;
                            final double maxValue =
                                total > 0 ? total.toDouble() : 1;
                            final double current = total > 0
                                ? position.inMilliseconds
                                    .clamp(0, total)
                                    .toDouble()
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
                                            widget.handler.seek(
                                              Duration(
                                                milliseconds: value.round(),
                                              ),
                                            ),
                                          ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: <Widget>[
                                      Text(
                                        _format(position),
                                        textDirection: TextDirection.ltr,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium,
                                      ),
                                      Text(
                                        total > 0
                                            ? _format(Duration(milliseconds: total))
                                            : '--:--',
                                        textDirection: TextDirection.ltr,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: <Widget>[
                            IconButton(
                              tooltip: arabic ? 'السابق' : 'Previous',
                              onPressed: widget.handler.skipToPrevious,
                              icon: const Icon(Icons.skip_previous_rounded),
                              iconSize: 30,
                            ),
                            IconButton.filledTonal(
                              tooltip: arabic ? 'رجوع 15 ثانية' : 'Rewind 15 seconds',
                              onPressed: widget.handler.rewind,
                              icon: const Icon(Icons.replay_10_rounded),
                              iconSize: 26,
                            ),
                            SizedBox(
                              width: 70,
                              height: 70,
                              child: IconButton.filled(
                                tooltip: state.playing
                                    ? (arabic ? 'إيقاف مؤقت' : 'Pause')
                                    : (arabic ? 'تشغيل' : 'Play'),
                                onPressed: () => unawaited(
                                  state.playing
                                      ? widget.handler.pause()
                                      : widget.handler.play(),
                                ),
                                icon: Icon(
                                  state.playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  size: 37,
                                ),
                              ),
                            ),
                            IconButton.filledTonal(
                              tooltip: arabic ? 'تقديم 15 ثانية' : 'Forward 15 seconds',
                              onPressed: widget.handler.fastForward,
                              icon: const Icon(Icons.forward_10_rounded),
                              iconSize: 26,
                            ),
                            IconButton(
                              tooltip: arabic ? 'التالي' : 'Next',
                              onPressed: widget.handler.skipToNext,
                              icon: const Icon(Icons.skip_next_rounded),
                              iconSize: 30,
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 10,
                          runSpacing: 10,
                          children: <Widget>[
                            PopupMenuButton<double>(
                              tooltip: arabic ? 'سرعة التشغيل' : 'Playback speed',
                              initialValue: state.speed,
                              onSelected: (double speed) => unawaited(
                                widget.handler.setPlaybackSpeed(speed),
                              ),
                              itemBuilder: (context) =>
                                  <PopupMenuEntry<double>>[
                                for (final double speed
                                    in <double>[0.75, 1, 1.25, 1.5, 1.75, 2])
                                  PopupMenuItem<double>(
                                    value: speed,
                                    child: Text(
                                      speed.toStringAsFixed(2) + 'x',
                                    ),
                                  ),
                              ],
                              child: _PlayerOptionChip(
                                icon: Icons.speed_rounded,
                                label: state.speed.toStringAsFixed(2) + 'x',
                              ),
                            ),
                            ValueListenableBuilder<DateTime?>(
                              valueListenable:
                                  widget.handler.sleepTimerEndListenable,
                              builder: (context, endsAt, _) {
                                final bool active = endsAt != null;
                                final String remaining =
                                    _remainingTimer(endsAt ?? _sleepTimerEndsAt);
                                return ActionChip(
                                  avatar: Icon(
                                    active
                                        ? Icons.timer_rounded
                                        : Icons.bedtime_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    active && remaining.isNotEmpty
                                        ? (arabic ? 'المؤقّت ' : 'Timer ') + remaining
                                        : (arabic ? 'مؤقّت النوم' : 'Sleep timer'),
                                  ),
                                  onPressed: () => _chooseSleepTimer(arabic),
                                );
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Center(
                          child: Text(
                            arabic
                                ? 'يستمر التشغيل في الخلفية ويمكن التحكم به من الإشعارات وشاشة القفل.'
                                : 'Background playback and lock-screen controls remain available.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  height: 1.5,
                                ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _PlayerOptionChip extends StatelessWidget {
  const _PlayerOptionChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 17),
          const SizedBox(width: 7),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(width: 3),
          const Icon(Icons.expand_more_rounded, size: 16),
        ],
      ),
    );
  }
}
