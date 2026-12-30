import 'package:flutter/material.dart';

import 'package:awan/features/religious_audio/presentation/screens/religious_audio_hub_screen.dart';

class ReligiousAudioShortcutCard extends StatelessWidget {
  const ReligiousAudioShortcutCard({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final bool arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    return Semantics(
      button: true,
      label: arabic ? 'الصوتيات الدينية' : 'Religious audio',
      hint: arabic ? 'فتح البودكاست والحديث والقصص' : 'Open podcasts, hadith and stories',
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox(
          width: 156,
          height: 192,
          child: Card(
            clipBehavior: Clip.antiAlias,
            margin: EdgeInsets.zero,
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ReligiousAudioHubScreen(),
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
                        child: Icon(Icons.library_music_rounded,
                            size: 27, color: colors.primary),
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          arabic ? 'الصوتيات الدينية' : 'Religious Audio',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          arabic ? 'بودكاست · حديث · قصص' : 'Podcasts · Hadith · Stories',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 7),
                        Text(
                          arabic ? 'مكتبة صوتية متجددة' : 'Explore audio series',
                          maxLines: 1,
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
                        Icon(Icons.play_circle_outline_rounded,
                            color: colors.primary, size: 18),
                        const SizedBox(width: 5),
                        Text(
                          arabic ? 'استكشف الآن' : 'Explore now',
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
          ),
        ),
      ),
    );
  }
}
