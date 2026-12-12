import 'package:flutter/material.dart';

import 'package:awan/features/islamic_learning/data/learning_content.dart';
import 'package:awan/features/islamic_learning/presentation/widgets/learning_guide_screen.dart';

class WuduLearningScreen extends StatelessWidget {
  const WuduLearningScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final LearningCopy copy =
        LearningCopy.forLocale(Localizations.localeOf(context).languageCode);
    return LearningGuideScreen(
      title: copy.text('wuduTitle'),
      intro: copy.text('wuduIntro'),
      steps: copy.wuduSteps,
      note: copy.text('wuduNote'),
      sources: copy.text('wuduSources'),
      guideNote: copy.text('guideNote'),
      icon: Icons.water_drop_outlined,
    );
  }
}
