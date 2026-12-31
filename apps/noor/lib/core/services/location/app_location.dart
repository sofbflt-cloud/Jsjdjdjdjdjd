/// A resolved geographic position used by every feature that needs one.
class AppLocation {
  const AppLocation({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.cityAr,
    this.cityEn,
    this.countryCode,
    this.timeZoneId,
    this.fromDevice = false,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final String? cityAr;
  final String? cityEn;

  /// ISO 3166-1 alpha-2 code returned by reverse geocoding, when available.
  final String? countryCode;

  /// IANA timezone selected for the coordinates, when known.
  final String? timeZoneId;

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
    String? timeZoneId,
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
        timeZoneId: timeZoneId ?? this.timeZoneId,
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
