import 'package:flutter_test/flutter_test.dart';
import 'package:awan/features/asma_ul_husna/presentation/screens/names_of_allah_screen.dart';
import 'package:awan/features/dua/presentation/screens/dua_screen.dart';

void main() {
  test('Names of Allah collection has 99 entries', () {
    expect(NamesOfAllahScreen.names, hasLength(99));
    expect(NamesOfAllahScreen.names.first, 'الله');
    expect(NamesOfAllahScreen.names.last, 'الصَّبُور');
  });

  test('dua collection includes Quran and Sunnah categories', () {
    expect(DuaScreen.duas, isNotEmpty);
    expect(DuaScreen.duas.any((item) => item.category == 'القرآن الكريم'), isTrue);
    expect(DuaScreen.duas.any((item) => item.category == 'من السنة'), isTrue);
  });
}
