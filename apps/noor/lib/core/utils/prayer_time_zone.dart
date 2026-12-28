import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Timezone conversion shared by prayer calculation, local storage and alarms.
///
/// A null zone preserves the legacy/device-local behaviour. A selected city
/// supplies an IANA zone so its wall clock remains correct even when the phone
/// itself is set to another timezone.
class PrayerTimeZone {
  PrayerTimeZone._();

  static bool _initialized = false;

  static void ensureInitialized() {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    _initialized = true;
  }

  static tz.Location? _location(String? id) {
    if (id == null || id.trim().isEmpty) return null;
    ensureInitialized();
    try {
      return tz.getLocation(id);
    } on ArgumentError {
      throw ArgumentError.value(id, 'timeZoneId', 'Unknown IANA timezone');
    }
  }

  static DateTime now(String? id) {
    final tz.Location? location = _location(id);
    return location == null ? DateTime.now() : tz.TZDateTime.now(location);
  }

  static DateTime date(int year, int month, int day, String? id) {
    final tz.Location? location = _location(id);
    return location == null
        ? DateTime(year, month, day)
        : tz.TZDateTime(location, year, month, day);
  }

  static DateTime dateTime(
    int year,
    int month,
    int day,
    int hour,
    int minute,
    String? id,
  ) {
    final tz.Location? location = _location(id);
    return location == null
        ? DateTime(year, month, day, hour, minute)
        : tz.TZDateTime(location, year, month, day, hour, minute);
  }

  static DateTime fromInstant(DateTime instant, String? id) {
    final tz.Location? location = _location(id);
    return location == null ? instant.toLocal() : tz.TZDateTime.from(instant, location);
  }

  static DateTime fromEpochMilliseconds(int value, String? id) =>
      fromInstant(DateTime.fromMillisecondsSinceEpoch(value, isUtc: true), id);
}
