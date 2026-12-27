import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';
import 'package:awan/features/quran_tafseer/presentation/providers/quran_providers.dart';
import 'package:awan/features/quran_tafseer/presentation/quran_appearance.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/tafsir_sheet.dart';
import 'package:awan/l10n/app_localizations.dart';

const AyahRef _ayah = AyahRef(1, 1);

const QuranText _quran = QuranText(
  surahs: <Surah>[
    Surah(
      id: 1,
      nameAr: 'الفاتحة',
      nameEn: 'Al-Fatihah',
      translatedName: 'The Opening',
      place: 'makkah',
      ayahCount: 1,
      bismillahPre: false,
    ),
  ],
  ayahs: <int, List<String>>{
    1: <String>['بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ'],
  },
);

TafsirText _tafsir({required Map<String, String> ayahs}) => TafsirText(
      id: 16,
      name: 'التفسير الميسّر',
      author: 'اختبار محلي',
      source: 'اختبار دون اتصال',
      ayahs: ayahs,
    );

class _OpenTafsirButton extends ConsumerWidget {
  const _OpenTafsirButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ElevatedButton(
        onPressed: () => showTafsirSheet(context, ref, _ayah),
        child: const Text('افتح التفسير'),
      );
}

Widget _testApp(TafsirText tafsir) => ProviderScope(
      overrides: <Override>[
        quranTextProvider.overrideWith((Ref ref) async => _quran),
        tafsirProvider.overrideWith((Ref ref, int id) async => tafsir),
        quranAppearanceProvider.overrideWith(
          (Ref ref) => QuranAppearance(
            font: quranFontOf('amiri'),
            ayahSize: 30,
            tafsirSize: 18,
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
        home: const Scaffold(
          body: Column(
            children: <Widget>[
              Text('نص المصحف يبقى ظاهراً'),
              _OpenTafsirButton(),
            ],
          ),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tapping an ayah opens a compact tafsir panel over the Mushaf',
      (WidgetTester tester) async {
    await tester.view.setPhysicalSize(const Size(430, 932));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        _tafsir(ayahs: const <String, String>{
          '1:1': 'شرح تجريبي محفوظ داخل التطبيق ويعمل دون اتصال.',
        }),
      ),
    );
    await tester.tap(find.text('افتح التفسير'));
    await tester.pumpAndSettle();

    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    expect(find.text('نص المصحف يبقى ظاهراً'), findsOneWidget);
    expect(find.text('التفسير الميسّر'), findsOneWidget);
    expect(
      find.text('شرح تجريبي محفوظ داخل التطبيق ويعمل دون اتصال.'),
      findsOneWidget,
    );
  });

  testWidgets('missing offline tafsir shows an explicit empty state',
      (WidgetTester tester) async {
    await tester.view.setPhysicalSize(const Size(430, 932));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(_tafsir(ayahs: const <String, String>{})));
    await tester.tap(find.text('افتح التفسير'));
    await tester.pumpAndSettle();

    expect(
      find.text('لا يتوفر تفسير لهذه الآية ضمن النسخة المحمّلة.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
