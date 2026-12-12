import 'package:flutter/material.dart';

import 'package:awan/features/islamic_learning/data/learning_content.dart';
import 'package:awan/features/islamic_learning/presentation/widgets/learning_guide_screen.dart';

class PrayerLearningScreen extends StatelessWidget {
  const PrayerLearningScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final LearningCopy copy =
        LearningCopy.forLocale(Localizations.localeOf(context).languageCode);
    return LearningGuideScreen(
      title: copy.text('prayerTitle'),
      intro: copy.text('prayerIntro'),
      steps: copy.prayerSteps,
      note: copy.text('prayerNote'),
      sources: copy.text('prayerSources'),
      guideNote: copy.text('guideNote'),
      icon: Icons.mosque_outlined,
    );
  }
}
