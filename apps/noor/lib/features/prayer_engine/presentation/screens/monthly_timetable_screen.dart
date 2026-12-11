import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/core/theme/app_settings_provider.dart';
import 'package:awan/core/utils/date_x.dart';
import 'package:awan/core/utils/labels.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/presentation/providers/prayer_providers.dart';
import 'package:awan/l10n/app_localizations.dart';

/// A whole month at a glance.
///
/// The month is computed **off the UI isolate** (`computeMonthInIsolate`) and
/// then cached per day by Isar, so paging through months stays smooth and works
/// with no network at all. [embedded] keeps it usable as a tab (no back button)
/// and as a pushed route.
class MonthlyTimetableScreen extends ConsumerStatefulWidget {
  const MonthlyTimetableScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<MonthlyTimetableScreen> createState() =>
      _MonthlyTimetableScreenState();
}

class _MonthlyTimetableScreenState
    extends ConsumerState<MonthlyTimetableScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _shift(int months) => setState(() {
        _month = DateTime(_month.year, _month.month + months);
      });

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final AppUiSettings ui = ref.watch(appSettingsProvider);
    final AsyncValue<List<DayPrayerTimes>> month =
        ref.watch(monthPrayerTimesProvider(_month));

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Text(l10n.monthlyTimetable),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.yesterday,
            onPressed: () => _shift(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: l10n.tomorrow,
            onPressed: () => _shift(1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: <Widget>[
                Text(
                  '${monthName(_month.month, ui.localeCode)} ${_month.year}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Spacer(),
                Text(
                  ui.localeCode == 'ar'
                      ? ref.watch(settingsProvider).cityAr
                      : ref.watch(settingsProvider).cityEn,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: month.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (Object error, StackTrace _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('$error', textAlign: TextAlign.center),
                ),
              ),
              data: (List<DayPrayerTimes> days) => _MonthTable(
                days: days,
                localeCode: ui.localeCode,
                elderly: ui.isElderlyMode,
              ),
            ),
          ),
        ],
      ),
    );
  }
}


class _MonthTable extends StatelessWidget {
  const _MonthTable({
    required this.days,
    required this.localeCode,
    required this.elderly,
  });

  final List<DayPrayerTimes> days;
  final String localeCode;
  final bool elderly;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DateTime today = DateTime.now();

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int columns = constraints.maxWidth >= 760 ? 3 : 2;
        const double horizontalPadding = 16;
        const double gap = 8;
        final double itemWidth =
            (constraints.maxWidth - horizontalPadding * 2 - gap * (columns - 1)) /
                columns;

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          itemCount: days.length,
          separatorBuilder: (BuildContext context, int index) =>
              const SizedBox(height: 10),
          itemBuilder: (BuildContext context, int index) {
            final DayPrayerTimes day = days[index];
            final bool isToday = _isSameDay(day.date, today);

            return Card(
              margin: EdgeInsets.zero,
              elevation: isToday ? 2 : 0,
              color: isToday ? scheme.primaryContainer.withOpacity(0.36) : null,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: isToday
                      ? scheme.primary.withOpacity(0.45)
                      : scheme.outlineVariant.withOpacity(0.65),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isToday
                                ? scheme.primary
                                : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            day.date.day.toString(),
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: isToday ? scheme.onPrimary : scheme.onSurface,
                                  fontWeight: FontWeight.w900,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                weekdayName(day.date, localeCode),
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              Text(
                                "${day.date.day}/${day.date.month}/${day.date.year}",
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        if (isToday)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              localeCode == 'ar' ? 'اليوم' : 'Today',
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: scheme.onPrimary,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: <Widget>[
                        for (final PrayerName prayer in PrayerName.values)
                          SizedBox(
                            width: itemWidth,
                            child: _PrayerTimeTile(
                              label: prayerLabel(context.l10n, prayer),
                              time: formatClock(day.timeOf(prayer), localeCode),
                              elderly: elderly,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _PrayerTimeTile extends StatelessWidget {
  const _PrayerTimeTile({
    required this.label,
    required this.time,
    required this.elderly,
  });

  final String label;
  final String time;
  final bool elderly;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withOpacity(0.48),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontSize: elderly ? 13 : null,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            time,
            textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: elderly ? 15 : null,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                ),
          ),
        ],
      ),
    );
  }
}
