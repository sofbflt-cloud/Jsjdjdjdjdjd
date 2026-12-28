#!/usr/bin/env python3
"""Location-authority prayer timetables with persistent offline fallback."""
from __future__ import annotations
import shutil
import sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")
TOOLS = Path(__file__).resolve().parent
INTERP = chr(36) + "{"

def read(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        raise SystemExit("Required source file missing: " + str(path))
    return path.read_text(encoding="utf-8")

def write(relative: str, value: str) -> None:
    path = ROOT / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(value, encoding="utf-8")

def replace_once(source: str, old: str, new: str, label: str) -> str:
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"{label}: expected one match, found {count}")
    return source.replace(old, new, 1)

def copy_template(filename: str, destination: str) -> None:
    source = TOOLS / "rafeeqak_templates" / filename
    if not source.is_file():
        raise SystemExit("Missing Iqamah template: " + str(source))
    target = ROOT / destination
    target.parent.mkdir(parents=True, exist_ok=True)
    value = source.read_text(encoding="utf-8")
    value = value.replace(chr(92) + chr(36) + "{", chr(36) + "{")
    target.write_text(value, encoding="utf-8")

# The source has no API key. Iqamah selects the authority timetable for the
# supplied coordinates; in Algeria this resolves to the Ministry method and
# uses published timetables where the service has them.
copy_template(
    "iqamah_prayer_times_datasource.dart",
    "lib/features/prayer_engine/data/datasources/iqamah_prayer_times_datasource.dart",
)

# A source key prevents a cached offline calculation being mistaken for an
# authority timetable, while retaining the existing Isar schema.
entities_path = "lib/features/prayer_engine/domain/entities/prayer_entities.dart"
entities = read(entities_path)
entities = replace_once(
    entities,
    """    this.adjustments = const <String, int>{},
  });

  final double latitude;
  final double longitude;
  final PrayerMethod method;
  final AsrMadhab madhab;
  final HighLatitude highLatitude;
  final Map<String, int> adjustments;""",
    """    this.adjustments = const <String, int>{},
    this.sourceKey = 'calculated',
  });

  final double latitude;
  final double longitude;
  final PrayerMethod method;
  final AsrMadhab madhab;
  final HighLatitude highLatitude;
  final Map<String, int> adjustments;

  /// Distinguishes an official timetable from the local calculation cache.
  final String sourceKey;""",
    "add prayer calculation source identity",
)
old_cache = (
    "      '|" + INTERP + "method.key}|" + INTERP + "madhab.key}|" +
    INTERP + "highLatitude.key}'\n"
    "      '|" + INTERP + "adjustments.entries.map((MapEntry<String, int> e) => "
    + "'" + INTERP + "e.key}:" + INTERP + "e.value}').join(',')}';"
)
new_cache = (
    "      '|" + INTERP + "method.key}|" + INTERP + "madhab.key}|" +
    INTERP + "highLatitude.key}'\n"
    "      '|$sourceKey'\n"
    "      '|" + INTERP + "adjustments.entries.map((MapEntry<String, int> e) => "
    + "'" + INTERP + "e.key}:" + INTERP + "e.value}').join(',')}';"
)
entities = replace_once(entities, old_cache, new_cache, "include source in Isar cache key")
old_props = (
    "        highLatitude,\n"
    "        adjustments.entries.map((MapEntry<String, int> e) => '"
    + INTERP + "e.key}=" + INTERP + "e.value}').join(','),\n"
    "      ];"
)
new_props = (
    "        highLatitude,\n"
    "        sourceKey,\n"
    "        adjustments.entries.map((MapEntry<String, int> e) => '"
    + INTERP + "e.key}=" + INTERP + "e.value}').join(','),\n"
    "      ];"
)
entities = replace_once(entities, old_props, new_props, "include source in spec equality")
write(entities_path, entities)

# Persist which source the user chose. Existing installations default to the
# authority/country timetable, with the local method as a one-tap alternative.
settings_path = "lib/core/settings/app_settings.dart"
settings = read(settings_path)
settings = replace_once(settings,
    "    this.calcMethod = 'egyptian',",
    "    this.calcMethod = 'egyptian',\n    this.prayerTimesSource = 'authority',",
    "settings constructor default")
settings = replace_once(settings,
    "  final String calcMethod;",
    "  final String calcMethod;\n"
    "  /// 'authority' = Iqamah country/authority schedule; 'calculated' = offline engine.\n"
    "  final String prayerTimesSource;",
    "settings source property")
settings = replace_once(settings,
    "    String? calcMethod,",
    "    String? calcMethod,\n    String? prayerTimesSource,",
    "settings copyWith argument")
settings = replace_once(settings,
    "      calcMethod: calcMethod ?? this.calcMethod,",
    "      calcMethod: calcMethod ?? this.calcMethod,\n"
    "      prayerTimesSource: prayerTimesSource ?? this.prayerTimesSource,",
    "settings copyWith value")
settings = replace_once(settings,
    "        'calcMethod': calcMethod,",
    "        'calcMethod': calcMethod,\n"
    "        'prayerTimesSource': prayerTimesSource,",
    "settings JSON output")
settings = replace_once(settings,
    "      calcMethod: pick<String>('calcMethod', defaults.calcMethod),",
    "      calcMethod: pick<String>('calcMethod', defaults.calcMethod),\n"
    "      prayerTimesSource: pick<String>('prayerTimesSource', defaults.prayerTimesSource),",
    "settings JSON input")
write(settings_path, settings)

# The repository fetches a month once, caches it in Isar, and keeps returning
# that cache when offline. Any missing day is computed locally.
repository_path = "lib/features/prayer_engine/data/repositories/prayer_repository_impl.dart"
repository = read(repository_path)
repository = replace_once(
    repository,
    "import 'package:awan/features/prayer_engine/data/datasources/prayer_local_datasource.dart';",
    "import 'package:awan/features/prayer_engine/data/datasources/prayer_local_datasource.dart';\n"
    "import 'package:awan/features/prayer_engine/data/datasources/iqamah_prayer_times_datasource.dart';\n"
    "import 'package:shared_preferences/shared_preferences.dart';",
    "Iqamah repository import",
)
repository = replace_once(
    repository,
    "    required NetworkInfo network,\n    required NotificationService notifications,",
    "    required NetworkInfo network,\n"
    "    IqamahPrayerTimesDatasource? authorityTimes,\n"
    "    required NotificationService notifications,",
    "inject optional authority datasource",
)
repository = replace_once(
    repository,
    "        _network = network,\n        _notifications = notifications,",
    "        _network = network,\n"
    "        _authorityTimes = authorityTimes,\n"
    "        _notifications = notifications,",
    "initialize authority datasource",
)
repository = replace_once(
    repository,
    "  final NetworkInfo _network;\n  final NotificationService _notifications;",
    "  final NetworkInfo _network;\n"
    "  final IqamahPrayerTimesDatasource? _authorityTimes;\n"
    "  final Map<String, DateTime> _authorityAttemptedAt = <String, DateTime>{};\n"
    "  final Map<String, DateTime> _authorityFetchedAt = <String, DateTime>{};\n"
    "  final NotificationService _notifications;",
    "authority datasource state",
)
repository = replace_once(
    repository,
    "      adjustments: s.adjustments,\n    );\n  }\n\n  @override\n  Future<DayPrayerTimes> day",
    "      adjustments: s.adjustments,\n"
    "      sourceKey: s.prayerTimesSource == 'authority' ? 'iqamah-authority' : 'calculated',\n"
    "    );\n  }\n\n"
    "  /// Fetch the annual authority file once and retain it locally. Iqamah\n"
    "  /// asks clients to cache year files rather than re-requesting each launch.\n"
    "  Future<void> _ensureAuthorityYear(DateTime date) async {\n"
    "    final AppSettings settings = _settings();\n"
    "    final IqamahPrayerTimesDatasource? source = _authorityTimes;\n"
    "    if (settings.prayerTimesSource != 'authority' || source == null) return;\n"
    "    final String key = '" + INTERP + "date.year}|" + INTERP + "spec.latitude.toStringAsFixed(3)}|" + INTERP + "spec.longitude.toStringAsFixed(3)}';\n"
    "    final DateTime now = DateTime.now();\n"
    "    final String successKey = 'iqamah.authority.year.success.' + key;\n"
    "    final String attemptKey = 'iqamah.authority.year.attempt.' + key;\n"
    "    final SharedPreferences prefs = await SharedPreferences.getInstance();\n"
    "    final DateTime? success = _authorityFetchedAt[key];\n"
    "    if (success != null || prefs.getInt(successKey) != null) return;\n"
    "    final int? attemptedMs = prefs.getInt(attemptKey);\n"
    "    if (attemptedMs != null && now.difference(DateTime.fromMillisecondsSinceEpoch(attemptedMs)) < const Duration(hours: 6)) return;\n"
    "    if (!await _network.isConnected) return;\n"
    "    await prefs.setInt(attemptKey, now.millisecondsSinceEpoch);\n"
    "    _authorityAttemptedAt[key] = now;\n"
    "    try {\n"
    "      final Map<String, DayPrayerTimes> days = await source.fetchYear(\n"
    "        year: date.year,\n"
    "        spec: spec,\n"
    "        language: settings.localeCode,\n"
    "      ).timeout(const Duration(seconds: 8));\n"
    "      if (days.isNotEmpty) {\n"
    "        await _local.storeAll(days.values);\n"
    "        _authorityFetchedAt[key] = DateTime.now();\n"
    "        await prefs.setInt(successKey, DateTime.now().millisecondsSinceEpoch);\n"
    "      }\n"
    "    } catch (error) {\n"
    "      if (kDebugMode) debugPrint('Iqamah annual file failed; using cached/offline times: $error');\n"
    "    }\n"
    "  }\n\n"
    "  @override\n"
    "  Future<DayPrayerTimes> day",
    "authority month loader",
)
repository = replace_once(
    repository,
    "    final PrayerCalcSpec current = spec;\n"
    "    final DateTime day = DateTime(date.year, date.month, date.day);\n\n"
    "    if (!forceRecompute) {",
    "    final PrayerCalcSpec current = spec;\n"
    "    final DateTime day = DateTime(date.year, date.month, date.day);\n"
    "    await _ensureAuthorityYear(day);\n\n"
    "    if (!forceRecompute) {",
    "load authority month before day cache",
)
repository = replace_once(
    repository,
    "    final PrayerCalcSpec current = spec;\n"
    "    final Map<String, DayPrayerTimes> cached =",
    "    final PrayerCalcSpec current = spec;\n"
    "    await _ensureAuthorityYear(DateTime(year, month, 1));\n"
    "    final Map<String, DayPrayerTimes> cached =",
    "load authority month before month cache",
)
repository = replace_once(
    repository,
    "    final AppSettings s = _settings();\n"
    "    final Either<Failure, PrayerTimesEntity> outcome = await _offline(",
    "    final AppSettings s = _settings();\n"
    "    if (s.prayerTimesSource == 'authority' &&\n"
    "        (lat - s.latitude).abs() < 0.00001 &&\n"
    "        (lng - s.longitude).abs() < 0.00001) {\n"
    "      final DayPrayerTimes officialOrFallback = await day(date);\n"
    "      return right<Failure, PrayerTimesEntity>(\n"
    "        PrayerTimesEntity.fromDay(officialOrFallback),\n"
    "      );\n"
    "    }\n"
    "    final Either<Failure, PrayerTimesEntity> outcome = await _offline(",
    "route dashboard daily results through authority times",
)
repository = replace_once(
    repository,
    "    final List<DayPrayerTimes> computed = <DayPrayerTimes>[];\n"
    "    final int armed = await planner(",
    "    final Map<String, DayPrayerTimes> dayOverrides = <String, DayPrayerTimes>{};\n"
    "    if (s.prayerTimesSource == 'authority') {\n"
    "      final DateTime today = DateTime.now();\n"
    "      for (int offset = 0; offset < days; offset++) {\n"
    "        final DateTime date = DateTime(today.year, today.month, today.day + offset);\n"
    "        await _ensureAuthorityYear(date);\n"
    "        final DayPrayerTimes? official = await _local.cached(date, spec);\n"
    "        if (official != null) dayOverrides[DayPrayerTimes.dayKey(date)] = official;\n"
    "      }\n"
    "    }\n\n"
    "    final List<DayPrayerTimes> computed = <DayPrayerTimes>[];\n"
    "    final int armed = await planner(",
    "prepare official days for monthly adhan plan",
)
repository = replace_once(
    repository,
    "      shiftMinutes: resolveDstMinutes(s.dstMode),\n"
    "      onDay: computed.add,",
    "      shiftMinutes: resolveDstMinutes(s.dstMode),\n"
    "      dayOverrides: dayOverrides,\n"
    "      onDay: computed.add,",
    "pass official days to notification planner",
)
write(repository_path, repository)

# Wire the new data source into the existing Riverpod composition root.
providers_path = "lib/features/prayer_engine/presentation/providers/prayer_providers.dart"
providers = read(providers_path)
providers = replace_once(
    providers,
    "import 'package:awan/features/prayer_engine/data/datasources/aladhan_remote_datasource.dart';",
    "import 'package:awan/features/prayer_engine/data/datasources/aladhan_remote_datasource.dart';\n"
    "import 'package:awan/features/prayer_engine/data/datasources/iqamah_prayer_times_datasource.dart';",
    "Iqamah provider import",
)
providers = replace_once(
    providers,
    "final Provider<NetworkInfo> networkInfoProvider = Provider<NetworkInfo>(",
    "final Provider<IqamahPrayerTimesDatasource> iqamahPrayerTimesDatasourceProvider =\n"
    "    Provider<IqamahPrayerTimesDatasource>(\n"
    "  (Ref ref) => IqamahPrayerTimesDatasource(ref.watch(apiClientProvider)),\n"
    ");\n\n"
    "final Provider<NetworkInfo> networkInfoProvider = Provider<NetworkInfo>(",
    "Iqamah provider",
)
providers = replace_once(
    providers,
    "    network: ref.watch(networkInfoProvider),\n"
    "    notifications: ref.watch(notificationServiceProvider),",
    "    network: ref.watch(networkInfoProvider),\n"
    "    authorityTimes: ref.watch(iqamahPrayerTimesDatasourceProvider),\n"
    "    notifications: ref.watch(notificationServiceProvider),",
    "inject Iqamah into prayer repository",
)
write(providers_path, providers)

# The notification planner receives the exact same day map displayed by the UI.
planner_path = "lib/features/prayer_engine/domain/usecases/schedule_monthly_prayers.dart"
planner = read(planner_path)
planner = replace_once(
    planner,
    "    int shiftMinutes = 0,\n"
    "    void Function(DayPrayerTimes day)? onDay,",
    "    int shiftMinutes = 0,\n"
    "    Map<String, DayPrayerTimes> dayOverrides = const <String, DayPrayerTimes>{},\n"
    "    void Function(DayPrayerTimes day)? onDay,",
    "official day override argument",
)
planner = replace_once(
    planner,
    "      final DayPrayerTimes day = engine.forDate(date: date, spec: spec);",
    "      final DayPrayerTimes day =\n"
    "          dayOverrides[DayPrayerTimes.dayKey(date)] ??\n"
    "          engine.forDate(date: date, spec: spec);",
    "use the displayed official day in adhan schedule",
)
write(planner_path, planner)

# Keep the authority/local source selector and place the required Iqamah credit quietly in Settings.
settings_path = "lib/features/settings/presentation/screens/settings_screen.dart"
settings_screen = read(settings_path)
if "package:url_launcher/url_launcher.dart" not in settings_screen:
    settings_screen = replace_once(
        settings_screen,
        "import 'package:flutter_riverpod/flutter_riverpod.dart';",
        "import 'package:flutter_riverpod/flutter_riverpod.dart';\n"
        "import 'package:url_launcher/url_launcher.dart';",
        "settings source attribution link import",
    )
settings_screen = replace_once(
    settings_screen,
    """            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_outlined),""",
    """            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.public_outlined),
                title: Text(ui.isArabic ? 'مصدر مواقيت الصلاة' : 'Prayer time source'),
                subtitle: Text(
                  settings.prayerTimesSource == 'authority'
                      ? (ui.isArabic
                          ? 'مواقيت حسب موقعك وطريقة البلد، مع حفظ آخر جدول للعمل دون إنترنت'
                          : 'Country/authority timetable for your location, cached for offline use')
                      : (ui.isArabic
                          ? 'حساب محلي يعمل دون إنترنت'
                          : 'On-device calculation, works offline'),
                ),
                trailing: DropdownButton<String>(
                  value: settings.prayerTimesSource,
                  underline: const SizedBox.shrink(),
                  items: <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'authority',
                      child: Text(ui.isArabic ? 'حسب البلد' : 'Country method'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'calculated',
                      child: Text(ui.isArabic ? 'محلي' : 'Calculated'),
                    ),
                  ],
                  onChanged: (String? source) async {
                    if (source == null || source == settings.prayerTimesSource) return;
                    await ref.read(settingsControllerProvider.notifier).mutate(
                      (AppSettings current) => current.copyWith(prayerTimesSource: source),
                    );
                    if (context.mounted) await _reschedule(context, ref);
                  },
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_outlined),""",
    "retain the authority/local prayer source selector without an external link",
)
if "Prayer times by Iqamah" not in settings_screen:
    settings_screen = replace_once(
        settings_screen,
        """              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_outlined),""",
        """              ),
              if (settings.prayerTimesSource == 'authority')
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 16, top: 2),
                    child: TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.outline,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                        minimumSize: const Size(0, 24),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => launchUrl(
                        Uri.parse('https://iqamah.org'),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: Text(
                        'Prayer times by Iqamah',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 10),
                      ),
                    ),
                  ),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_outlined),""",
        "put quiet Iqamah source attribution inside Settings",
    )
if "Prayer times by Iqamah" not in settings_screen or "https://iqamah.org" not in settings_screen:
    raise SystemExit("Required Settings attribution link is missing")
write(settings_path, settings_screen)

dashboard_path = "lib/features/prayer_engine/presentation/screens/dashboard_screen.dart"
dashboard = read(dashboard_path)
if "package:url_launcher/url_launcher.dart" not in dashboard:
    dashboard = replace_once(
        dashboard,
        "import 'package:flutter_riverpod/flutter_riverpod.dart';",
        "import 'package:flutter_riverpod/flutter_riverpod.dart';\n"
        "import 'package:url_launcher/url_launcher.dart';",
        "compact dashboard source attribution import",
    )
if "    final AppUiSettings ui = ref.watch(appSettingsProvider);\n    final AppSettings settings = ref.watch(settingsProvider);\n    final AsyncValue<PrayerTimesEntity> today =" not in dashboard:
    dashboard = replace_once(
        dashboard,
        "    final AppUiSettings ui = ref.watch(appSettingsProvider);\n"
        "    final AsyncValue<PrayerTimesEntity> today =",
        "    final AppUiSettings ui = ref.watch(appSettingsProvider);\n"
        "    final AppSettings settings = ref.watch(settingsProvider);\n"
        "    final AsyncValue<PrayerTimesEntity> today =",
        "read prayer source in the outer dashboard build method",
    )
# Replace any older prominent Iqamah badge with a compact, quiet credit.
if "Prayer times by Iqamah" in dashboard:
    old_credit = """          Expanded(child: body),
          if (settings.prayerTimesSource == 'authority')
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 16, end: 16, bottom: 2),
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.outline,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                    minimumSize: const Size(0, 24),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => launchUrl(Uri.parse('https://iqamah.org')),
                  child: Text(
                    'Prayer times by Iqamah',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 10),
                  ),
                ),
              ),
            ),"""
    if old_credit in dashboard:
        dashboard = dashboard.replace(old_credit, "          Expanded(child: body),", 1)
if "Prayer times by Iqamah" not in dashboard:
    dashboard = replace_once(
        dashboard,
        """      body: Column(
        children: <Widget>[
          const SilentNowBanner(),
          Expanded(child: body),
        ],
      ),""",
        """      body: Column(
        children: <Widget>[
          const SilentNowBanner(),
          Expanded(child: body),
          if (settings.prayerTimesSource == 'authority')
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 16, end: 16, bottom: 1),
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.58),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                    minimumSize: const Size(0, 18),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => launchUrl(
                    Uri.parse('https://iqamah.org'),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: Text(
                    'Prayer times by Iqamah',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 9),
                  ),
                ),
              ),
            ),
        ],
      ),""",
        "show the required Iqamah credit as a tiny dashboard footnote",
    )
if "Prayer times by Iqamah" not in dashboard or "https://iqamah.org" not in dashboard:
    raise SystemExit("Required dashboard Iqamah source credit is missing")
if "Icons.public_outlined" in dashboard:
    raise SystemExit("Prominent Iqamah globe button must not remain")
if "Prayer times by Iqamah" not in settings_screen or "https://iqamah.org" not in settings_screen:
    raise SystemExit("Required Settings attribution link is missing")
write(dashboard_path, dashboard)

about_path = "lib/features/settings/presentation/screens/about_screen.dart"
about = read(about_path)
about = replace_once(
    about,
    """          const SizedBox(height: 16),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.support_agent_outlined),""",
    """          const SizedBox(height: 28),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.support_agent_outlined),""",
    "separate About developer and support cards",
)
write(about_path, about)

if "Prayer times by Iqamah" not in settings_screen or "https://iqamah.org" not in settings_screen:
    raise SystemExit("Required Settings source attribution link is missing")
if "Prayer times by Iqamah" in dashboard or "https://iqamah.org" in dashboard:
    raise SystemExit("Iqamah source link must not appear on the dashboard")
if "Icons.public_outlined" in dashboard:
    raise SystemExit("Prominent Iqamah globe icon must not remain")
if "const SizedBox(height: 28)" not in about or "https://t.me/mouhamed_ma" not in about:
    raise SystemExit("About screen spacing/support contact verification failed")

print("Iqamah source retained; compact linked attribution moved to Settings; About cards separated.")

