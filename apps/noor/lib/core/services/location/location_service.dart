import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import 'package:awan/core/services/location/app_location.dart';

/// A raw device fix.
class DeviceFix {
  const DeviceFix({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
}

/// Result of a location request: a value or a reason — never an exception.
class LocationOutcome {
  const LocationOutcome({this.location, this.failure});

  final AppLocation? location;
  final LocationFailure? failure;

  bool get isSuccess => location != null;
}

/// Device location over a thin platform channel.
///
/// **Why not `geolocator`:** on this toolchain (Flutter 3.24.3 + AGP 8) the
/// plugin's Android module fails to configure the build —
/// `A problem occurred configuring project ':geolocator_android' ...
/// compileSdkVersion is not specified` — reproduced in an isolated build probe
/// with 14.0.2 as well. The only workaround would be patching the pub cache,
/// which is not reproducible on another machine.
///
/// So the fix is read from `LocationManager` natively instead: last known fix
/// first, then a single bounded update. Nothing runs in the background and no
/// wakelock is ever taken. `NATIVE_SETUP.md` documents the Kotlin side.
class LocationService {
  LocationService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 20),
                headers: const <String, String>{
                  // Nominatim (and Overpass) reject anonymous clients.
                  'User-Agent': 'Rafeeqak/1.1 (prayer times & quran)',
                  'Accept-Language': 'ar,en',
                },
              ),
            );

  static const MethodChannel _channel = MethodChannel('awan/location');
  final Dio _dio;

  Future<bool> hasPermission() async =>
      await _channel.invokeMethod<bool>('hasPermission') ?? false;

  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('requestPermission') ?? false;

  Future<bool> isServiceEnabled() async =>
      await _channel.invokeMethod<bool>('isServiceEnabled') ?? false;

  /// Resolve the civil IANA timezone at a coordinate. The result is saved
  /// with the selected location, so subsequent calculations work offline.
  Future<String?> timeZoneForCoordinates(double latitude, double longitude) async {
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        'https://www.timeapi.io/api/Time/current/coordinate',
        queryParameters: <String, dynamic>{
          'latitude': latitude,
          'longitude': longitude,
        },
      ).timeout(const Duration(seconds: 8));
      final Object? data = response.data;
      if (data is Map && data['timeZone'] is String) {
        final String zone = (data['timeZone'] as String).trim();
        if (zone.isNotEmpty && (zone == 'UTC' || zone.contains('/'))) {
          return zone;
        }
      }
    } catch (_) {
      // Offline or timezone provider unavailable; caller may use device zone.
    }
    return null;
  }
  Future<String?> currentTimeZoneId() async {
    try {
      return await _channel.invokeMethod<String>('timeZoneId');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> openLocationSettings() async {
    try {
      await _channel.invokeMethod<void>('openLocationSettings');
    } on MissingPluginException {
      // Desktop/test hosts have no implementation — silently ignore.
    }
  }

  /// Null when anything at all goes wrong; callers fall back to the saved city.
  Future<DeviceFix?> currentFix() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('getLocation');
      if (raw == null) return null;
      final Object? lat = raw['latitude'];
      final Object? lng = raw['longitude'];
      if (lat is! num || lng is! num) return null;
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
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Fills in a human-readable city name (best effort, skipped when offline).
  Future<AppLocation> withCityName(AppLocation location) async {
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

  /// Search any city or place name globally through OpenStreetMap Nominatim.
  ///
  /// The UI debounces user input and the app identifies itself with a User-Agent.
  /// The returned coordinates are verified and bounded before they can be saved.
  Future<List<AppLocation>> searchCities(
    String query, {
    String languageCode = 'ar',
  }) async {
    final String value = query.trim();
    if (value.length < 2) return const <AppLocation>[];
    final String language = languageCode.toLowerCase() == 'ar' ? 'ar,en' : 'en';
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: <String, dynamic>{
          'format': 'jsonv2',
          'q': value,
          'addressdetails': 1,
          'limit': 8,
          'accept-language': language,
        },
      ).timeout(const Duration(seconds: 15));
      return parseCitySearchResults(response.data);
    } catch (_) {
      // Searching is optional. The offline city preset list remains usable.
      return const <AppLocation>[];
    }
  }

  /// Parse Nominatim's search payload without assuming any particular country.
  /// Kept pure so malformed/partial geocoder responses are covered by tests.
  static List<AppLocation> parseCitySearchResults(Object? payload) {
    if (payload is! List) return const <AppLocation>[];
    final List<AppLocation> results = <AppLocation>[];
    for (final Object? item in payload) {
      if (item is! Map) continue;
      final Object? rawLat = item['lat'];
      final Object? rawLon = item['lon'];
      final double? latitude = rawLat is num
          ? rawLat.toDouble()
          : double.tryParse(rawLat?.toString() ?? '');
      final double? longitude = rawLon is num
          ? rawLon.toDouble()
          : double.tryParse(rawLon?.toString() ?? '');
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

      final Object? rawAddress = item['address'];
      final Map? address = rawAddress is Map ? rawAddress : null;
      String? firstAddressValue(List<String> keys) {
        for (final String key in keys) {
          final Object? value = address?[key];
          if (value is String && value.trim().isNotEmpty) {
            return value.trim();
          }
        }
        return null;
      }

      final String? placeName = item['name'] is String
          ? (item['name'] as String).trim()
          : null;
      final String city = firstAddressValue(<String>[
            'city',
            'town',
            'municipality',
            'village',
            'hamlet',
            'suburb',
            'county',
            'state',
          ]) ??
          placeName ??
          '';
      if (city.isEmpty) continue;

      final Object? rawCountryCode = address?['country_code'];
      final String? countryCode =
          rawCountryCode is String && rawCountryCode.trim().isNotEmpty
              ? rawCountryCode.trim().toLowerCase()
              : null;
      final String? englishName = placeName == null || placeName.isEmpty
          ? city
          : placeName;
      results.add(
        AppLocation(
          latitude: latitude,
          longitude: longitude,
          cityAr: city,
          cityEn: englishName,
          countryCode: countryCode,
        ),
      );
    }
    return results;
  }

  /// Request → fix → best-effort city naming. Never throws.
  Future<LocationOutcome> resolve() async {
    if (!await isServiceEnabled()) {
      return const LocationOutcome(failure: LocationFailure.serviceDisabled);
    }
    bool granted = await hasPermission();
    if (!granted) granted = await requestPermission();
    if (!granted) {
      return const LocationOutcome(failure: LocationFailure.permissionDenied);
    }
    final DeviceFix? fix = await currentFix();
    if (fix == null) {
      return const LocationOutcome(failure: LocationFailure.timeout);
    }
    final AppLocation located = AppLocation(
      latitude: fix.latitude,
      longitude: fix.longitude,
      accuracyMeters: fix.accuracyMeters,
      timeZoneId: await timeZoneForCoordinates(fix.latitude, fix.longitude) ??
          await currentTimeZoneId(),
      fromDevice: true,
    );
    return LocationOutcome(location: await withCityName(located));
  }
}
