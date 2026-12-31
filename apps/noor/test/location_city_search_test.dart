import 'package:flutter_test/flutter_test.dart';

import 'package:awan/core/services/location/location_service.dart';

void main() {
  group('LocationService.parseCitySearchResults', () {
    test('parses cities in any country with coordinates and country code', () {
      final results = LocationService.parseCitySearchResults(<Object?>[
        <String, Object?>{
          'lat': '36.365',
          'lon': '6.6147',
          'name': 'El Khroub',
          'address': <String, Object?>{
            'city': 'الخروب',
            'country': 'الجزائر',
            'country_code': 'dz',
          },
        },
        <String, Object?>{
          'lat': '59.9139',
          'lon': '10.7522',
          'name': 'Oslo',
          'address': <String, Object?>{
            'city': 'Oslo',
            'country': 'Norway',
            'country_code': 'no',
          },
        },
      ]);

      expect(results, hasLength(2));
      expect(results[0].cityAr, 'الخروب');
      expect(results[0].cityEn, 'El Khroub');
      expect(results[0].countryCode, 'dz');
      expect(results[0].latitude, closeTo(36.365, 1e-8));
      expect(results[1].countryCode, 'no');
      expect(results[1].timeZoneId, isNull);
    });

    test('ignores malformed and out-of-range coordinates', () {
      final results = LocationService.parseCitySearchResults(<Object?>[
        <String, Object?>{
          'lat': '91',
          'lon': '0',
          'name': 'Invalid latitude',
          'address': <String, Object?>{'city': 'Invalid'},
        },
        <String, Object?>{
          'lat': '0',
          'lon': '181',
          'name': 'Invalid longitude',
          'address': <String, Object?>{'city': 'Invalid'},
        },
        <String, Object?>{
          'lat': 'not-a-number',
          'lon': '2',
          'name': 'Invalid number',
          'address': <String, Object?>{'city': 'Invalid'},
        },
        'not-a-map',
        <String, Object?>{
          'lat': '34.0',
          'lon': '-6.8',
          'name': 'Rabat',
          'address': <String, Object?>{'country_code': 'ma'},
        },
      ]);

      expect(results, hasLength(1));
      expect(results.single.cityEn, 'Rabat');
      expect(results.single.countryCode, 'ma');
    });

    test('returns an empty list for an invalid response shape', () {
      expect(
        LocationService.parseCitySearchResults(<String, Object?>{'lat': '1'}),
        isEmpty,
      );
      expect(LocationService.parseCitySearchResults(null), isEmpty);
    });
  });
}
