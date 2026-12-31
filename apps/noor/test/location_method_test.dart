import 'package:flutter_test/flutter_test.dart';
import 'package:awan/core/providers/core_providers.dart';

void main() {
  group('calculation method chosen from detected country', () {
    test('known national presets are selected', () {
      expect(calculationMethodForCountryCode('dz'), 'algerian');
      expect(calculationMethodForCountryCode('DZ'), 'algerian');
      expect(calculationMethodForCountryCode('eg'), 'egyptian');
      expect(calculationMethodForCountryCode('sa'), 'ummAlQura');
      expect(calculationMethodForCountryCode('ma'), 'morocco');
      expect(calculationMethodForCountryCode('tn'), 'tunisia');
      expect(calculationMethodForCountryCode('tr'), 'turkiye');
      expect(calculationMethodForCountryCode('id'), 'indonesian');
      expect(calculationMethodForCountryCode('us'), 'northAmerica');
      expect(calculationMethodForCountryCode('pk'), 'karachi');
      expect(calculationMethodForCountryCode('gb'), 'moonsightingCommittee');
    });

    test('countries without a dedicated preset use an explicit MWL fallback', () {
      for (final String code in <String>['no', 'br', 'za', 'au', 'xx']) {
        expect(
          calculationMethodForCountryCode(code),
          'muslimWorldLeague',
          reason: 'Country code $code must not inherit the previous country method',
        );
      }
    });

    test('a missing country code does not overwrite the saved user choice', () {
      expect(calculationMethodForCountryCode(null), isNull);
      expect(calculationMethodForCountryCode(''), isNull);
    });
  });
}
