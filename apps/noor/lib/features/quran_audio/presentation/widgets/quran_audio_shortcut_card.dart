import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/features/quran_audio/presentation/providers/quran_audio_providers.dart';
import 'package:awan/features/quran_audio/presentation/screens/quran_audio_player_screen.dart';

/// Tall portrait entry point, separate from the existing Quran reading tile.
class QuranAudioShortcutCard extends ConsumerWidget {
  const QuranAudioShortcutCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.watch(activeQuranAudioHandlerProvider);
    final ColorScheme colors = Theme.of(context).colorScheme;
    final bool arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';

    return Semantics(
      button: true,
      label: arabic ? 'القرآن الكريم، استماع صوتي' : 'Quran listening',
      hint: arabic ? 'فتح القارئ واختيار السورة والقارئ' : 'Open reciter and surah selection',
      child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
        width: 156,
        height: 192,
        child: StreamBuilder<MediaItem?>(
          stream: handler?.mediaItem,
          initialData: handler?.latestMediaItem,
          builder: (BuildContext context, AsyncSnapshot<MediaItem?> snapshot) {
            final MediaItem? item = snapshot.data;
            return Card(
              clipBehavior: Clip.antiAlias,
              margin: EdgeInsets.zero,
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const QuranAudioPlayerScreen(),
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        colors.primaryContainer,
                        colors.surfaceContainerHighest,
                      ],
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: colors.primary.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Icon(
                            Icons.headphones_rounded,
                            size: 27,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            arabic ? 'القرآن الكريم' : 'Holy Quran',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            arabic ? 'استماع صوتي' : 'Audio recitation',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 7),
                          Text(
                            item == null
                                ? (arabic ? 'اختر قارئك وسورتك' : 'Choose a reciter and surah')
                                : item.title + ' · ' + (item.artist ?? ''),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: colors.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                      Row(
                        children: <Widget>[
                          Icon(
                            item == null
                                ? Icons.play_circle_outline_rounded
                                : Icons.graphic_eq_rounded,
                            color: colors.primary,
                            size: 18,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            item == null
                                ? (arabic ? 'ابدأ الاستماع' : 'Start listening')
                                : (arabic ? 'المشغّل مفتوح' : 'Player ready'),
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: colors.primary,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ));
  }
}
