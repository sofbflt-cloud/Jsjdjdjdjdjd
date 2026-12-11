import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/domain/usecases/calculate_prayer_times.dart';

void main() {
  const CalculatePrayerTimes calculate = CalculatePrayerTimes();
  final DateTime date = DateTime(2026, 4, 10);

  PrayerCalcSpec spec(Map<String, int> adjustments) => PrayerCalcSpec(
        latitude: 36.365,
        longitude: 6.6147,
        method: PrayerMethod.egyptian,
        madhab: AsrMadhab.shafi,
        highLatitude: HighLatitude.middleOfTheNight,
        adjustments: adjustments,
      );

  test('positive Isha adjustment delays only Isha', () {
    final base = calculate.forDate(date: date, spec: spec(const <String, int>{}));
    final adjusted = calculate.forDate(
      date: date,
      spec: spec(const <String, int>{'isha': 6}),
    );

    expect(
      adjusted.timeOf(PrayerName.isha),
      base.timeOf(PrayerName.isha).add(const Duration(minutes: 6)),
    );
    for (final PrayerName prayer in <PrayerName>[
      PrayerName.fajr,
      PrayerName.dhuhr,
      PrayerName.asr,
      PrayerName.maghrib,
    ]) {
      expect(adjusted.timeOf(prayer), base.timeOf(prayer));
    }
  });

  test('negative Fajr adjustment advances only Fajr', () {
    final base = calculate.forDate(date: date, spec: spec(const <String, int>{}));
    final adjusted = calculate.forDate(
      date: date,
      spec: spec(const <String, int>{'fajr': -3}),
    );

    expect(
      adjusted.timeOf(PrayerName.fajr),
      base.timeOf(PrayerName.fajr).subtract(const Duration(minutes: 3)),
    );
    for (final PrayerName prayer in <PrayerName>[
      PrayerName.dhuhr,
      PrayerName.asr,
      PrayerName.maghrib,
      PrayerName.isha,
    ]) {
      expect(adjusted.timeOf(prayer), base.timeOf(prayer));
    }
  });
}
