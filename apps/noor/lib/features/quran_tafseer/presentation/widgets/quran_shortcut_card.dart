import 'package:flutter/material.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/features/quran_tafseer/presentation/screens/quran_home_screen.dart';

/// Opens the Warsh Madinah Mushaf, available offline after its first download.
class QuranShortcutCard extends StatelessWidget {
  const QuranShortcutCard({super.key});

  @override
  Widget build(BuildContext context) {
    final bool arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    final ThemeData theme = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const QuranHomeScreen(),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.menu_book_rounded,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      context.l10n.quranTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      arabic
                          ? 'مصحف المدينة برواية ورش · يعمل دون إنترنت بعد التنزيل'
                          : 'Madinah Mushaf · offline after download',
                      style: theme.textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
