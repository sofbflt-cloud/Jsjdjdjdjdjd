import 'package:flutter_test/flutter_test.dart';
import 'package:awan/core/utils/prayer_time_zone.dart';
import 'package:awan/core/settings/app_settings.dart';

void main() {
  group('IANA location timezone handling', () {
    test('southern and northern hemisphere offsets follow their civil seasons', () {
      expect(
        PrayerTimeZone.date(2026, 1, 15, 'Europe/Oslo').timeZoneOffset,
        const Duration(hours: 1),
      );
      expect(
        PrayerTimeZone.date(2026, 7, 15, 'Europe/Oslo').timeZoneOffset,
        const Duration(hours: 2),
      );
      expect(
        PrayerTimeZone.date(2026, 1, 15, 'Australia/Sydney').timeZoneOffset,
        const Duration(hours: 11),
      );
      expect(
        PrayerTimeZone.date(2026, 7, 15, 'Australia/Sydney').timeZoneOffset,
        const Duration(hours: 10),
      );
    });

    test('DST boundaries preserve a civil date and change only its offset', () {
      final DateTime before = PrayerTimeZone.date(2026, 3, 28, 'Europe/Oslo');
      final DateTime after = PrayerTimeZone.date(2026, 3, 30, 'Europe/Oslo');
      expect(before.year, 2026);
      expect(before.month, 3);
      expect(before.day, 28);
      expect(after.year, 2026);
      expect(after.month, 3);
      expect(after.day, 30);
      expect(after.timeZoneOffset - before.timeZoneOffset, const Duration(hours: 1));
    });

    test('selected city timezone survives settings serialization', () {
      const AppSettings source = AppSettings(
        cityEn: 'Oslo',
        cityAr: 'أوسلو',
        latitude: 59.9139,
        longitude: 10.7522,
        timeZoneId: 'Europe/Oslo',
      );
      final AppSettings restored = AppSettings.decode(source.encode());
      expect(restored.cityEn, 'Oslo');
      expect(restored.timeZoneId, 'Europe/Oslo');
    });

    test('legacy settings without timezone remain device-local', () {
      final AppSettings restored = AppSettings.decode(
        '{"cityEn":"Cairo","latitude":30.0444,"longitude":31.2357}',
      );
      expect(restored.timeZoneId, isNull);
    });
  });
}
