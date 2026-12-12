import 'package:flutter/material.dart';
import 'package:hijri/hijri_calendar.dart';

import 'package:awan/core/utils/date_x.dart';
import 'package:awan/features/islamic_learning/data/learning_content.dart';

class FastingScreen extends StatelessWidget {
  const FastingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final String locale = Localizations.localeOf(context).languageCode;
    final LearningCopy copy = LearningCopy.forLocale(locale);
    final List<_FastingEvent> events = _upcomingEvents();
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final MaterialLocalizations dates = MaterialLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(copy.text('fastingTitle'))),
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
                  Icon(Icons.nights_stay_outlined, size: 34, color: scheme.onPrimaryContainer),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      copy.text('fastingIntro'),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _InfoCard(icon: Icons.nightlight_round, title: copy.text('ramadan'), body: copy.text('ramadanDesc')),
          _InfoCard(icon: Icons.event_repeat_outlined, title: copy.text('monday'), body: copy.text('mondayDesc')),
          _InfoCard(icon: Icons.brightness_5_outlined, title: copy.text('white'), body: copy.text('whiteDesc')),
          _InfoCard(icon: Icons.wb_sunny_outlined, title: copy.text('arafa'), body: copy.text('arafaDesc')),
          _InfoCard(icon: Icons.nightlight_outlined, title: copy.text('ashura'), body: copy.text('ashuraDesc')),
          _InfoCard(icon: Icons.auto_awesome_outlined, title: copy.text('shawwal'), body: copy.text('shawwalDesc')),
          const SizedBox(height: 12),
          Text(copy.text('upcoming'), style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          for (final _FastingEvent event in events)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: scheme.secondaryContainer,
                  foregroundColor: scheme.onSecondaryContainer,
                  child: const Icon(Icons.event_available_outlined),
                ),
                title: Text(event.labels.map(copy.text).join(' · ')),
                subtitle: Text(
                  '${dates.formatMediumDate(event.date)}  •  ${hijriLabel(event.date, localeCode: locale)}',
                ),
              ),
            ),
          Card(
            color: scheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(copy.text('calendarHint'), style: theme.textTheme.bodySmall?.copyWith(height: 1.45)),
            ),
          ),
          const SizedBox(height: 16),
          Text(copy.text('adhkar'), style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          _DuaCard(title: copy.text('iftar'), arabic: copy.text('iftarText'), explanation: copy.text('iftarMeaning')),
          _DuaCard(title: copy.text('anger'), arabic: copy.text('angerText'), explanation: copy.text('angerMeaning')),
          const SizedBox(height: 12),
          _InfoCard(icon: Icons.do_not_disturb_alt_outlined, title: copy.text('forbidden'), body: copy.text('forbiddenDesc')),
          const SizedBox(height: 12),
          Text(copy.text('fastingSources'), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5)),
          const SizedBox(height: 8),
          Text(copy.text('guideNote'), textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }

  static List<_FastingEvent> _upcomingEvents() {
    final DateTime now = DateTime.now();
    final DateTime start = DateTime(now.year, now.month, now.day);
    final Map<DateTime, Set<String>> events = <DateTime, Set<String>>{};

    void add(DateTime date, String label) {
      final DateTime key = DateTime(date.year, date.month, date.day);
      events.putIfAbsent(key, () => <String>{}).add(label);
    }

    // The Hijri package supplies an estimated calendar. A visible disclaimer
    // explains that local moon sighting can move dates by one day.
    for (int offset = 0; offset < 180; offset++) {
      final DateTime date = start.add(Duration(days: offset));
      final HijriCalendar hijri = HijriCalendar.fromDate(date);
      if (date.weekday == DateTime.monday) add(date, 'eventMonday');
      if (date.weekday == DateTime.thursday) add(date, 'eventThursday');
      if (hijri.hDay >= 13 && hijri.hDay <= 15) add(date, 'eventWhite');
      if (hijri.hMonth == 12 && hijri.hDay == 9) add(date, 'eventArafa');
      if (hijri.hMonth == 1 && hijri.hDay == 10) add(date, 'eventAshura');
    }

    final List<_FastingEvent> result = events.entries
        .map((entry) => _FastingEvent(date: entry.key, labels: entry.value.toList()))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return result.take(16).toList();
  }
}

class _FastingEvent {
  const _FastingEvent({required this.date, required this.labels});
  final DateTime date;
  final List<String> labels;
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, color: scheme.primary, size: 23),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 5),
                  Text(body, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.45)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DuaCard extends StatelessWidget {
  const _DuaCard({required this.title, required this.arabic, required this.explanation});
  final String title;
  final String arabic;
  final String explanation;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            Text(
              arabic,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                height: 1.8,
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(explanation, style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.45)),
          ],
        ),
      ),
    );
  }
}
