import 'package:flutter_test/flutter_test.dart';
import 'package:awan/core/providers/core_providers.dart';

void main() {
  group('calculation method chosen from detected country', () {
    test('Algeria uses the Algerian authority', () {
      expect(calculationMethodForCountryCode('dz'), 'algerian');
      expect(calculationMethodForCountryCode('DZ'), 'algerian');
    });

    test('common countries map to their configured calculation authority', () {
      expect(calculationMethodForCountryCode('sa'), 'ummAlQura');
      expect(calculationMethodForCountryCode('ma'), 'morocco');
      expect(calculationMethodForCountryCode('tn'), 'tunisia');
      expect(calculationMethodForCountryCode('us'), 'northAmerica');
    });

    test('unknown country codes do not overwrite the selected method', () {
      expect(calculationMethodForCountryCode(null), isNull);
      expect(calculationMethodForCountryCode('xx'), isNull);
    });
  });
}
