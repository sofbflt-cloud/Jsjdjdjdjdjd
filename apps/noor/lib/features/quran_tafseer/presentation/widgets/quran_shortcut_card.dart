import 'package:flutter/material.dart';

import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/features/quran_tafseer/presentation/screens/quran_pdf_reader_screen.dart';

/// The Quran dashboard shortcut opens the complete downloadable Warsh PDF.
class QuranShortcutCard extends StatelessWidget {
  const QuranShortcutCard({super.key});

  @override
  Widget build(BuildContext context) {
    final bool arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const QuranPdfReaderScreen(),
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
                  color: Theme.of(context).colorScheme.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.menu_book_outlined,
                  color: Theme.of(context).colorScheme.primary,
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
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      arabic
                          ? 'مصحف المدينة برواية ورش · 576 صفحة'
                          : 'Madinah Mushaf · Warsh narration · 576 pages',
                      style: Theme.of(context).textTheme.bodySmall,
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
