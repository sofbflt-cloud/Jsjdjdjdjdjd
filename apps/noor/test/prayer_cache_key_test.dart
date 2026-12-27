import 'package:flutter_test/flutter_test.dart';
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
