import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/quran_tafseer/presentation/quran_appearance.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/ayah_ornament.dart';

void main() {
  testWidgets('tapping the Quran verse text dispatches its tap recognizer',
      (WidgetTester tester) async {
    bool tapped = false;
    final TapGestureRecognizer recognizer = TapGestureRecognizer()
      ..onTap = () => tapped = true;
    addTearDown(recognizer.dispose);

    const QuranAppearance appearance = QuranAppearance(
      font: QuranFont(
        key: 'test',
        family: 'Roboto',
        labelAr: 'Test',
        labelEn: 'Test',
        sizeFactor: 1,
      ),
      ayahSize: 28,
      tafsirSize: 18,
      palette: QuranPalette.paper,
    );
    const String verse = 'TAP VERSE TEXT';
    final InlineSpan span = ayahWithMedallion(
      text: verse,
      ayah: 1,
      appearance: appearance,
      palette: appearance.palette,
      recognizer: recognizer,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text.rich(
              span,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 28),
            ),
          ),
        ),
      ),
    );

    final Finder paragraphFinder = find.byWidgetPredicate(
      (Widget widget) =>
          widget is RichText && widget.text.toPlainText().startsWith(verse),
    );
    expect(paragraphFinder, findsOneWidget);

    final RenderParagraph paragraph =
        tester.renderObject<RenderParagraph>(paragraphFinder);
    final List<TextBox> boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: verse.length),
    );
    expect(boxes, isNotEmpty);

    await tester.tapAt(
      paragraph.localToGlobal(boxes.first.toRect().center),
    );
    await tester.pump();

    expect(tapped, isTrue);
  });
}
