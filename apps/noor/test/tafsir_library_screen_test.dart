import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';
import 'package:awan/features/quran_tafseer/presentation/providers/quran_providers.dart';
import 'package:awan/features/quran_tafseer/presentation/quran_appearance.dart';
import 'package:awan/features/quran_tafseer/presentation/screens/tafsir_library_screen.dart';
import 'package:awan/l10n/app_localizations.dart';

const QuranText _quran = QuranText(
  surahs: <Surah>[
    Surah(
      id: 1,
      nameAr: 'الفاتحة',
      nameEn: 'Al-Fatihah',
      translatedName: 'The Opening',
      place: 'makkah',
      ayahCount: 2,
      bismillahPre: false,
    ),
    Surah(
      id: 2,
      nameAr: 'البقرة',
      nameEn: 'Al-Baqarah',
      translatedName: 'The Cow',
      place: 'madinah',
      ayahCount: 1,
      bismillahPre: true,
    ),
  ],
  ayahs: <int, List<String>>{
    1: <String>['نص الآية الأولى', 'نص الآية الثانية'],
    2: <String>['نص آية البقرة'],
  },
);

const TafsirText _tafsir = TafsirText(
  id: 16,
  name: 'التفسير الميسّر',
  author: 'مجمع الملك فهد',
  source: 'نسخة محلية',
  ayahs: <String, String>{
    '1:1': 'شرح الآية الأولى',
    '1:2': 'شرح الآية الثانية',
    '2:1': 'شرح آية البقرة',
  },
);

Widget _testApp() => ProviderScope(
      overrides: [
        quranTextProvider.overrideWith((Ref ref) async => _quran),
        tafsirProvider.overrideWith((Ref ref, int id) async => _tafsir),
        quranAppearanceProvider.overrideWith(
          (Ref ref) => QuranAppearance(
            font: quranFontOf('amiri'),
            ayahSize: 25,
            tafsirSize: 16,
            palette: QuranPalette.paper,
          ),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const TafsirLibraryScreen(),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('opens with the complete selected surah and its commentary',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    expect(find.text('التفسير'), findsOneWidget);
    expect(find.text('تصفّح التفسير'), findsOneWidget);
    expect(find.text('نص الآية الأولى'), findsOneWidget);
    expect(find.text('شرح الآية الأولى'), findsOneWidget);
    expect(find.text('شرح الآية الثانية'), findsOneWidget);
    expect(find.text('التفسير الميسّر'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selecting an ayah narrows the view to that ayah only',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    final Finder selectors = find.byType(DropdownButtonFormField<int>);
    expect(selectors, findsNWidgets(2));

    await tester.tap(selectors.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الآية ٢').last);
    await tester.pumpAndSettle();

    expect(find.text('شرح الآية الثانية'), findsOneWidget);
    expect(find.text('شرح الآية الأولى'), findsNothing);
    expect(find.text('نص الآية الثانية'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing the surah resets the selection to the whole surah',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    final Finder surahSelector = find.byType(DropdownButtonFormField<int>).first;
    await tester.tap(surahSelector);
    await tester.pumpAndSettle();
    await tester.tap(find.text('٢. البقرة').last);
    await tester.pumpAndSettle();

    expect(find.text('شرح آية البقرة'), findsOneWidget);
    expect(find.text('شرح الآية الأولى'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
