import 'package:flutter/material.dart';

class DuaScreen extends StatelessWidget {
  const DuaScreen({super.key});

  static const List<_DuaEntry> duas = <_DuaEntry>[
    _DuaEntry('دعاء جامع للخير', 'رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ', 'البقرة: ٢٠١', 'القرآن الكريم'),
    _DuaEntry('دعاء العفو والمغفرة', 'رَبَّنَا لَا تُؤَاخِذْنَا إِنْ نَسِينَا أَوْ أَخْطَأْنَا ۚ رَبَّنَا وَلَا تَحْمِلْ عَلَيْنَا إِصْرًا كَمَا حَمَلْتَهُ عَلَى الَّذِينَ مِنْ قَبْلِنَا', 'البقرة: ٢٨٦', 'القرآن الكريم'),
    _DuaEntry('الثبات على الهداية', 'رَبَّنَا لَا تُزِغْ قُلُوبَنَا بَعْدَ إِذْ هَدَيْتَنَا وَهَبْ لَنَا مِنْ لَدُنْكَ رَحْمَةً ۚ إِنَّكَ أَنْتَ الْوَهَّابُ', 'آل عمران: ٨', 'القرآن الكريم'),
    _DuaEntry('دعاء النجاة', 'رَبَّنَا إِنَّنَا آمَنَّا فَاغْفِرْ لَنَا ذُنُوبَنَا وَقِنَا عَذَابَ النَّارِ', 'آل عمران: ١٦', 'القرآن الكريم'),
    _DuaEntry('دعاء صلاح الذرية', 'رَبَّنَا هَبْ لَنَا مِنْ أَزْوَاجِنَا وَذُرِّيَّاتِنَا قُرَّةَ أَعْيُنٍ وَاجْعَلْنَا لِلْمُتَّقِينَ إِمَامًا', 'الفرقان: ٧٤', 'القرآن الكريم'),
    _DuaEntry('دعاء تيسير الأمر', 'رَبِّ اشْرَحْ لِي صَدْرِي ۝ وَيَسِّرْ لِي أَمْرِي', 'طه: ٢٥–٢٦', 'القرآن الكريم'),
    _DuaEntry('دعاء يونس عليه السلام', 'لَا إِلَهَ إِلَّا أَنْتَ سُبْحَانَكَ إِنِّي كُنْتُ مِنَ الظَّالِمِينَ', 'الأنبياء: ٨٧', 'القرآن الكريم'),
    _DuaEntry('دعاء الوالدين والمؤمنين', 'رَبَّنَا اغْفِرْ لِي وَلِوَالِدَيَّ وَلِلْمُؤْمِنِينَ يَوْمَ يَقُومُ الْحِسَابُ', 'إبراهيم: ٤١', 'القرآن الكريم'),
    _DuaEntry('دعاء التوبة', 'رَبَّنَا ظَلَمْنَا أَنْفُسَنَا وَإِنْ لَمْ تَغْفِرْ لَنَا وَتَرْحَمْنَا لَنَكُونَنَّ مِنَ الْخَاسِرِينَ', 'الأعراف: ٢٣', 'القرآن الكريم'),
    _DuaEntry('دعاء قبول العمل', 'رَبَّنَا تَقَبَّلْ مِنَّا ۖ إِنَّكَ أَنْتَ السَّمِيعُ الْعَلِيمُ', 'البقرة: ١٢٧', 'القرآن الكريم'),
    _DuaEntry('طلب العلم', 'رَبِّ زِدْنِي عِلْمًا', 'طه: ١١٤', 'القرآن الكريم'),
    _DuaEntry('دعاء الصبر والثبات', 'رَبَّنَا أَفْرِغْ عَلَيْنَا صَبْرًا وَثَبِّتْ أَقْدَامَنَا وَانْصُرْنَا عَلَى الْقَوْمِ الْكَافِرِينَ', 'البقرة: ٢٥٠', 'القرآن الكريم'),
    _DuaEntry('طلب الهدى والتقى', 'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْهُدَى وَالتُّقَى وَالْعَفَافَ وَالْغِنَى', 'صحيح مسلم', 'من السنة'),
    _DuaEntry('الإعانة على الطاعة', 'اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ وَشُكْرِكَ وَحُسْنِ عِبَادَتِكَ', 'أبو داود والنسائي', 'من السنة'),
    _DuaEntry('الثبات على الدين', 'يَا مُقَلِّبَ الْقُلُوبِ ثَبِّتْ قَلْبِي عَلَى دِينِكَ', 'الترمذي', 'من السنة'),
    _DuaEntry('سؤال العافية', 'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي الدُّنْيَا وَالْآخِرَةِ', 'أبو داود وابن ماجه', 'من السنة'),
    _DuaEntry('دعاء الهم والحزن', 'اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْهَمِّ وَالْحَزَنِ، وَالْعَجْزِ وَالْكَسَلِ، وَالْجُبْنِ وَالْبُخْلِ، وَضَلَعِ الدَّيْنِ وَغَلَبَةِ الرِّجَالِ', 'صحيح البخاري', 'من السنة'),
    _DuaEntry('دعاء المغفرة والرحمة', 'اللَّهُمَّ اغْفِرْ لِي وَارْحَمْنِي وَاهْدِنِي وَعَافِنِي وَارْزُقْنِي', 'صحيح مسلم', 'من السنة'),
    _DuaEntry('دعاء صلاح القلب', 'اللَّهُمَّ آتِ نَفْسِي تَقْوَاهَا وَزَكِّهَا أَنْتَ خَيْرُ مَنْ زَكَّاهَا', 'صحيح مسلم', 'من السنة'),
    _DuaEntry('دعاء الاستعاذة من العجز', 'اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْعَجْزِ وَالْكَسَلِ وَالْجُبْنِ وَالْهَرَمِ وَعَذَابِ الْقَبْرِ', 'صحيح البخاري', 'من السنة'),
  ];

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('الأدعية')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        children: <Widget>[
          Text(
            'أدعية من القرآن الكريم والسنة النبوية',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 14),
          for (final String category in <String>['القرآن الكريم', 'من السنة'])
            ...<Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                child: Text(
                  category == 'القرآن الكريم' ? 'أدعية القرآن الكريم' : 'أدعية من السنة النبوية',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ),
              for (int i = 0; i < duas.length; i++)
                if (duas[i].category == category)
                  Card(
                    margin: const EdgeInsets.only(bottom: 9),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            duas[i].title,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  color: colors.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 9),
                          SelectableText(
                            duas[i].text,
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                  height: 1.9,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'المصدر: ' + duas[i].source,
                            textAlign: TextAlign.end,
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
        ],
      ),
    );
  }
}

class _DuaEntry {
  const _DuaEntry(this.title, this.text, this.source, this.category);
  final String title;
  final String text;
  final String source;
  final String category;
}
