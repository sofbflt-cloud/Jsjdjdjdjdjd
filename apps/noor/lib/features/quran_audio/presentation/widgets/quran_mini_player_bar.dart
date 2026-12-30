import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/features/quran_audio/presentation/providers/quran_audio_providers.dart';
import 'package:awan/features/quran_audio/presentation/screens/quran_audio_player_screen.dart';
import 'package:awan/features/religious_audio/presentation/screens/religious_audio_hub_screen.dart';

class QuranMiniPlayerBar extends ConsumerWidget {
  const QuranMiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.watch(activeQuranAudioHandlerProvider);
    if (handler == null) return const SizedBox.shrink();

    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      initialData: handler.latestMediaItem,
      builder: (BuildContext context, AsyncSnapshot<MediaItem?> snapshot) {
        final MediaItem? item = snapshot.data;
        if (item == null) return const SizedBox.shrink();

        return StreamBuilder<PlaybackState>(
          stream: handler.playbackState,
          initialData: handler.latestPlaybackState,
          builder: (BuildContext context, AsyncSnapshot<PlaybackState> stateSnapshot) {
            final PlaybackState state =
                stateSnapshot.data ?? handler.latestPlaybackState;
            final ColorScheme colors = Theme.of(context).colorScheme;
            return Material(
              color: colors.surfaceContainerHighest,
              child: InkWell(
                onTap: () {
                  final bool religious = item.extras?['kind'] == 'religious_audio';
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => religious
                          ? const ReligiousAudioHubScreen()
                          : const QuranAudioPlayerScreen(),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 7, 8, 7),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: colors.primary.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.menu_book_rounded, color: colors.primary),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            Text(
                              item.artist ?? 'القرآن الكريم',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: state.playing ? 'إيقاف مؤقت' : 'استئناف',
                        onPressed: () {
                          if (state.playing) {
                            handler.pause();
                          } else {
                            handler.play();
                          }
                        },
                        icon: Icon(
                          state.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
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
