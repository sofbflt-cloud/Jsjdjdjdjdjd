#!/usr/bin/env python3
"""Apply the final downloadable Warsh Mushaf integration to an assembled NOOR app.

This runs after the pinned Awan source and the existing product-refresh scripts.
It is intentionally idempotent: CI can reassemble the complete source tree on
every build without losing the PDF reader, its first-launch prompt, or routing.
"""
from __future__ import annotations

import sys
from pathlib import Path
import subprocess

ROOT = Path(sys.argv[1]).resolve()


def read(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        raise SystemExit(f"Required source file is missing: {path}")
    return path.read_text(encoding="utf-8")


def write(relative: str, content: str) -> None:
    path = ROOT / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")


def replace_once(relative: str, old: str, new: str, description: str) -> None:
    source = read(relative)
    if new in source:
        return
    if old not in source:
        raise SystemExit(f"Could not apply Warsh Mushaf patch: {description}")
    write(relative, source.replace(old, new, 1))


# 1) The PDF renderer is a real runtime dependency, not a dev-only package.
pubspec_path = "pubspec.yaml"
pubspec = read(pubspec_path)
if "  pdfx: ^2.11.1" not in pubspec:
    archive_anchor = "  archive: ^4.4.0\n"
    if archive_anchor not in pubspec:
        raise SystemExit("Could not add pdfx: archive dependency anchor changed.")
    pubspec = pubspec.replace(
        archive_anchor,
        archive_anchor + "  pdfx: ^2.11.1\n",
        1,
    )
    write(pubspec_path, pubspec)


# 2) Show a one-time first-launch choice. "Later" is remembered; the PDF
# remains reachable from the dashboard and can still be downloaded manually.
shell_path = "lib/features/shell/presentation/app_shell.dart"
replace_once(
    shell_path,
    "import 'dart:async';\n",
    "import 'dart:async';\nimport 'dart:io';\n",
    "dart:io import",
)
replace_once(
    shell_path,
    "import 'package:flutter/services.dart';\n",
    "import 'package:flutter/services.dart';\n"
    "import 'package:path_provider/path_provider.dart';\n",
    "path_provider import",
)
replace_once(
    shell_path,
    "import 'package:awan/features/prayer_engine/presentation/screens/dashboard_screen.dart';\n",
    "import 'package:awan/features/prayer_engine/presentation/screens/dashboard_screen.dart';\n"
    "import 'package:awan/features/quran_tafseer/presentation/screens/quran_pdf_reader_screen.dart';\n",
    "Quran PDF reader import",
)
replace_once(
    shell_path,
    "  static const MethodChannel _prayerFocusChannel = MethodChannel('muslim/prayer_focus');\n",
    "  static const MethodChannel _prayerFocusChannel = MethodChannel('muslim/prayer_focus');\n"
    "  static const String _warshPromptSeenKey = 'warsh_mushaf_first_launch_prompt_seen_v1';\n"
    "  static const int _warshMushafExpectedBytes = 153106439;\n",
    "first-launch prompt constants",
)
replace_once(
    shell_path,
    "  bool _focusVisible = false;\n",
    "  bool _focusVisible = false;\n"
    "  bool _startupReady = false;\n"
    "  String? _deferredPrayerPayload;\n",
    "defer prayer focus until startup prompts finish",
)
replace_once(
    shell_path,
    "  Future<void> _startup() async {\n"
    "    await _requestFirstRunPermissions();\n",
    "  Future<void> _startup() async {\n"
    "    await _requestFirstRunPermissions();\n"
    "    await _maybePromptForWarshMushaf();\n",
    "first-launch prompt startup call",
)
replace_once(
    shell_path,
    "    await _consumePendingPrayerPayload();\n"
    "    await _maybeShowLatestPrayer();\n",
    "    _startupReady = true;\n"
    "    final String? deferredPayload = _deferredPrayerPayload;\n"
    "    _deferredPrayerPayload = null;\n"
    "    if (deferredPayload != null) {\n"
    "      await _openPrayerFocusFromPayload(deferredPayload);\n"
    "    }\n"
    "    await _consumePendingPrayerPayload();\n"
    "    await _maybeShowLatestPrayer();\n",
    "defer prayer focus until startup prompts finish",
)
replace_once(
    shell_path,
    "  Future<void> _maybeShowLatestPrayer() async {\n"
    "    if (!mounted || _focusVisible) return;\n",
    "  Future<void> _maybeShowLatestPrayer() async {\n"
    "    if (!mounted || _focusVisible || !_startupReady) return;\n",
    "prevent prayer focus from covering startup prompts",
)
replace_once(
    shell_path,
    "  Future<void> _openPrayerFocusFromPayload(String payload) async {\n"
    "    if (!mounted || _focusVisible || !ref.read(settingsProvider).prayerFocusEnabled) {\n"
    "      return;\n"
    "    }\n",
    "  Future<void> _openPrayerFocusFromPayload(String payload) async {\n"
    "    if (!mounted) return;\n"
    "    if (!_startupReady) {\n"
    "      _deferredPrayerPayload = payload;\n"
    "      return;\n"
    "    }\n"
    "    if (_focusVisible || !ref.read(settingsProvider).prayerFocusEnabled) return;\n",
    "defer native prayer screen while first-run Mushaf prompt is open",
)

prompt_method = r"""
  Future<void> _maybePromptForWarshMushaf() async {
    final preferences = ref.read(sharedPreferencesProvider);
    if (preferences.getBool(_warshPromptSeenKey) == true) return;

    // A previously downloaded copy should not trigger the first-launch prompt
    // again, including after an app update or a restored app-data backup.
    try {
      final Directory supportDirectory = await getApplicationSupportDirectory();
      final File savedMushaf = File(
        supportDirectory.path + '/quran/warsh_madinah.pdf',
      );
      if (await savedMushaf.exists() &&
          await savedMushaf.length() == _warshMushafExpectedBytes) {
        await preferences.setBool(_warshPromptSeenKey, true);
        return;
      }
    } catch (_) {
      // The reader performs its own storage check and offers a retry.
    }

    if (!mounted) return;
    final bool arabic = ref.read(settingsProvider).localeCode == 'ar';
    final bool? download = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(
          arabic ? 'تنزيل المصحف الكامل' : 'Download the complete Mushaf',
        ),
        content: Text(
          arabic
              ? 'هل تريد تنزيل مصحف المدينة النبوية برواية ورش عن نافع؟ سيُحفظ داخل التطبيق ويعمل دون إنترنت بعد اكتمال التنزيل.'
              : 'Download the complete Madinah Mushaf in the Warsh narration? It will be saved inside the app and available offline after the download finishes.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(arabic ? 'لاحقًا' : 'Later'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.download_rounded),
            label: Text(arabic ? 'تنزيل الآن' : 'Download now'),
          ),
        ],
      ),
    );

    if (!mounted || download == null) return;
    await preferences.setBool(_warshPromptSeenKey, true);
    if (download) {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext _) => const QuranPdfReaderScreen(),
        ),
      );
    }
  }

"""
replace_once(
    shell_path,
    "  Future<void> _requestFirstRunPermissions() async {\n",
    prompt_method + "  Future<void> _requestFirstRunPermissions() async {\n",
    "first-launch prompt method",
)


# 3) The dashboard Quran card must always lead to the complete Warsh PDF.
card_path = "lib/features/quran_tafseer/presentation/widgets/quran_shortcut_card.dart"
card_source = """import 'package:flutter/material.dart';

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
"""
write(card_path, card_source)


# 4) The PDF reader is product-owned code, not present in the pinned upstream
# Awan repository. Restore it from this repository's maintained template on
# every clean assembly instead of trying to patch a file that upstream lacks.
reader_relative = "lib/features/quran_tafseer/presentation/screens/quran_pdf_reader_screen.dart"
reader_template = Path(__file__).resolve().parent / "templates" / "quran_pdf_reader_screen.dart"
if not reader_template.is_file():
    raise SystemExit(f"Required Warsh PDF reader template is missing: {reader_template}")

reader = reader_template.read_text(encoding="utf-8")
required_reader_contract = (
    "package:pdfx/pdfx.dart",
    "_expectedBytes = 153106439",
    "_expectedSha256",
    "_pageCount = 576",
    "mediafire.com/download/q6633wfx6omluxu",
    "islamdoc.com/Coran/WARSH__MADINAH.pdf",
    "mushafDownloadProgress",
)
missing = [token for token in required_reader_contract if token not in reader]
if missing:
    raise SystemExit("Warsh PDF reader template is incomplete: " + ", ".join(missing))
write(reader_relative, reader)

print(
    "Warsh Mushaf integration applied: pdfx dependency, maintained verified PDF "
    "reader template, first-launch prompt, and direct PDF dashboard route."
)

# The release workflow assembles a clean upstream checkout. Apply the same
# product-owned background-adhan files after that source is assembled, so the
# release APK cannot silently lose its Android alarm receivers or permissions.
background_script = Path(__file__).resolve().with_name("rafeeqak_background_adhan.py")
if not background_script.is_file():
    raise SystemExit(f"Required background adhan integration script is missing: {background_script}")
subprocess.run(
    [sys.executable, str(background_script), str(ROOT)],
    check=True,
)
