import 'package:flutter_test/flutter_test.dart';
import 'package:awan/core/services/location/cities.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/domain/usecases/calculate_prayer_times.dart';

void main() {
  const List<String> requiredCities = <String>[
    'Makkah', 'Cairo', 'Algiers', 'Rabat', 'Istanbul', 'London', 'Oslo',
    'New York', 'Sao Paulo', 'Jakarta', 'Karachi', 'Sydney', 'Johannesburg',
  ];

  test('all requested cross-continent cities are available in the city picker', () {
    for (final String name in requiredCities) {
      expect(
        kCityPresets.any((CityPreset city) => city.nameEn == name),
        isTrue,
        reason: '$name must be present in the offline city picker',
      );
    }
  });

  test('all requested cities produce ordered offline prayer times in all seasons', () {
    final CalculatePrayerTimes engine = CalculatePrayerTimes();
    final List<DateTime> dates = <DateTime>[
      DateTime(2026, 3, 20),
      DateTime(2026, 6, 21),
      DateTime(2026, 12, 21),
    ];

    for (final String name in requiredCities) {
      final CityPreset city =
          kCityPresets.firstWhere((CityPreset item) => item.nameEn == name);
      final PrayerCalcSpec spec = PrayerCalcSpec(
        latitude: city.latitude,
        longitude: city.longitude,
        method: PrayerMethod.fromKey(city.method),
        madhab: name == 'Karachi' ? AsrMadhab.hanafi : AsrMadhab.shafi,
        highLatitude: HighLatitude.middleOfTheNight,
        timeZoneId: city.timeZoneId,
      );

      for (final DateTime date in dates) {
        final DayPrayerTimes day = engine.forDate(date: date, spec: spec);
        final List<DateTime> times = <DateTime>[
          for (final PrayerName prayer in PrayerName.values) day.timeOf(prayer),
        ];

        for (int i = 0; i < times.length - 1; i++) {
          expect(
            times[i].isBefore(times[i + 1]),
            isTrue,
            reason: '$name on $date: ${PrayerName.values[i]} must precede '
                '${PrayerName.values[i + 1]}',
          );
        }
        expect(
          times.last.difference(times.first).inHours,
          inInclusiveRange(8, 24),
          reason: '$name on $date: daylight prayer span must be plausible',
        );
      }
    }
  });
}
