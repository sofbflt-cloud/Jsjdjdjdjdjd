#!/usr/bin/env python3
"""Deterministic Rafeeqak branding and prayer-location patch for clean CI builds."""
from __future__ import annotations
import base64
import io
import json
import os
import re
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")
ICON_B64 = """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"""

def read(path: str) -> str:
    p = ROOT / path
    if not p.is_file():
        raise SystemExit(f"Required file missing: {p}")
    return p.read_text(encoding="utf-8")

def write(path: str, content: str) -> None:
    p = ROOT / path
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(content, encoding="utf-8")

def replace_once(path: str, old: str, new: str, label: str) -> None:
    content = read(path)
    count = content.count(old)
    if count != 1:
        raise SystemExit(f"{label}: expected one match in {path}, found {count}")
    write(path, content.replace(old, new, 1))

# 1) App identity. Keep package/application ID and signing configuration untouched.
replace_once(
    "pubspec.yaml",
    'description: "م | مسلم — مواقيت الصلاة والقرآن والأذكار"',
    'description: "رفيقك — مواقيت الصلاة والقرآن والأذكار"',
    "pubspec description",
)
pubspec = read("pubspec.yaml")
version_match = re.search(r"(?m)^version:\s*1\.1\.0\+(\d+)\s*$", pubspec)
if version_match is None:
    raise SystemExit("Expected CI-prepared version 1.1.0+N in pubspec.yaml")
run_number = re.sub(r"\D", "", os.environ.get("GITHUB_RUN_NUMBER", "")) or version_match.group(1)
pubspec, count = re.subn(
    r"(?m)^version:\s*1\.1\.0\+\d+\s*$",
    f"version: 1.1.1+{run_number}",
    pubspec,
    count=1,
)
if count != 1:
    raise SystemExit("Could not bump Rafeeqak build version")
write("pubspec.yaml", pubspec)
constants = read("lib/core/constants/app_constants.dart")
for pattern, value, label in (
    (r"(?m)^  static const String appNameAr = '[^']+';$", "  static const String appNameAr = 'رفيقك';", "Arabic Dart app name"),
    (r"(?m)^  static const String appNameEn = '[^']+';$", "  static const String appNameEn = 'Rafeeqak';", "English Dart app name"),
    (r"(?m)^  static const String appVersion = '[^']+';$", "  static const String appVersion = '1.1.1';", "Dart app version"),
):
    constants, count = re.subn(pattern, value, constants, count=1)
    if count != 1:
        raise SystemExit(f"Could not update {label}")
write("lib/core/constants/app_constants.dart", constants)
manifest = read("android/app/src/main/AndroidManifest.xml")
manifest = re.sub(r'android:label="[^"]+"', 'android:label="@string/app_name"', manifest, count=1)
if 'android:label="@string/app_name"' not in manifest:
    raise SystemExit("Android app label was not updated")
write("android/app/src/main/AndroidManifest.xml", manifest)
write("android/app/src/main/res/values/strings.xml", '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">Rafeeqak</string>
</resources>
''')
write("android/app/src/main/res/values-ar/strings.xml", '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">رفيقك</string>
</resources>
''')

for path, app_name, full_name, tagline in [
    ("lib/l10n/app_ar.arb", "رفيقك", "رفيقك", "رفيقك للصلاة والقرآن والذكر"),
    ("lib/l10n/app_en.arb", "Rafeeqak", "Rafeeqak", "Your companion for prayer, Qur'an and remembrance"),
]:
    data = json.loads(read(path))
    data["appName"] = app_name
    data["appFullName"] = full_name
    data["tagline"] = tagline
    write(path, json.dumps(data, ensure_ascii=False, indent=2) + "\n")

# 2) Use the supplied black-and-silver artwork with adaptive-icon safe-zone margins.
source = Image.open(io.BytesIO(base64.b64decode(ICON_B64))).convert("RGB")
mask = source.convert("L").point(lambda value: 255 if value > 24 else 0)
bounds = mask.getbbox()
if bounds is None:
    raise SystemExit("The provided launcher artwork is empty")
pad = 44
bounds = (
    max(0, bounds[0] - pad),
    max(0, bounds[1] - pad),
    min(source.width, bounds[2] + pad),
    min(source.height, bounds[3] + pad),
)
crop = source.crop(bounds).convert("RGBA")
# Knock out only the black canvas; retain the silver strokes, highlights and soft edges.
luminance = crop.convert("L")
alpha = luminance.point(lambda value: max(0, min(255, int((value - 8) * 255 / 62))))
crop.putalpha(alpha)
art = crop

def centered_art(size: int, safe: int) -> Image.Image:
    scale = min(safe / art.width, safe / art.height)
    resized = art.resize((round(art.width * scale), round(art.height * scale)), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(resized, ((size - resized.width) // 2, (size - resized.height) // 2))
    return canvas

foreground = centered_art(1024, 700)
legacy = Image.new("RGBA", (1024, 1024), (0, 0, 0, 255))
legacy.alpha_composite(foreground)
brand_icon = Image.new("RGBA", (512, 512), (0, 0, 0, 255))
small = centered_art(512, 355)
brand_icon.alpha_composite(small)
(ROOT / "img").mkdir(parents=True, exist_ok=True)
(ROOT / "assets/images").mkdir(parents=True, exist_ok=True)
legacy.save(ROOT / "img/icon_legacy.png", optimize=True)
foreground.save(ROOT / "img/adaptive_foreground.png", optimize=True)
small.save(ROOT / "img/logo_mark.png", optimize=True)
brand_icon.save(ROOT / "assets/images/rafiqak_logo.png", optimize=True)

pubspec = read("pubspec.yaml")
launcher = '''flutter_launcher_icons:
  android: true
  ios: true
  image_path: "img/icon_legacy.png"
  adaptive_icon_background: "#000000"
  adaptive_icon_foreground: "img/adaptive_foreground.png"
  remove_alpha_ios: true
  min_sdk_android: 23

'''
pubspec, n = re.subn(r"(?ms)^flutter_launcher_icons:\n.*?(?=^flutter_native_splash:)", launcher, pubspec, count=1)
if n != 1:
    raise SystemExit("Could not replace flutter_launcher_icons configuration")
splash = '''flutter_native_splash:
  color: "#000000"
  color_dark: "#000000"
  image: img/logo_mark.png
  image_dark: img/logo_mark.png
  android: true
  ios: false
  android_12:
    image: img/adaptive_foreground.png
    color: "#000000"
    color_dark: "#000000"
    icon_background_color: "#000000"
'''
pubspec, n = re.subn(r"(?ms)^flutter_native_splash:\n.*\Z", splash, pubspec, count=1)
if n != 1:
    raise SystemExit("Could not replace Flutter splash configuration")
write("pubspec.yaml", pubspec)

# 3) Accurate current location: validate fixes and recover country code for method selection.
write("lib/core/services/location/app_location.dart", '''/// A resolved geographic position used by every feature that needs one.
class AppLocation {
  const AppLocation({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.cityAr,
    this.cityEn,
    this.countryCode,
    this.fromDevice = false,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final String? cityAr;
  final String? cityEn;

  /// ISO 3166-1 alpha-2 code returned by reverse geocoding, when available.
  final String? countryCode;

  /// True when it came from the device sensor rather than manual selection.
  final bool fromDevice;

  String get label => cityAr ?? cityEn ?? _coords;

  String labelFor(String localeCode) => localeCode == 'ar'
      ? (cityAr ?? cityEn ?? _coords)
      : (cityEn ?? cityAr ?? _coords);

  String get _coords =>
      '${latitude.toStringAsFixed(3)}, ${longitude.toStringAsFixed(3)}';

  AppLocation copyWith({
    String? cityAr,
    String? cityEn,
    String? countryCode,
    double? accuracyMeters,
    bool? fromDevice,
  }) =>
      AppLocation(
        latitude: latitude,
        longitude: longitude,
        accuracyMeters: accuracyMeters ?? this.accuracyMeters,
        cityAr: cityAr ?? this.cityAr,
        cityEn: cityEn ?? this.cityEn,
        countryCode: countryCode ?? this.countryCode,
        fromDevice: fromDevice ?? this.fromDevice,
      );
}

/// Why a location request failed — the UI turns each case into a concrete
/// instruction ("enable location", "grant the permission", "pick a city").
enum LocationFailure {
  permissionDenied,
  permissionPermanentlyDenied,
  serviceDisabled,
  timeout,
  unknown,
}
''')

location_service = read("lib/core/services/location/location_service.dart")
location_service = location_service.replace(
    "'User-Agent': 'AwanApp/1.0 (prayer times & quran)'",
    "'User-Agent': 'Rafeeqak/1.1 (prayer times & quran)'",
)
location_service = location_service.replace(
'''      if (lat is! num || lng is! num) return null;
      return DeviceFix(
        latitude: lat.toDouble(),
        longitude: lng.toDouble(),
        accuracyMeters: (raw['accuracy'] as num?)?.toDouble(),
      );''',
'''      if (lat is! num || lng is! num) return null;
      final double latitude = lat.toDouble();
      final double longitude = lng.toDouble();
      final Object? rawAccuracy = raw['accuracy'];
      final double? accuracy =
          rawAccuracy is num ? rawAccuracy.toDouble() : null;
      if (!latitude.isFinite ||
          !longitude.isFinite ||
          latitude < -90 ||
          latitude > 90 ||
          longitude < -180 ||
          longitude > 180 ||
          (accuracy != null &&
              (!accuracy.isFinite || accuracy < 0 || accuracy > 10000))) {
        return null;
      }
      return DeviceFix(
        latitude: latitude,
        longitude: longitude,
        accuracyMeters: accuracy,
      );''',
)
if "final double latitude = lat.toDouble();" not in location_service:
    raise SystemExit("Could not add device-fix validation")
pattern = r"  Future<AppLocation> withCityName\(AppLocation location\) async \{.*?\n  \}\n\n  /// Request → fix"
replacement = '''  Future<AppLocation> withCityName(AppLocation location) async {
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        'https://nominatim.openstreetmap.org/reverse',
        queryParameters: <String, dynamic>{
          'format': 'jsonv2',
          'lat': location.latitude,
          'lon': location.longitude,
          'zoom': 10,
          'accept-language': 'ar,en',
        },
      );
      final Object? data = response.data;
      if (data is Map) {
        final Object? addressValue = data['address'];
        final Map? address = addressValue is Map ? addressValue : null;
        String? firstText(List<String> keys) {
          for (final String key in keys) {
            final Object? value = address?[key];
            if (value is String && value.trim().isNotEmpty) return value.trim();
          }
          return null;
        }

        final String? city = firstText(<String>[
              'city',
              'town',
              'municipality',
              'village',
              'county',
              'state',
            ]) ??
            (data['name'] is String ? (data['name'] as String).trim() : null);
        final Object? codeValue = address?['country_code'];
        final String? countryCode =
            codeValue is String && codeValue.trim().isNotEmpty
                ? codeValue.trim().toLowerCase()
                : null;
        return location.copyWith(
          cityAr: city,
          cityEn: city,
          countryCode: countryCode,
        );
      }
    } catch (_) {
      // Offline or rate-limited: coordinates are enough for prayer times.
    }
    return location;
  }

  /// Request → fix'''
location_service, n = re.subn(pattern, replacement, location_service, count=1, flags=re.S)
if n != 1:
    raise SystemExit("Could not replace reverse-geocoding flow")
write("lib/core/services/location/location_service.dart", location_service)

core = read("lib/core/providers/core_providers.dart")
anchor = "/// Drives \"detect my location\" and writes the outcome into the settings.\n"
helper = '''/// Maps a detected country to its customary calculation authority.
String? calculationMethodForCountryCode(String? countryCode) {
  switch (countryCode?.trim().toLowerCase()) {
    case 'dz':
      return 'algerian';
    case 'eg':
      return 'egyptian';
    case 'sa':
      return 'ummAlQura';
    case 'ma':
      return 'morocco';
    case 'tn':
      return 'tunisia';
    case 'tr':
      return 'turkiye';
    case 'id':
      return 'indonesian';
    case 'fr':
      return 'france';
    case 'us':
    case 'ca':
      return 'northAmerica';
    case 'pk':
    case 'in':
    case 'bd':
    case 'af':
      return 'karachi';
    case 'sg':
    case 'my':
      return 'singapore';
    case 'qa':
      return 'qatar';
    case 'kw':
      return 'kuwait';
    case 'ae':
      return 'dubai';
    case 'bh':
    case 'om':
      return 'gulfRegion';
    case 'jo':
      return 'jordan';
    case 'ir':
      return 'tehran';
    case 'gb':
      return 'moonsightingCommittee';
    default:
      return null;
  }
}

'''
if core.count(anchor) != 1:
    raise SystemExit("Location controller insertion point not found")
core = core.replace(anchor, helper + anchor, 1)
old = '''    await _settings.setLocation(
      latitude: located.latitude,
      longitude: located.longitude,
      cityAr: located.cityAr ?? '',
      cityEn: located.cityEn ?? '',
      mode: 'auto',
    );
    state = LocationUiState(busy: false, resolved: located);'''
new = '''    await _settings.setLocation(
      latitude: located.latitude,
      longitude: located.longitude,
      cityAr: located.cityAr ?? '',
      cityEn: located.cityEn ?? '',
      mode: 'auto',
    );
    final String? detectedMethod =
        calculationMethodForCountryCode(located.countryCode);
    if (detectedMethod != null) {
      await _settings.setCalculationMethod(detectedMethod);
    }
    state = LocationUiState(busy: false, resolved: located);'''
if core.count(old) != 1:
    raise SystemExit("Could not connect detected country to calculation method")
core = core.replace(old, new, 1)
write("lib/core/providers/core_providers.dart", core)

# Manual city selection should include the country code as well for completeness.
# The settings controller already persists the exact city coordinates and method.
# 4) Prayer cache identity must include every parameter that changes the result.
replace_once(
    "lib/features/prayer_engine/domain/entities/prayer_entities.dart",
    "'${latitude.toStringAsFixed(4)}|${longitude.toStringAsFixed(4)}'\n      '|${method.key}|${madhab.key}'",
    "'${latitude.toStringAsFixed(4)}|${longitude.toStringAsFixed(4)}'\n      '|${method.key}|${madhab.key}|${highLatitude.key}'",
    "high-latitude cache key",
)

# 5) Extend Algerian city presets, all using the Algerian calculation method.
cities_path = "lib/core/services/location/cities.dart"
cities = read(cities_path)
algerian_cities = '''
  // Algeria — coordinates are WGS-84 city-centre approximations; the device
  // GPS remains the preferred option for a more precise location.
  CityPreset(
      nameAr: 'قسنطينة',
      nameEn: 'Constantine',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 36.3650,
      longitude: 6.6147,
      method: 'algerian'),
  CityPreset(
      nameAr: 'وهران',
      nameEn: 'Oran',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 35.6969,
      longitude: -0.6331,
      method: 'algerian'),
  CityPreset(
      nameAr: 'عنابة',
      nameEn: 'Annaba',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 36.9000,
      longitude: 7.7667,
      method: 'algerian'),
  CityPreset(
      nameAr: 'باتنة',
      nameEn: 'Batna',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 35.5550,
      longitude: 6.1740,
      method: 'algerian'),
  CityPreset(
      nameAr: 'سطيف',
      nameEn: 'Setif',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 36.1900,
      longitude: 5.4100,
      method: 'algerian'),
  CityPreset(
      nameAr: 'بجاية',
      nameEn: 'Bejaia',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 36.7509,
      longitude: 5.0567,
      method: 'algerian'),
  CityPreset(
      nameAr: 'تيزي وزو',
      nameEn: 'Tizi Ouzou',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 36.7167,
      longitude: 4.0500,
      method: 'algerian'),
  CityPreset(
      nameAr: 'سكيكدة',
      nameEn: 'Skikda',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 36.8667,
      longitude: 6.9000,
      method: 'algerian'),
  CityPreset(
      nameAr: 'بسكرة',
      nameEn: 'Biskra',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 34.8500,
      longitude: 5.7333,
      method: 'algerian'),
  CityPreset(
      nameAr: 'غرداية',
      nameEn: 'Ghardaia',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 32.4900,
      longitude: 3.6700,
      method: 'algerian'),
  CityPreset(
      nameAr: 'ورقلة',
      nameEn: 'Ouargla',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 31.9500,
      longitude: 5.3200,
      method: 'algerian'),
  CityPreset(
      nameAr: 'أدرار',
      nameEn: 'Adrar',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 27.8740,
      longitude: -0.2939,
      method: 'algerian'),
  CityPreset(
      nameAr: 'تمنراست',
      nameEn: 'Tamanrasset',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 22.7850,
      longitude: 5.5228,
      method: 'algerian'),
  CityPreset(
      nameAr: 'تلمسان',
      nameEn: 'Tlemcen',
      countryAr: 'الجزائر',
      countryEn: 'Algeria',
      latitude: 34.8828,
      longitude: -1.3167,
      method: 'algerian'),
'''
if "nameEn: 'Constantine'" not in cities:
    if cities.count("\n];") != 1:
        raise SystemExit("City list terminator not found")
    cities = cities.replace("\n];", "\n" + algerian_cities + "];", 1)
write(cities_path, cities)

# 6) About screen: exact memorial and local-data notice supplied by the user.
about = read("lib/features/settings/presentation/screens/about_screen.dart")
about = about.replace(
    "Image.asset('assets/images/muslim_mark.png', width: 112, height: 112)",
    "Image.asset('assets/images/rafiqak_logo.png', width: 112, height: 112, fit: BoxFit.contain)",
)
anchor = '''          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.support_agent_outlined),'''
if about.count(anchor) != 1:
    raise SystemExit("About support card insertion point not found")
rights = '''          const SizedBox(height: 14),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(Icons.code, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '</> المطور والحقوق',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'الصانع منتظر يوسف علي بثواب والدي نسألكم الدعاء وقراءة الفاتحة لروح والدي',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.8),
                    ),
                    const SizedBox(height: 14),
                    const Divider(),
                    const SizedBox(height: 8),
                    Text(
                      'جميع البيانات والتعديلات محفوظة تلقائياً داخل جهازك بدون الحاجة لنسخة احتياطية، ولكن إذا مسحت التطبيق أو مسحت بياناته قد تنحذف محفوظاتك؛ أما عند التحديث فوق نفس الإصدار وبنفس التوقيع فتبقى بياناتك كما هي بإذن الله.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.8),
                    ),
                  ],
                ),
              ),
            ),
          ),
'''
about = about.replace(anchor, rights + anchor, 1)
write("lib/features/settings/presentation/screens/about_screen.dart", about)

# 7) Android location channel: stale fixes are discarded; coarse permission is honored.
native_path = "android/app/src/main/kotlin/com/saip/awan/MainActivity.kt"
native = read(native_path)
replace_field = "    private var fixListener: LocationListener? = null\n"
if native.count(replace_field) != 1:
    raise SystemExit("Native location listener field not found")
native = native.replace(
    replace_field,
    replace_field + "    private var bestPendingFix: Location? = null\n",
    1,
)
old_permission = '''        val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED'''
new_permission = '''        val granted = permissions.indices.any { index ->
            grantResults.getOrNull(index) == PackageManager.PERMISSION_GRANTED &&
                    (permissions[index] == Manifest.permission.ACCESS_FINE_LOCATION ||
                            permissions[index] == Manifest.permission.ACCESS_COARSE_LOCATION)
        }'''
if native.count(old_permission) != 1:
    raise SystemExit("Native permission-result logic not found")
native = native.replace(old_permission, new_permission, 1)
native_pattern = r"    private fun deliverFix\(result: MethodChannel.Result\) \{.*?    private fun fixMap"
native_replacement = '''    private fun deliverFix(result: MethodChannel.Result) {
        if (!hasLocationPermission()) {
            result.success(null)
            return
        }
        lastKnownFix()?.let {
            result.success(fixMap(it))
            return
        }
        if (pendingFixResult != null) {
            result.success(null)
            return
        }

        bestPendingFix = null
        pendingFixResult = result
        val manager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        val listener = LocationListener { location ->
            if (isUsableLocation(location, 2 * 60 * 1000L, 2500f)) {
                finishFix(location)
            } else if (bestPendingFix == null ||
                location.time > (bestPendingFix?.time ?: 0L)) {
                bestPendingFix = location
            }
        }
        fixListener = listener
        var requested = false
        for (provider in listOf(
            LocationManager.NETWORK_PROVIDER,
            LocationManager.GPS_PROVIDER
        )) {
            try {
                if (!manager.isProviderEnabled(provider)) continue
                manager.requestLocationUpdates(
                    provider, 0L, 0f, listener, Looper.getMainLooper()
                )
                requested = true
            } catch (_: SecurityException) {
                // Try the other provider; approximate permission can still work.
            } catch (_: IllegalArgumentException) {
                // A missing provider must not prevent using the available one.
            }
        }
        if (!requested) {
            finishFix(null)
            return
        }
        // Accept a bounded best-effort fix if indoor GPS cannot become precise.
        handler.postDelayed({ finishFix(bestPendingFix) }, FIX_TIMEOUT_MS)
    }

    private fun finishFix(location: Location?) {
        val result = pendingFixResult ?: return
        pendingFixResult = null
        val chosen = location ?: bestPendingFix
        bestPendingFix = null
        fixListener?.let {
            val manager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
            try {
                manager.removeUpdates(it)
            } catch (_: Exception) {
                // Already detached.
            }
        }
        fixListener = null
        result.success(chosen?.let { fixMap(it) })
    }

    private fun isUsableLocation(
        location: Location,
        maxAgeMs: Long,
        maxAccuracyMeters: Float
    ): Boolean {
        val ageMs = System.currentTimeMillis() - location.time
        return ageMs in 0..maxAgeMs &&
                (!location.hasAccuracy() || location.accuracy <= maxAccuracyMeters)
    }

    private fun fixMap'''
native, n = re.subn(native_pattern, native_replacement, native, count=1, flags=re.S)
if n != 1:
    raise SystemExit("Could not replace native location-fix pipeline")
old_last = re.compile(r"    private fun lastKnownFix\(\): Location\? \{.*?\n    \}", re.S)
new_last = '''    private fun lastKnownFix(): Location? {
        val manager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        var best: Location? = null
        for (provider in listOf(
            LocationManager.GPS_PROVIDER,
            LocationManager.NETWORK_PROVIDER,
            LocationManager.PASSIVE_PROVIDER
        )) {
            val candidate = try {
                manager.getLastKnownLocation(provider)
            } catch (_: SecurityException) {
                null
            } catch (_: IllegalArgumentException) {
                null
            } ?: continue
            // A fix from yesterday or the previous city is worse than no fix.
            if (!isUsableLocation(candidate, 10 * 60 * 1000L, 5000f)) continue
            if (best == null || candidate.time > best!!.time) best = candidate
        }
        return best
    }'''
native, n = old_last.subn(new_last, native, count=1)
if n != 1:
    raise SystemExit("Could not replace stale last-known location filter")
write(native_path, native)

# 8) Regression tests: country method mapping and cache-key completeness.
write("test/location_method_test.dart", '''import 'package:flutter_test/flutter_test.dart';
import 'package:awan/core/providers/core_providers.dart';

void main() {
  group('calculation method chosen from detected country', () {
    test('Algeria uses the Algerian authority', () {
      expect(calculationMethodForCountryCode('dz'), 'algerian');
      expect(calculationMethodForCountryCode('DZ'), 'algerian');
    });

    test('common countries map to their configured calculation authority', () {
      expect(calculationMethodForCountryCode('sa'), 'ummAlQura');
      expect(calculationMethodForCountryCode('ma'), 'morocco');
      expect(calculationMethodForCountryCode('tn'), 'tunisia');
      expect(calculationMethodForCountryCode('us'), 'northAmerica');
    });

    test('unknown country codes do not overwrite the selected method', () {
      expect(calculationMethodForCountryCode(null), isNull);
      expect(calculationMethodForCountryCode('xx'), isNull);
    });
  });
}
''')
write("test/prayer_cache_key_test.dart", '''import 'package:flutter_test/flutter_test.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';

void main() {
  const PrayerCalcSpec base = PrayerCalcSpec(
    latitude: 36.3650,
    longitude: 6.6147,
    method: PrayerMethod.algerian,
    madhab: AsrMadhab.shafi,
    highLatitude: HighLatitude.middleOfTheNight,
  );

  test('cache identity changes when the high-latitude rule changes', () {
    const PrayerCalcSpec alternate = PrayerCalcSpec(
      latitude: 36.3650,
      longitude: 6.6147,
      method: PrayerMethod.algerian,
      madhab: AsrMadhab.shafi,
      highLatitude: HighLatitude.seventhOfTheNight,
    );
    expect(base.cacheKeyPart, isNot(alternate.cacheKeyPart));
  });

  test('the same calculation settings retain the same cache identity', () {
    const PrayerCalcSpec equivalent = PrayerCalcSpec(
      latitude: 36.3650,
      longitude: 6.6147,
      method: PrayerMethod.algerian,
      madhab: AsrMadhab.shafi,
      highLatitude: HighLatitude.middleOfTheNight,
    );
    expect(base.cacheKeyPart, equivalent.cacheKeyPart);
  });
}
''')

print("Rafeeqak patch applied.")
