#!/usr/bin/env python3
"""Apply worldwide city search and prayer-time safeguards to the assembled app."""
from __future__ import annotations
import re
import sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")

def read(path: str) -> str:
    file = ROOT / path
    if not file.is_file():
        raise SystemExit(f"Required source file is missing: {file}")
    return file.read_text(encoding="utf-8")

def write(path: str, content: str) -> None:
    file = ROOT / path
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(content, encoding="utf-8")

def replace_once(source: str, old: str, new: str, label: str) -> str:
    if new in source:
        return source
    # Preserve hand-reviewed selectors already present in the checked-in app.
    if label == "prayer calculation controls" and "_pickPrayerMethod(BuildContext context" in source:
        return source
    if label == "prayer setting labels" and "String _prayerMethodLabel(" in source:
        return source
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"{label}: expected one source anchor, found {count}")
    return source.replace(old, new, 1)

# Unknown methods/countries must not silently inherit Egyptian parameters.
path = "lib/features/prayer_engine/domain/entities/prayer_entities.dart"
source = read(path)
source = replace_once(
    source,
    "        orElse: () => PrayerMethod.egyptian,",
    "        orElse: () => PrayerMethod.muslimWorldLeague,",
    "unknown PrayerMethod fallback",
)
write(path, source)

# Retain national methods where supported and use a disclosed general method elsewhere.
path = "lib/core/providers/core_providers.dart"
source = read(path)
start = source.find("String? calculationMethodForCountryCode(")
if start < 0:
    raise SystemExit("Country calculation resolver was not found.")
end = source.find("\n}\n", start)
if end < 0:
    raise SystemExit("Country calculation resolver end was not found.")
resolver = source[start:end]
if "default:\\n      return null;" in resolver:
    resolver = replace_once(
        resolver,
        "    case 'gb':\\n      return 'moonsightingCommittee';\\n    default:\\n      return null;",
        "    case 'gb':\\n      return 'moonsightingCommittee';\\n"
        "    case 'no':\\n    case 'br':\\n    case 'au':\\n    case 'za':\\n"
        "      return 'muslimWorldLeague';\\n    default:\\n      return 'muslimWorldLeague';",
        "worldwide country calculation fallback",
    )
elif "_ => 'muslimWorldLeague'" not in resolver:
    raise SystemExit("The country calculation resolver lacks an explicit worldwide fallback.")
source = source[:start] + resolver + source[end:]
write(path, source)

# Add online worldwide city lookup. Existing local city presets remain available offline.
path = "lib/core/services/location/location_service.dart"
source = read(path)
method = r'''
  /// Search for a city anywhere in the world. Coordinates are persisted locally
  /// when selected, so the chosen place remains usable offline.
  Future<List<AppLocation>> searchCities(String query) async {
    final String value = query.trim();
    if (value.length < 2) return const <AppLocation>[];
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: <String, dynamic>{
          'q': value,
          'format': 'jsonv2',
          'addressdetails': 1,
          'limit': 8,
          'accept-language': 'ar,en',
        },
      );
      final Object? payload = response.data;
      if (payload is! List) return const <AppLocation>[];
      final List<AppLocation> results = <AppLocation>[];
      for (final Object? raw in payload) {
        if (raw is! Map) continue;
        final double? latitude =
            double.tryParse(raw['lat']?.toString() ?? '');
        final double? longitude =
            double.tryParse(raw['lon']?.toString() ?? '');
        if (latitude == null ||
            longitude == null ||
            !latitude.isFinite ||
            !longitude.isFinite ||
            latitude < -90 ||
            latitude > 90 ||
            longitude < -180 ||
            longitude > 180) {
          continue;
        }
        final Object? addressValue = raw['address'];
        final Map? address = addressValue is Map ? addressValue : null;
        String? firstText(List<String> keys) {
          for (final String key in keys) {
            final Object? value = address?[key];
            if (value is String && value.trim().isNotEmpty) return value.trim();
          }
          return null;
        }
        final String? city = firstText(<String>[
          'city', 'town', 'municipality', 'village', 'hamlet', 'county', 'state',
        ]) ?? (raw['name'] is String ? (raw['name'] as String).trim() : null);
        final Object? rawCode = address?['country_code'];
        final String? countryCode =
            rawCode is String && rawCode.trim().isNotEmpty
                ? rawCode.trim().toLowerCase()
                : null;
        results.add(AppLocation(
          latitude: latitude,
          longitude: longitude,
          cityAr: city,
          cityEn: city,
          countryCode: countryCode,
        ));
      }
      return results;
    } catch (_) {
      // Search is optional; selected coordinates are stored locally.
      return const <AppLocation>[];
    }
  }

'''
if "Future<List<AppLocation>> searchCities(" not in source:
    source = replace_once(
        source,
        "  /// Request → fix → best-effort city naming. Never throws.\n",
        method + "  /// Request → fix → best-effort city naming. Never throws.\n",
        "worldwide city search",
    )
write(path, source)

# Extend the existing picker to include worldwide results without deleting presets.
path = "lib/features/settings/presentation/screens/settings_screen.dart"
source = read(path)
if "import 'package:awan/core/services/location/location_service.dart';" not in source:
    source = replace_once(
        source,
        "import 'package:awan/core/services/location/app_location.dart';\n",
        "import 'package:awan/core/services/location/app_location.dart';\n"
        "import 'package:awan/core/services/location/location_service.dart';\n",
        "location service import",
    )
source = replace_once(
    source,
    "import 'package:awan/features/prayer_engine/domain/repositories/prayer_repository.dart';\n",
    "import 'package:awan/features/prayer_engine/domain/repositories/prayer_repository.dart';\n"
    "import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';\n",
    "prayer calculation enum import",
)
old_picker = """    final CityPreset? preset = await showModalBottomSheet<CityPreset>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => _CityPicker(l10n: l10n),
    );
    if (preset == null) return;
    await ref.read(locationActionProvider.notifier).chooseCity(
          AppLocation(
            latitude: preset.latitude,
            longitude: preset.longitude,
            cityAr: preset.nameAr,
            cityEn: preset.nameEn,
            timeZoneId: preset.timeZoneId,
          ),
          method: preset.method,
        );
    await _reschedule(context, ref);
"""
new_picker = """    final Object? selected = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => _CityPicker(
        l10n: l10n,
        locationService: ref.read(locationServiceProvider),
      ),
    );
    if (selected == null) return;
    if (selected is CityPreset) {
      await ref.read(locationActionProvider.notifier).chooseCity(
            selected.toLocation(),
            method: selected.method,
          );
    } else if (selected is AppLocation) {
      // A searched location must use its own civil timezone. Never substitute
      // the phone timezone for a city in another country.
      final String? zone = selected.timeZoneId ??
          await ref.read(locationServiceProvider).timeZoneForCoordinates(
                selected.latitude,
                selected.longitude,
              );
      if (zone == null || zone.isEmpty) {
        if (context.mounted) _toast(context, l10n.locationUnavailable);
        return;
      }
      await ref.read(locationActionProvider.notifier).chooseCity(
            selected.copyWith(timeZoneId: zone),
            method: calculationMethodForCountryCode(selected.countryCode) ??
                'muslimWorldLeague',
          );
    } else {
      return;
    }
    if (!context.mounted) return;
    await _reschedule(context, ref);
"""
if "selected is AppLocation" not in source:
    source = replace_once(source, old_picker, new_picker, "global city selection")

# Preserve a hand-reviewed, debounced city picker if the app already has one.
if "Nominatim's public service is rate-limited." not in source:
    begin = source.find("class _CityPicker extends StatefulWidget")
    finish = source.find('/// Kept for the step that adds a "reset everything" action;', begin)
    if begin < 0 or finish < 0:
        raise SystemExit("City picker boundaries not found.")
    picker = r'''class _CityPicker extends StatefulWidget {
  const _CityPicker({
    required this.l10n,
    required this.locationService,
  });

  final AppLocalizations l10n;
  final LocationService locationService;

  @override
  State<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends State<_CityPicker> {
  String _query = '';
  bool _searching = false;
  int _searchSerial = 0;
  List<AppLocation> _globalMatches = const <AppLocation>[];

  Future<void> _searchGlobal() async {
    final String query = _query.trim();
    if (query.length < 2) return;
    final int serial = ++_searchSerial;
    setState(() => _searching = true);
    final List<AppLocation> result =
        await widget.locationService.searchCities(query);
    if (!mounted || serial != _searchSerial) return;
    setState(() {
      _globalMatches = result;
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final String q = _query.trim();
    final List<CityPreset> matches = q.isEmpty
        ? kCityPresets
        : kCityPresets
            .where((CityPreset c) =>
                c.nameAr.contains(q) ||
                c.nameEn.toLowerCase().contains(q.toLowerCase()) ||
                c.countryAr.contains(q) ||
                c.countryEn.toLowerCase().contains(q.toLowerCase()))
            .toList();
    final bool arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: (String value) => setState(() {
                _query = value;
                _searchSerial++;
                _globalMatches = const <AppLocation>[];
              }),
              onSubmitted: (_) => _searchGlobal(),
              decoration: InputDecoration(
                hintText: widget.l10n.searchHint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: arabic ? 'بحث في جميع المدن' : 'Search all cities',
                  onPressed: _searchGlobal,
                  icon: const Icon(Icons.public),
                ),
              ),
            ),
          ),
          if (_searching) const LinearProgressIndicator(minHeight: 2),
          const Divider(height: 1),
          Expanded(
            child: matches.isEmpty && _globalMatches.isEmpty && !_searching
                ? Center(
                    child: Text(arabic
                        ? 'لا توجد نتائج محلية. اضغط رمز الكرة الأرضية للبحث عبر الإنترنت.'
                        : 'No offline matches. Tap the globe to search online.'),
                  )
                : ListView.builder(
                    itemCount: matches.length + _globalMatches.length,
                    itemBuilder: (BuildContext context, int index) {
                      if (index < matches.length) {
                        final CityPreset city = matches[index];
                        return ListTile(
                          leading: const Icon(Icons.location_city_outlined),
                          title: Text(city.nameAr),
                          subtitle: Text(city.nameEn + ' · ' + city.countryAr),
                          onTap: () => Navigator.of(context).pop(city),
                        );
                      }
                      final AppLocation place =
                          _globalMatches[index - matches.length];
                      final String coords =
                          place.latitude.toStringAsFixed(4) + ', ' +
                          place.longitude.toStringAsFixed(4);
                      final String code = place.countryCode == null
                          ? ''
                          : ' · ' + place.countryCode!.toUpperCase();
                      return ListTile(
                        leading: const Icon(Icons.public_outlined),
                        title: Text(place.labelFor(
                          Localizations.localeOf(context).languageCode,
                        )),
                        subtitle: Text(coords + code),
                        onTap: () => Navigator.of(context).pop(place),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

'''
    source = source[:begin] + picker + source[finish:]

# Add calculation-method, Asr-school and high-latitude selectors.
source = replace_once(
    source,
    """                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PrayerTimeAdjustmentsScreen(),
                  ),
                ),
              ),
            ],
""",
    """                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PrayerTimeAdjustmentsScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.public_outlined),
                title: Text(ui.isArabic ? 'طريقة حساب الصلاة' : 'Calculation method'),
                subtitle: Text(_prayerMethodLabel(
                  PrayerMethod.fromKey(settings.calcMethod), ui.isArabic,
                )),
                trailing: DropdownButton<String>(
                  value: PrayerMethod.fromKey(settings.calcMethod).key,
                  underline: const SizedBox.shrink(),
                  items: <DropdownMenuItem<String>>[
                    for (final PrayerMethod method in PrayerMethod.values)
                      DropdownMenuItem<String>(
                        value: method.key,
                        child: Text(_prayerMethodLabel(method, ui.isArabic)),
                      ),
                  ],
                  onChanged: (String? value) async {
                    if (value == null || value == settings.calcMethod) return;
                    await ref.read(settingsControllerProvider.notifier)
                        .setCalculationMethod(value);
                    ref.invalidate(monthPrayerTimesProvider);
                    if (context.mounted) await _reschedule(context, ref);
                  },
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.access_time),
                title: Text(ui.isArabic ? 'مذهب حساب العصر' : 'Asr madhab'),
                subtitle: Text(_madhabLabel(settings.madhab, ui.isArabic)),
                trailing: DropdownButton<String>(
                  value: settings.madhab == 'hanafi' ? 'hanafi' : 'shafi',
                  underline: const SizedBox.shrink(),
                  items: <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'shafi',
                      child: Text(ui.isArabic ? 'الشافعي' : 'Shafi'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'hanafi',
                      child: Text(ui.isArabic ? 'الحنفي' : 'Hanafi'),
                    ),
                  ],
                  onChanged: (String? value) async {
                    if (value == null || value == settings.madhab) return;
                    await ref.read(settingsControllerProvider.notifier)
                        .setMadhab(value);
                    ref.invalidate(monthPrayerTimesProvider);
                    if (context.mounted) await _reschedule(context, ref);
                  },
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.nights_stay),
                title: Text(ui.isArabic ? 'قاعدة العروض العليا' : 'High-latitude rule'),
                subtitle: Text(_highLatitudeLabel(settings.highLatitudeRule, ui.isArabic)),
                trailing: DropdownButton<String>(
                  value: HighLatitude.values.any(
                    (HighLatitude item) => item.key == settings.highLatitudeRule)
                      ? settings.highLatitudeRule
                      : HighLatitude.middleOfTheNight.key,
                  underline: const SizedBox.shrink(),
                  items: <DropdownMenuItem<String>>[
                    for (final HighLatitude rule in HighLatitude.values)
                      DropdownMenuItem<String>(
                        value: rule.key,
                        child: Text(_highLatitudeLabel(rule.key, ui.isArabic)),
                      ),
                  ],
                  onChanged: (String? value) async {
                    if (value == null || value == settings.highLatitudeRule) return;
                    await ref.read(settingsControllerProvider.notifier)
                        .setHighLatitudeRule(value);
                    ref.invalidate(monthPrayerTimesProvider);
                    if (context.mounted) await _reschedule(context, ref);
                  },
                ),
              ),
            ],
""",
    "prayer calculation controls",
)

helpers = r'''
String _prayerMethodLabel(PrayerMethod method, bool arabic) {
  if (arabic) {
    return switch (method) {
      PrayerMethod.muslimWorldLeague => 'رابطة العالم الإسلامي',
      PrayerMethod.egyptian => 'الهيئة المصرية للمساحة',
      PrayerMethod.ummAlQura => 'أم القرى',
      PrayerMethod.karachi => 'جامعة العلوم الإسلامية - كراتشي',
      PrayerMethod.northAmerica => 'أمريكا الشمالية',
      PrayerMethod.kuwait => 'الكويت',
      PrayerMethod.qatar => 'قطر',
      PrayerMethod.dubai => 'دبي',
      PrayerMethod.turkiye => 'ديانت - تركيا',
      PrayerMethod.singapore => 'سنغافورة',
      PrayerMethod.tehran => 'طهران',
      PrayerMethod.jordan => 'الأردن',
      PrayerMethod.tunisia => 'تونس',
      PrayerMethod.algerian => 'الجزائر',
      PrayerMethod.morocco => 'المغرب',
      PrayerMethod.france => 'فرنسا',
      PrayerMethod.indonesian => 'إندونيسيا',
      PrayerMethod.moonsightingCommittee => 'لجنة رؤية الهلال',
      PrayerMethod.gulfRegion => 'منطقة الخليج',
      PrayerMethod.other => 'طريقة أخرى',
    };
  }
  return switch (method) {
    PrayerMethod.muslimWorldLeague => 'Muslim World League',
    PrayerMethod.egyptian => 'Egyptian Survey Authority',
    PrayerMethod.ummAlQura => 'Umm al-Qura',
    PrayerMethod.karachi => 'University of Islamic Sciences, Karachi',
    PrayerMethod.northAmerica => 'North America (ISNA)',
    PrayerMethod.kuwait => 'Kuwait',
    PrayerMethod.qatar => 'Qatar',
    PrayerMethod.dubai => 'Dubai',
    PrayerMethod.turkiye => 'Diyanet (Türkiye)',
    PrayerMethod.singapore => 'Singapore',
    PrayerMethod.tehran => 'Tehran',
    PrayerMethod.jordan => 'Jordan',
    PrayerMethod.tunisia => 'Tunisia',
    PrayerMethod.algerian => 'Algeria',
    PrayerMethod.morocco => 'Morocco',
    PrayerMethod.france => 'France',
    PrayerMethod.indonesian => 'Indonesia',
    PrayerMethod.moonsightingCommittee => 'Moonsighting Committee',
    PrayerMethod.gulfRegion => 'Gulf Region',
    PrayerMethod.other => 'Other',
  };
}

String _madhabLabel(String value, bool arabic) =>
    value == 'hanafi'
        ? (arabic ? 'الحنفي' : 'Hanafi')
        : (arabic ? 'الشافعي' : 'Shafi');

String _highLatitudeLabel(String value, bool arabic) => switch (value) {
      'seventhOfTheNight' => arabic ? 'سبع الليل' : 'Seventh of the night',
      'twilightAngle' => arabic ? 'زاوية الشفق' : 'Twilight angle',
      _ => arabic ? 'منتصف الليل' : 'Middle of the night',
    };

'''
source = replace_once(
    source,
    "class _Section extends StatelessWidget {",
    helpers + "class _Section extends StatelessWidget {",
    "prayer setting labels",
)
write(path, source)

# Do not display the default Cairo calculation before the location is resolved.
path = "lib/features/prayer_engine/presentation/screens/dashboard_screen.dart"
source = read(path)
source = replace_once(
    source,
    "import 'package:awan/features/settings/presentation/widgets/quick_settings_actions.dart';\n",
    "import 'package:awan/features/settings/presentation/widgets/quick_settings_actions.dart';\n"
    "import 'package:awan/features/settings/presentation/screens/settings_screen.dart';\n",
    "settings route import",
)
source = replace_once(
    source,
    """    final AppUiSettings ui = ref.watch(appSettingsProvider);
    final AsyncValue<PrayerTimesEntity> today =
        ref.watch(prayerControllerProvider);

    final Widget body = today.when(
""",
    """    final AppUiSettings ui = ref.watch(appSettingsProvider);
    final AppSettings settings = ref.watch(settingsProvider);
    final AsyncValue<PrayerTimesEntity> today =
        ref.watch(prayerControllerProvider);

    final Widget body = settings.locationIsDefault
        ? _LocationRequired(isArabic: ui.isArabic)
        : today.when(
""",
    "dashboard location guard",
)
notice = r'''
class _LocationRequired extends StatelessWidget {
  const _LocationRequired({required this.isArabic});

  final bool isArabic;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.location_off_outlined, size: 46),
              const SizedBox(height: 12),
              Text(
                isArabic ? 'حدّد موقعك أولاً' : 'Set your location first',
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                isArabic
                    ? 'لم يتم تأكيد موقع الجهاز بعد. لن نعرض مواقيت مدينة افتراضية أو نُجدول الأذان عليها.'
                    : 'The device location has not been confirmed. The app will not show another city’s times or schedule adhan for it.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                ),
                icon: const Icon(Icons.my_location),
                label: Text(
                  isArabic
                      ? 'تحديد الموقع أو اختيار مدينة'
                      : 'Detect or choose a city',
                ),
              ),
            ],
          ),
        ),
      );
}

'''
source = replace_once(
    source,
    "/// Task 2 — hero, timeline, shortcuts.\n",
    notice + "/// Task 2 — hero, timeline, shortcuts.\n",
    "location-required dashboard state",
)
write(path, source)

# Cancel native alarm/lock-screen schedule while the automatic Cairo default is unresolved.
path = "lib/features/prayer_engine/data/repositories/prayer_repository_impl.dart"
source = read(path)
match = re.search(
    r"Future<int>\s+scheduleNotifications\s*\(\s*\{.*?\}\s*\)\s*async\s*\{",
    source, re.S,
)
if not match:
    raise SystemExit("scheduleNotifications method not found.")
guard = """
    final AppSettings scheduleSettings = _settings();
    if (scheduleSettings.locationIsDefault) {
      await cancelAll();
      return 0;
    }
"""
if guard.strip() not in source:
    source = source[:match.end()] + guard + source[match.end():]
match = re.search(
    r"Future<void>\s+refreshLockScreenCard\s*\(\s*\)\s*async\s*\{",
    source,
)
if match:
    guard = """
    if (_settings().locationIsDefault) {
      await _notifications.cancelNextPrayerCard();
      return;
    }
"""
    if guard.strip() not in source:
        source = source[:match.end()] + guard + source[match.end():]
write(path, source)

# Expose the already implemented Android battery-optimisation bridge.
path = "lib/core/services/notification_service.dart"
source = read(path)
if "package:flutter/services.dart" not in source:
    source = replace_once(
        source,
        "import 'package:flutter/foundation.dart';\n",
        "import 'package:flutter/foundation.dart';\n"
        "import 'package:flutter/services.dart';\n",
        "services import",
    )
source = replace_once(
    source,
    "class NotificationService {\n",
    "class NotificationService {\n"
    "  static const MethodChannel _prayerFocusAccess =\n"
    "      MethodChannel('muslim/prayer_focus');\n",
    "battery channel declaration",
)
methods = r'''
  /// Whether Android currently exempts the app from Doze battery restrictions.
  Future<bool> isBatteryOptimizationExempt() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _prayerFocusAccess.invokeMethod<bool>(
            'batteryOptimizationExempt',
          ) ??
          false;
    } catch (error) {
      _lastError = 'battery_optimisation_status';
      return false;
    }
  }

  /// Opens Android's native battery allow-list page; the user chooses the exemption.
  Future<bool> openBatteryOptimizationSettings() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _prayerFocusAccess.invokeMethod<bool>(
            'openBatteryOptimizationSettings',
          ) ??
          false;
    } catch (error) {
      _lastError = 'battery_optimisation_settings';
      return false;
    }
  }

'''
source = replace_once(
    source,
    "  /// Creates/updates the three channels. On Android 8+ the channel — not the\n",
    methods + "  /// Creates/updates the three channels. On Android 8+ the channel — not the\n",
    "battery settings API",
)
write(path, source)

path = "lib/features/settings/presentation/screens/adhan_alerts_screen.dart"
source = read(path)
tile = """           FutureBuilder<bool>(
             future: ref.read(notificationServiceProvider)
                 .isBatteryOptimizationExempt(),
             builder: (BuildContext context, AsyncSnapshot<bool> snapshot) {
               final bool exempt = snapshot.data ?? false;
               return ListTile(
                 contentPadding: EdgeInsets.zero,
                 leading: const Icon(Icons.battery_saver_outlined),
                 title: Text(settings.isArabic
                     ? 'توفير البطارية'
                     : 'Battery optimisation'),
                 subtitle: Text(settings.isArabic
                     ? (exempt
                         ? 'التطبيق مستثنى حالياً من قيود توفير البطارية.'
                         : 'قد يؤخر النظام الأذان عند تقييد عمل التطبيق.')
                     : (exempt
                         ? 'The app is currently exempt from battery restrictions.'
                         : 'Battery restrictions may delay background alarms.')),
                 trailing: TextButton(
                   onPressed: () async {
                     final bool opened = await ref
                         .read(notificationServiceProvider)
                         .openBatteryOptimizationSettings();
                     if (!context.mounted) return;
                     ScaffoldMessenger.of(context).showSnackBar(
                       SnackBar(
                         content: Text(settings.isArabic
                             ? (opened
                                 ? 'اختر التطبيق من قائمة استثناءات البطارية.'
                                 : 'تعذّر فتح إعدادات البطارية.')
                             : (opened
                                 ? 'Choose the app in the battery allow-list.'
                                 : 'Could not open battery settings.')),
                       ),
                     );
                   },
                   child: Text(settings.isArabic ? 'إعدادات' : 'Settings'),
                 ),
               );
             },
           ),
"""
source = replace_once(
    source,
    "_AdhanTestCard(sound: settings.adhanSound),",
    tile + "           _AdhanTestCard(sound: settings.adhanSound),\n",
    "battery optimisation UI",
)
write(path, source)

# Tests for 13 target cities, unknown-country fallback, Asr madhab and high latitudes.
path = ROOT / "test/worldwide_prayer_calculation_test.dart"
test_source = r'''import 'package:flutter_test/flutter_test.dart';

import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/domain/usecases/calculate_prayer_times.dart';
import 'package:awan/core/utils/prayer_time_zone.dart';

void main() {
  final CalculatePrayerTimes engine = CalculatePrayerTimes();
  final DateTime sampleDay = DateTime(2026, 12, 29);

  const List<({
    String city,
    String countryCode,
    double latitude,
    double longitude,
    String expectedMethod,
    String timeZoneId,
  })> cities = <({
    String city,
    String countryCode,
    double latitude,
    double longitude,
    String expectedMethod,
    String timeZoneId,
  })>[
    (city: 'Makkah', countryCode: 'sa', latitude: 21.3891, longitude: 39.8579, expectedMethod: 'ummAlQura', timeZoneId: 'Asia/Riyadh'),
    (city: 'Cairo', countryCode: 'eg', latitude: 30.0444, longitude: 31.2357, expectedMethod: 'egyptian', timeZoneId: 'Africa/Cairo'),
    (city: 'Algiers', countryCode: 'dz', latitude: 36.7538, longitude: 3.0588, expectedMethod: 'algerian', timeZoneId: 'Africa/Algiers'),
    (city: 'Rabat', countryCode: 'ma', latitude: 34.0209, longitude: -6.8416, expectedMethod: 'morocco', timeZoneId: 'Africa/Casablanca'),
    (city: 'Istanbul', countryCode: 'tr', latitude: 41.0082, longitude: 28.9784, expectedMethod: 'turkiye', timeZoneId: 'Europe/Istanbul'),
    (city: 'London', countryCode: 'gb', latitude: 51.5072, longitude: -0.1276, expectedMethod: 'moonsightingCommittee', timeZoneId: 'Europe/London'),
    (city: 'Oslo', countryCode: 'no', latitude: 59.9139, longitude: 10.7522, expectedMethod: 'muslimWorldLeague', timeZoneId: 'Europe/Oslo'),
    (city: 'New York', countryCode: 'us', latitude: 40.7128, longitude: -74.0060, expectedMethod: 'northAmerica', timeZoneId: 'America/New_York'),
    (city: 'Sao Paulo', countryCode: 'br', latitude: -23.5505, longitude: -46.6333, expectedMethod: 'muslimWorldLeague', timeZoneId: 'America/Sao_Paulo'),
    (city: 'Jakarta', countryCode: 'id', latitude: -6.2088, longitude: 106.8456, expectedMethod: 'indonesian', timeZoneId: 'Asia/Jakarta'),
    (city: 'Karachi', countryCode: 'pk', latitude: 24.8607, longitude: 67.0011, expectedMethod: 'karachi', timeZoneId: 'Asia/Karachi'),
    (city: 'Sydney', countryCode: 'au', latitude: -33.8688, longitude: 151.2093, expectedMethod: 'muslimWorldLeague', timeZoneId: 'Australia/Sydney'),
    (city: 'Johannesburg', countryCode: 'za', latitude: -26.2041, longitude: 28.0473, expectedMethod: 'muslimWorldLeague', timeZoneId: 'Africa/Johannesburg'),
  ];

  for (final city in cities) {
    test('City prayer method and order are valid: ' + city.city, () {
      final String methodKey =
          calculationMethodForCountryCode(city.countryCode) ??
          'muslimWorldLeague';
      expect(methodKey, city.expectedMethod);
      final PrayerCalcSpec spec = PrayerCalcSpec(
        latitude: city.latitude,
        longitude: city.longitude,
        method: PrayerMethod.fromKey(methodKey),
        madhab: city.city == 'Karachi' ? AsrMadhab.hanafi : AsrMadhab.shafi,
        highLatitude: HighLatitude.middleOfTheNight,
        timeZoneId: city.timeZoneId,
      );
      final DayPrayerTimes day =
          engine.forDate(date: sampleDay, spec: spec);
      const List<PrayerName> order = <PrayerName>[
        PrayerName.fajr, PrayerName.sunrise, PrayerName.dhuhr,
        PrayerName.asr, PrayerName.maghrib, PrayerName.isha,
      ];
      for (int i = 0; i < order.length - 1; i++) {
        expect(
          day.timeOf(order[i]).isBefore(day.timeOf(order[i + 1])),
          isTrue,
          reason: 'prayer order invalid at index ' + i.toString(),
        );
      }
      final String formatted = order.map((PrayerName prayer) {
        final DateTime at = day.timeOf(prayer);
        return prayer.key + '=' +
            at.hour.toString().padLeft(2, '0') + ':' +
            at.minute.toString().padLeft(2, '0');
      }).join(',');
      print('PRAYER_COMPARE|' + city.city + '|' + methodKey + '|' +
          city.timeZoneId + '|' +
          (city.city == 'Karachi' ? 'hanafi' : 'shafi') + '|' + formatted);
    });
  }

  test('Unknown country never silently uses Egyptian calculation', () {
    expect(calculationMethodForCountryCode('zz'), 'muslimWorldLeague');
    expect(PrayerMethod.fromKey('unlisted-method'),
        PrayerMethod.muslimWorldLeague);
  });

  test('IANA DST rules and Morocco legal-time change are current', () {
    expect(
      PrayerTimeZone.date(2026, 1, 14, 'Africa/Casablanca').timeZoneOffset,
      const Duration(hours: 1),
    );
    expect(
      PrayerTimeZone.date(2026, 3, 21, 'Africa/Casablanca').timeZoneOffset,
      Duration.zero,
    );
    expect(
      PrayerTimeZone.date(2026, 3, 23, 'Africa/Casablanca').timeZoneOffset,
      const Duration(hours: 1),
    );
    expect(
      PrayerTimeZone.date(2026, 9, 21, 'Africa/Casablanca').timeZoneOffset,
      Duration.zero,
    );
    expect(
      PrayerTimeZone.date(2026, 12, 29, 'Africa/Casablanca').timeZoneOffset,
      Duration.zero,
    );
    expect(
      PrayerTimeZone.date(2026, 1, 15, 'Europe/London').timeZoneOffset,
      Duration.zero,
    );
    expect(
      PrayerTimeZone.date(2026, 7, 15, 'Europe/London').timeZoneOffset,
      const Duration(hours: 1),
    );
    expect(
      PrayerTimeZone.date(2026, 1, 15, 'America/New_York').timeZoneOffset,
      const Duration(hours: -5),
    );
    expect(
      PrayerTimeZone.date(2026, 7, 15, 'America/New_York').timeZoneOffset,
      const Duration(hours: -4),
    );
    expect(
      PrayerTimeZone.date(2026, 1, 15, 'Australia/Sydney').timeZoneOffset,
      const Duration(hours: 11),
    );
    expect(
      PrayerTimeZone.date(2026, 7, 15, 'Australia/Sydney').timeZoneOffset,
      const Duration(hours: 10),
    );
  });

  test('Hanafi Asr is later than Shafi Asr at Karachi', () {
    const PrayerCalcSpec shafi = PrayerCalcSpec(
      latitude: 24.8607, longitude: 67.0011,
      method: PrayerMethod.karachi, madhab: AsrMadhab.shafi,
      highLatitude: HighLatitude.middleOfTheNight,
    );
    const PrayerCalcSpec hanafi = PrayerCalcSpec(
      latitude: 24.8607, longitude: 67.0011,
      method: PrayerMethod.karachi, madhab: AsrMadhab.hanafi,
      highLatitude: HighLatitude.middleOfTheNight,
    );
    final DateTime a = engine.forDate(date: sampleDay, spec: shafi)
        .timeOf(PrayerName.asr);
    final DateTime b = engine.forDate(date: sampleDay, spec: hanafi)
        .timeOf(PrayerName.asr);
    expect(b.isAfter(a), isTrue);
  });

  test('All high-latitude rules preserve Oslo summer prayer order', () {
    for (final HighLatitude rule in HighLatitude.values) {
      final DayPrayerTimes day = engine.forDate(
        date: DateTime(2026, 6, 21),
        spec: PrayerCalcSpec(
          latitude: 59.9139, longitude: 10.7522,
          method: PrayerMethod.muslimWorldLeague,
          madhab: AsrMadhab.shafi, highLatitude: rule,
        ),
      );
      const List<PrayerName> order = <PrayerName>[
        PrayerName.fajr, PrayerName.sunrise, PrayerName.dhuhr,
        PrayerName.asr, PrayerName.maghrib, PrayerName.isha,
      ];
      for (int i = 0; i < order.length - 1; i++) {
        expect(day.timeOf(order[i]).isBefore(day.timeOf(order[i + 1])), isTrue);
      }
    }
  });
}
'''
path.parent.mkdir(parents=True, exist_ok=True)
path.write_text(test_source, encoding="utf-8")
print("Worldwide prayer reliability patch prepared.")
