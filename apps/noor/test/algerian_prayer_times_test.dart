import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/domain/usecases/calculate_prayer_times.dart';

void main() {
  const PrayerCalcSpec constantine = PrayerCalcSpec(
    latitude: 36.3650,
    longitude: 6.6147,
    method: PrayerMethod.algerian,
    madhab: AsrMadhab.shafi,
    highLatitude: HighLatitude.middleOfTheNight,
  );
  const CalculatePrayerTimes engine = CalculatePrayerTimes();

  test('Algerian method calculates an ordered day at Algerian coordinates', () {
    for (final DateTime date in <DateTime>[
      DateTime(2026, 1, 15),
      DateTime(2026, 6, 15),
      DateTime(2026, 12, 15),
    ]) {
      final DayPrayerTimes day = engine.forDate(date: date, spec: constantine);
      final List<DateTime> times = <DateTime>[
        for (final PrayerName name in PrayerName.values) day.timeOf(name),
      ];
      for (int index = 0; index < times.length - 1; index++) {
        expect(times[index].isBefore(times[index + 1]), isTrue,
            reason: 'Prayer order must be valid on $date');
      }
      expect(times.first.hour, inInclusiveRange(2, 9));
      expect(times[2].hour, inInclusiveRange(10, 16));
      expect(times[4].hour, inInclusiveRange(15, 21));
      expect(times.last.hour, inInclusiveRange(17, 23));
    }
  });

  test('Algeria method key maps to the Algerian authority', () {
    expect(PrayerMethod.fromKey('algerian'), PrayerMethod.algerian);
  });
}
