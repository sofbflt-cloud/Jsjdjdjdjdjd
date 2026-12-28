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
supplied_icon = ROOT / "img" / "quran_app_icon.jpg"
if supplied_icon.is_file():
    source = Image.open(supplied_icon).convert("RGB")
else:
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
          const SizedBox(height: 16),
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
