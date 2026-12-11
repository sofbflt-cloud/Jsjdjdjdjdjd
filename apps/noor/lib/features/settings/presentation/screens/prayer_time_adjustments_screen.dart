import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/core/utils/labels.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/domain/repositories/prayer_repository.dart';
import 'package:awan/features/prayer_engine/presentation/providers/prayer_providers.dart';

class PrayerTimeAdjustmentsScreen extends ConsumerWidget {
  const PrayerTimeAdjustmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final dayAsync = ref.watch(dayPrayerTimesProvider(ref.watch(todayProvider)));
    final today = dayAsync.valueOrNull;
    final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';

    return Scaffold(
      appBar: AppBar(
        title: Text(isArabic ? 'ضبط أوقات الصلاة' : 'Prayer time adjustments'),
        actions: <Widget>[
          TextButton(
            onPressed: () => _resetAll(context, ref),
            child: Text(isArabic ? 'إعادة ضبط' : 'Reset'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.tune),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isArabic
                          ? 'اضبط كل صلاة بشكل مستقل حسب توقيت الجامع القريب منك. القيمة الموجبة تؤخر الوقت، والسالبة تقدّمه. مثال: +6 دقائق للعشاء.'
                          : 'Adjust each prayer independently to match your nearby mosque. Positive values delay the time; negative values bring it earlier. Example: +6 minutes for Isha.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.6),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final PrayerName prayer in PrayerName.obligatory)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Row(
                  children: <Widget>[
                    Expanded(child: Text(_label(context, prayer))),
                    if (today != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          formatClock(today.timeOf(prayer), settings.localeCode),
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w900,
                                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                              ),
                        ),
                      ),
                  ],
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (today != null)
                      Text(
                        (isArabic ? 'قبل التعديل: ' : 'Before adjustment: ') +
                        formatClock(
                          today.timeOf(prayer).subtract(
                            Duration(minutes: settings.adjustmentFor(prayer.key)),
                          ),
                          settings.localeCode,
                        ),
                      )
                    else
                      Text(isArabic ? 'جارٍ حساب وقت الصلاة...' : 'Calculating prayer time...'),
                    Text(
                      (isArabic ? 'بعد التعديل: ' : 'Adjusted by: ') +
                      _offsetLabel(settings.adjustmentFor(prayer.key), isArabic),
                    ),
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      tooltip: isArabic ? 'تقديم دقيقة' : 'Move one minute earlier',
                      onPressed: settings.adjustmentFor(prayer.key) <= -60
                          ? null
                          : () => _setOffset(
                                context,
                                ref,
                                prayer,
                                settings.adjustmentFor(prayer.key) - 1,
                              ),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    SizedBox(
                      width: 48,
                      child: Text(
                        _signed(settings.adjustmentFor(prayer.key)),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
                    IconButton(
                      tooltip: isArabic ? 'تأخير دقيقة' : 'Delay one minute',
                      onPressed: settings.adjustmentFor(prayer.key) >= 60
                          ? null
                          : () => _setOffset(
                                context,
                                ref,
                                prayer,
                                settings.adjustmentFor(prayer.key) + 1,
                              ),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _label(BuildContext context, PrayerName prayer) {
    final l10n = context.l10n;
    return switch (prayer) {
      PrayerName.fajr => l10n.fajr,
      PrayerName.dhuhr => l10n.dhuhr,
      PrayerName.asr => l10n.asr,
      PrayerName.maghrib => l10n.maghrib,
      PrayerName.isha => l10n.isha,
      PrayerName.sunrise => l10n.sunrise,
    };
  }

  String _signed(int value) => value > 0 ? '+$value' : '$value';

  String _offsetLabel(int value, bool isArabic) {
    if (value == 0) return isArabic ? 'بدون تعديل' : 'No adjustment';
    final String amount = value.abs().toString();
    if (isArabic) {
      return value > 0 ? 'تأخير $amount دقيقة' : 'تقديم $amount دقيقة';
    }
    return value > 0 ? 'Delayed by $amount min' : 'Advanced by $amount min';
  }

  Future<void> _setOffset(
    BuildContext context,
    WidgetRef ref,
    PrayerName prayer,
    int value,
  ) async {
    await ref.read(settingsControllerProvider.notifier).setAdjustment(
          prayer.key,
          value.clamp(-60, 60),
        );
    await _rearm(context, ref);
  }

  Future<void> _resetAll(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(settingsControllerProvider.notifier);
    for (final PrayerName prayer in PrayerName.obligatory) {
      await controller.setAdjustment(prayer.key, 0);
    }
    await _rearm(context, ref);
  }

  Future<void> _rearm(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(settingsProvider);
    final PrayerRepository repository = ref.read(prayerRepositoryProvider);
    if (settings.isAdhanEnabled) {
      await repository.scheduleNotifications(
        days: AppConstants.notificationDaysAhead,
      );
    }
    if (settings.isAutoSilentEnabled) {
      await repository.scheduleSilence(days: AppConstants.notificationDaysAhead);
    }
    await repository.refreshLockScreenCard();
    ref.invalidate(pendingAdhanCountProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            Localizations.localeOf(context).languageCode == 'ar'
                ? 'تم تحديث مواقيت الصلاة والتنبيهات'
                : 'Prayer times and alerts updated',
          ),
        ),
      );
    }
  }
}
