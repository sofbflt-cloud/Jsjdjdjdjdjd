import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/core/services/background_sync_service.dart';
import 'package:awan/core/theme/app_settings_provider.dart';
import 'package:awan/core/theme/app_theme.dart';
import 'package:awan/features/onboarding/presentation/first_run_onboarding.dart';
import 'package:awan/features/prayer_engine/presentation/widgets/pre_prayer_banner.dart';
import 'package:awan/features/updates/domain/entities/update_entities.dart';
import 'package:awan/features/updates/presentation/providers/updates_providers.dart';
import 'package:awan/features/updates/presentation/widgets/update_card.dart';
import 'package:awan/l10n/app_localizations.dart';

/// The root widget (Task 5 of Step 2).
///
/// * `ScreenUtilInit` sits directly above `MaterialApp`, so every screen can
///   size itself against one design canvas (390×844) and elderly mode's larger
///   layout still fits a small phone.
/// * `themeMode` comes from `appSettingsProvider` (the `@riverpod` notifier), so
///   toggling the theme rebuilds exactly one widget subtree.
/// * `_AppFrame` fixes the *direction* from the locale and applies the elderly
///   text scale — the two things Material cannot infer by itself.
class AwanApp extends ConsumerWidget {
  const AwanApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppUiSettings ui = ref.watch(appSettingsProvider);

    return ScreenUtilInit(
      designSize: const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (BuildContext context, Widget? child) => MaterialApp(
        onGenerateTitle: (BuildContext context) =>
            AppLocalizations.of(context).appName,
        debugShowCheckedModeBanner: false,
        themeMode: ui.themeMode,
        theme: AppTheme.lightTheme(),
        darkTheme: AppTheme.darkTheme(),
        locale: Locale(ui.localeCode),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (BuildContext context, Widget? child) =>
            _AppFrame(ui: ui, child: child ?? const SizedBox.shrink()),
        home: const FirstRunGate(),
      ),
    );
  }
}

/// Applies RTL/LTR from the locale and the elderly text scale.
///
/// `Directionality` is set explicitly rather than relying on
/// `MaterialApp.locale` alone: the generated delegate handles it, but the app
/// also renders surface content (prayer names, hijri dates) that must flip with
/// the *interface* language, not with the phone's system language.
class _AppFrame extends ConsumerWidget {
  const _AppFrame({required this.ui, required this.child});

  final AppUiSettings ui;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Directionality(
      textDirection: ui.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: MediaQuery.withClampedTextScaling(
        // Elderly mode's single lever: one scale factor for every widget, so no
        // screen can be missed.
        minScaleFactor: ui.textScale,
        maxScaleFactor: ui.textScale,
        // The hourglass floats above whatever route is on screen: it is mounted
        // here, above the navigator, so it cannot be covered by a pushed page or
        // lost when one is popped. `Align` (inside the banner) keeps the rest of
        // the surface tappable — only the card itself takes touches.
        child: Stack(
          children: <Widget>[
            _Bootstrapper(child: child),
            const PrePrayerBanner(),
          ],
        ),
      ),
    );
  }
}

/// Runs the one-shot start-up work once, after the first frame.
class _Bootstrapper extends ConsumerStatefulWidget {
  const _Bootstrapper({required this.child});

  final Widget child;

  @override
  ConsumerState<_Bootstrapper> createState() => _BootstrapperState();
}

class _BootstrapperState extends ConsumerState<_Bootstrapper> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _start();
      unawaited(_checkForUpdates());
    });
  }

  Future<void> _start() async {
    // Notification channels + cache pruning: never blocks the first frame.
    await ref.read(bootstrapProvider.future).catchError((Object _) {});
    // One-time OS hand-off: the weekly verification job. Registration itself is
    // idempotent, and the job body checks the user's opt-in flag.
    await BackgroundSyncService.registerWeeklyPrayerSync()
        .catchError((Object _) => false);
  }

  /// A lightweight launch check, deliberately detached from first-frame work.
  /// Optional results are cached for six hours; forced updates are rechecked on
  /// every launch until the user completes the Android installation.
  Future<void> _checkForUpdates() async {
    try {
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      const String lastCheckKey = 'app_update_last_successful_auto_check_ms_v1';
      final int now = DateTime.now().millisecondsSinceEpoch;
      final int last = preferences.getInt(lastCheckKey) ?? 0;
      if (now - last < const Duration(hours: 6).inMilliseconds) return;

      await ref.read(updateControllerProvider.notifier).checkNow();
      if (!mounted) return;

      final UpdateCheck? result = ref.read(updateControllerProvider).check;
      if (result == null || result.status == UpdateStatus.failed) return;

      if (!result.isForced) {
        await preferences.setInt(lastCheckKey, now);
      }

      if (!result.hasUpdate || result.release == null || !mounted) return;
      final bool forced = result.isForced;
      await showDialog<void>(
        context: context,
        barrierDismissible: !forced,
        builder: (_) => const _StartupUpdatePrompt(),
      );
    } catch (_) {
      // Update availability is non-critical: offline or malformed metadata
      // must never prevent the normal application from opening.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _StartupUpdatePrompt extends ConsumerWidget {
  const _StartupUpdatePrompt();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final UpdateCheck? result = ref.watch(updateControllerProvider).check;
    final bool forced = result?.isForced ?? false;
    return PopScope(
      canPop: !forced,
      child: AlertDialog(
        title: Text(
          Localizations.localeOf(context).languageCode == 'ar'
              ? (forced ? 'تحديث مطلوب' : 'يتوفر تحديث جديد')
              : (forced ? 'Update required' : 'A new update is available'),
        ),
        content: Text(
          Localizations.localeOf(context).languageCode == 'ar'
              ? 'يتوفر إصدار جديد من التطبيق مع تحسينات وإصلاحات. يمكنك عرض التفاصيل والمتابعة الآن.'
              : 'A new app version is available with improvements and fixes. View the details to continue.',
        ),
        actions: <Widget>[
          if (!forced)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                Localizations.localeOf(context).languageCode == 'ar'
                    ? 'لاحقاً'
                    : 'Later',
              ),
            ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              showDialog<void>(
                context: context,
                barrierDismissible: !forced,
                builder: (_) => const _UpdatePromptDetails(),
              );
            },
            child: Text(
              Localizations.localeOf(context).languageCode == 'ar'
                  ? 'عرض التحديث'
                  : 'View update',
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdatePromptDetails extends ConsumerWidget {
  const _UpdatePromptDetails();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Reuse the same update details, download, verification and installation UI
    // as the About screen. This widget stays deliberately small.
    return const _UpdateDetailsDialogBridge();
  }
}

class _UpdateDetailsDialogBridge extends ConsumerWidget {
  const _UpdateDetailsDialogBridge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AlertDialog(
      content: Text(
        Localizations.localeOf(context).languageCode == 'ar'
            ? 'افتح قسم «حول التطبيق» ثم «تحديث التطبيق» لإدارة تنزيل الإصدار والتحقق منه وتثبيته.'
            : 'Open About → App updates to download, verify and install the new version.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            Localizations.localeOf(context).languageCode == 'ar'
                ? 'حسناً'
                : 'OK',
          ),
        ),
      ],
    );
  }
}
