import 'package:dio/dio.dart';

import 'package:awan/core/network/api_client.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';

/// Official Algeria authority timetable and location-fitted fallback from
/// Iqamah. This source is separate from Google Places, which provides place
/// records rather than prayer-time schedules.
class IqamahPrayerTimesDatasource {
  IqamahPrayerTimesDatasource(this._client);

  final ApiClient _client;

  static const String _baseUrl = 'https://api.iqamah.net';
  static final RegExp _clock = RegExp(r'^(\d{1,2}):(\d{2})');

  Future<Map<String, DayPrayerTimes>> fetchMonth({
    required int year,
    required int month,
    required PrayerCalcSpec spec,
    String language = 'ar',
  }) async {
    final String monthKey =
        '\${year.toString().padLeft(4, '0')}-\${month.toString().padLeft(2, '0')}';
    final String coordinates =
        '\${spec.latitude.toStringAsFixed(5)},\${spec.longitude.toStringAsFixed(5)}';
    final Response<dynamic> response = await _client.dio.get<dynamic>(
      '$_baseUrl/v1/times/$coordinates/$monthKey.json',
      // Let the service select the authority/country timetable for the
      // supplied coordinates (dz_marw in Algeria when a local table exists).
      queryParameters: <String, Object>{'lang': language},
      options: Options(
        headers: const <String, String>{
          'User-Agent': 'RafeeqakPrayerTimes/1.0 (non-commercial Android app)',
          'Accept': 'application/json',
        },
        receiveTimeout: const Duration(seconds: 20),
      ),
    );

    final Object? payload = response.data;
    if (payload is! Map || payload['days'] is! List) {
      throw const FormatException('Iqamah returned an invalid month payload');
    }

    final Map<String, DayPrayerTimes> result = <String, DayPrayerTimes>{};
    for (final Object? rawDay in payload['days'] as List<Object?>) {
      if (rawDay is! Map || rawDay['date'] is! String) continue;
      final DateTime? date = DateTime.tryParse(rawDay['date'] as String);
      if (date == null) continue;

      final DateTime? fajr = _parseTime(rawDay['fajr'], date);
      final DateTime? sunrise = _parseTime(rawDay['sunrise'], date);
      final DateTime? dhuhr = _parseTime(rawDay['dhuhr'], date);
      final DateTime? asr = _parseTime(rawDay['asr'], date);
      final DateTime? maghrib = _parseTime(rawDay['maghrib'], date);
      final DateTime? isha = _parseTime(rawDay['isha'], date);
      if (fajr == null ||
          sunrise == null ||
          dhuhr == null ||
          asr == null ||
          maghrib == null ||
          isha == null) {
        continue;
      }

      final DayPrayerTimes day = DayPrayerTimes(
        date: DateTime(date.year, date.month, date.day),
        times: <PrayerName, DateTime>{
          PrayerName.fajr: fajr,
          PrayerName.sunrise: sunrise,
          PrayerName.dhuhr: dhuhr,
          PrayerName.asr: asr,
          PrayerName.maghrib: maghrib,
          PrayerName.isha: isha,
        },
        spec: spec,
        computedAt: DateTime.now(),
      );
      result[DayPrayerTimes.dayKey(date)] = day;
    }

    if (result.isEmpty) {
      throw const FormatException('Iqamah returned no complete prayer days');
    }
    return result;
  }

  DateTime? _parseTime(Object? value, DateTime day) {
    if (value is! String) return null;
    final Match? match = _clock.firstMatch(value.trim());
    if (match == null) return null;
    final int hour = int.parse(match.group(1)!);
    final int minute = int.parse(match.group(2)!);
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return DateTime(day.year, day.month, day.day, hour, minute);
  }
}