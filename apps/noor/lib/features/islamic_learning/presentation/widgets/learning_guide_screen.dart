import 'package:flutter/material.dart';

import 'package:awan/features/islamic_learning/data/learning_content.dart';

class LearningGuideScreen extends StatelessWidget {
  const LearningGuideScreen({
    super.key,
    required this.title,
    required this.intro,
    required this.steps,
    required this.note,
    required this.sources,
    required this.guideNote,
    required this.icon,
  });

  final String title;
  final String intro;
  final List<LearningStep> steps;
  final String note;
  final String sources;
  final String guideNote;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final LearningCopy copy =
        LearningCopy.forLocale(Localizations.localeOf(context).languageCode);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: <Widget>[
          Card(
            color: scheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(icon, size: 34, color: scheme.onPrimaryContainer),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      intro,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        height: 1.55,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(copy.text('steps'), style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          for (int index = 0; index < steps.length; index++)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer,
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Icon(steps[index].icon, size: 19, color: scheme.primary),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  steps[index].title,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Text(
                            steps[index].description,
                            style: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 6),
          _InfoCard(
            title: copy.text('practicalNote'),
            body: note,
            icon: Icons.info_outline,
          ),
          const SizedBox(height: 10),
          _InfoCard(
            title: copy.text('sources'),
            body: sources,
            icon: Icons.menu_book_outlined,
          ),
          const SizedBox(height: 12),
          Text(
            guideNote,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.title,
    required this.body,
    required this.icon,
  });

  final String title;
  final String body;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: Theme.of(context).textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(body, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5)),
          ],
        ),
      ),
    );
  }
}
