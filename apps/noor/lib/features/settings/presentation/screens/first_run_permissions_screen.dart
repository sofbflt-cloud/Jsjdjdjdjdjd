import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/core/services/audio_manager_service.dart';
import 'package:awan/core/settings/settings_controller.dart';

/// One place to review and open every permission used by prayer alerts or an
/// optional feature. The user chooses each system permission explicitly.
class FirstRunPermissionsScreen extends ConsumerStatefulWidget {
  const FirstRunPermissionsScreen({super.key});

  @override
  ConsumerState<FirstRunPermissionsScreen> createState() =>
      _FirstRunPermissionsScreenState();
}

class _FirstRunPermissionsScreenState
    extends ConsumerState<FirstRunPermissionsScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _permissionsChannel =
      MethodChannel('awan/permissions');
  static const MethodChannel _focusChannel =
      MethodChannel('muslim/prayer_focus');
  static const MethodChannel _locationChannel = MethodChannel('awan/location');
  static const MethodChannel _calendarChannel = MethodChannel('awan/calendar');

  final Map<String, bool?> _granted = <String, bool?>{};
  bool _refreshing = false;
  bool _finishing = false;

  bool get _isArabic {
    final String code = Localizations.localeOf(context).languageCode;
    return code == 'ar' || code == 'ur';
  }

  String _text(String ar, String en) => _isArabic ? ar : en;

  List<_PermissionInfo> get _items => <_PermissionInfo>[
        _PermissionInfo(
          id: 'notifications',
          icon: Icons.notifications_active_outlined,
          titleAr: 'الإشعارات',
          titleEn: 'Notifications',
          descAr: 'لعرض أذان الصلاة والتنبيهات على الهاتف.',
          descEn: 'Shows prayer adhans and reminders on your phone.',
          important: true,
        ),
        _PermissionInfo(
          id: 'location',
          icon: Icons.location_on_outlined,
          titleAr: 'الموقع الجغرافي',
          titleEn: 'Location',
          descAr: 'لحساب مواقيت الصلاة وفق مدينتك.',
          descEn: 'Calculates prayer times for your current city.',
          important: true,
        ),
        _PermissionInfo(
          id: 'exact',
          icon: Icons.alarm_on_outlined,
          titleAr: 'المنبّهات الدقيقة',
          titleEn: 'Exact alarms',
          descAr: 'لإطلاق الأذان في الوقت المحدد قدر الإمكان.',
          descEn: 'Allows prayer alerts to ring at their scheduled time.',
          important: true,
        ),
        _PermissionInfo(
          id: 'fullscreen',
          icon: Icons.open_in_full_rounded,
          titleAr: 'تنبيه الأذان بملء الشاشة',
          titleEn: 'Full-screen adhan alerts',
          descAr: 'يسمح للنظام بعرض تنبيه الصلاة بملء الشاشة عندما يسمح إصدار Android بذلك.',
          descEn: 'Allows Android to display a full-screen prayer alert when supported.',
        ),
        _PermissionInfo(
          id: 'overlay',
          icon: Icons.layers_outlined,
          titleAr: 'الظهور فوق التطبيقات',
          titleEn: 'Display over other apps',
          descAr: 'لإظهار شاشة متابعة الصلاة فوق التطبيقات الأخرى.',
          descEn: 'Allows the prayer-focus screen to appear above other apps.',
        ),
        _PermissionInfo(
          id: 'battery',
          icon: Icons.battery_saver_outlined,
          titleAr: 'السماح بالعمل دون تقييد البطارية',
          titleEn: 'Battery optimization',
          descAr: 'يقلل احتمال تأخير التنبيهات بسبب توفير الطاقة.',
          descEn: 'Reduces the chance that battery restrictions delay prayer alerts.',
        ),
        _PermissionInfo(
          id: 'dnd',
          icon: Icons.do_not_disturb_on_outlined,
          titleAr: 'وصول عدم الإزعاج',
          titleEn: 'Do Not Disturb access',
          descAr: 'اختياري لكتم الهاتف تلقائياً حول مواقيت الصلاة.',
          descEn: 'Optional; used only for automatic silent mode around prayer times.',
        ),
        _PermissionInfo(
          id: 'calendar',
          icon: Icons.calendar_month_outlined,
          titleAr: 'التقويم',
          titleEn: 'Calendar',
          descAr: 'اختياري لإضافة مواقيت الصلاة إلى تقويم هاتفك.',
          descEn: 'Optional; adds prayer blocks to your phone calendar.',
        ),
        _PermissionInfo(
          id: 'microphone',
          icon: Icons.mic_none_outlined,
          titleAr: 'الميكروفون',
          titleEn: 'Microphone',
          descAr: 'اختياري لفحص التلاوة الصوتي داخل التطبيق.',
          descEn: 'Optional; used by the in-app recitation checker.',
        ),
      ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshStatuses();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatuses();
    }
  }

  Future<bool> _boolCall(
    MethodChannel channel,
    String method, {
    bool fallback = false,
  }) async {
    try {
      return await channel.invokeMethod<bool>(method) ?? fallback;
    } catch (_) {
      return fallback;
    }
  }

  Future<void> _refreshStatuses() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final AudioManagerService audio =
          ref.read(audioManagerServiceProvider);
      final List<bool> values = await Future.wait<bool>(<Future<bool>>[
        _boolCall(_permissionsChannel, 'notificationsAllowed'),
        _boolCall(_locationChannel, 'hasPermission'),
        audio.hasExactAlarmAccess(),
        _boolCall(_permissionsChannel, 'fullScreenIntentAllowed',
            fallback: true),
        _boolCall(_focusChannel, 'overlayAllowed'),
        _boolCall(_focusChannel, 'batteryOptimizationExempt',
            fallback: true),
        audio.hasPolicyAccess(),
        _boolCall(_calendarChannel, 'hasPermission'),
        Permission.microphone.status.then(
          (PermissionStatus status) => status.isGranted,
        ),
      ]);
      if (!mounted) return;
      setState(() {
        const List<String> ids = <String>[
          'notifications',
          'location',
          'exact',
          'fullscreen',
          'overlay',
          'battery',
          'dnd',
          'calendar',
          'microphone',
        ];
        for (int index = 0; index < ids.length; index++) {
          _granted[ids[index]] = values[index];
        }
      });
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _openPermission(String id) async {
    try {
      if (id == 'notifications') {
        await _permissionsChannel.invokeMethod<void>(
          'openNotificationSettings',
        );
      } else if (id == 'location') {
        final PermissionStatus status =
            await Permission.locationWhenInUse.request();
        if (status.isGranted) {
          try {
            await ref.read(locationActionProvider.notifier).detect();
          } catch (_) {}
        } else if (status.isPermanentlyDenied || status.isRestricted) {
          await openAppSettings();
        }
      } else if (id == 'exact') {
        await _permissionsChannel.invokeMethod<void>(
          'openExactAlarmSettings',
        );
      } else if (id == 'fullscreen') {
        await _permissionsChannel.invokeMethod<void>(
          'openFullScreenSettings',
        );
      } else if (id == 'overlay') {
        await _focusChannel.invokeMethod<void>('openOverlaySettings');
      } else if (id == 'battery') {
        await _focusChannel.invokeMethod<void>(
          'openBatteryOptimizationSettings',
        );
      } else if (id == 'dnd') {
        await ref.read(audioManagerServiceProvider).openPolicySettings();
      } else if (id == 'calendar') {
        await _calendarChannel.invokeMethod<bool>('requestPermission');
      } else if (id == 'microphone') {
        final PermissionStatus status = await Permission.microphone.request();
        if (status.isPermanentlyDenied || status.isRestricted) {
          await openAppSettings();
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _text(
                'تعذّر فتح صفحة الإذن. يمكنك إدارة الأذونات من إعدادات الهاتف.',
                'Could not open that permission page. You can manage it in phone settings.',
              ),
            ),
          ),
        );
      }
    }
    await _refreshStatuses();
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    final controller = ref.read(settingsControllerProvider.notifier);
    if (_granted['notifications'] != true) {
      await controller.setNotificationsEnabled(false);
    }
    await controller.setPermissionsSetupSeen(true);
    await controller.setOnboardingSeen(true);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  int get _enabledCount =>
      _granted.values.where((bool? value) => value == true).length;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<_PermissionInfo> items = _items;

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(_text('إعداد أذونات التطبيق', 'App permissions')),
          actions: <Widget>[
            IconButton(
              tooltip: _text('تحديث الحالة', 'Refresh status'),
              onPressed: _refreshStatuses,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: <Widget>[
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refreshStatuses,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                    children: <Widget>[
                      Card(
                        color: scheme.primaryContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Icon(
                                Icons.security_outlined,
                                size: 34,
                                color: scheme.onPrimaryContainer,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _text(
                                  'جهّز التطبيق للأذان ومزاياه',
                                  'Set up prayer alerts and app features',
                                ),
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: scheme.onPrimaryContainer,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _text(
                                  'هذه صفحة واحدة تجمع أذونات الهاتف. اضغط على أي عنصر لفتح صفحة الإعداد المناسبة، ثم ارجع لتحديث حالته. الأذونات الاختيارية لا تمنعك من استخدام التطبيق.',
                                  'This page gathers the phone permissions. Tap any item to open its Android settings page, then return to refresh its status. Optional permissions do not block app use.',
                                ),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onPrimaryContainer,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      _text('حالة الأذونات', 'Permission status'),
                                      style: theme.textTheme.titleMedium,
                                    ),
                                  ),
                                  Text(
                                    '$_enabledCount / ' + items.length.toString(),
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              LinearProgressIndicator(
                                value: items.isEmpty
                                    ? 0
                                    : _enabledCount / items.length,
                                minHeight: 7,
                              ),
                              const SizedBox(height: 7),
                              Text(
                                _text(
                                  'تُحدّث الحالة تلقائياً عند الرجوع من إعدادات الهاتف.',
                                  'Status refreshes automatically when you return from phone settings.',
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final _PermissionInfo info in items)
                        _PermissionTile(
                          info: info,
                          granted: _granted[info.id],
                          isArabic: _isArabic,
                          onTap: () => _openPermission(info.id),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: _finishing ? null : _finish,
                    icon: _finishing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: Text(_text('حفظ ومتابعة', 'Save and continue')),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PermissionInfo {
  const _PermissionInfo({
    required this.id,
    required this.icon,
    required this.titleAr,
    required this.titleEn,
    required this.descAr,
    required this.descEn,
    this.important = false,
  });

  final String id;
  final IconData icon;
  final String titleAr;
  final String titleEn;
  final String descAr;
  final String descEn;
  final bool important;
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.info,
    required this.granted,
    required this.isArabic,
    required this.onTap,
  });

  final _PermissionInfo info;
  final bool? granted;
  final bool isArabic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool active = granted == true;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: <Widget>[
              CircleAvatar(
                backgroundColor: active
                    ? scheme.primaryContainer
                    : scheme.secondaryContainer,
                foregroundColor: active
                    ? scheme.onPrimaryContainer
                    : scheme.onSecondaryContainer,
                child: Icon(info.icon),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      isArabic ? info.titleAr : info.titleEn,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isArabic ? info.descAr : info.descEn,
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.4,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: <Widget>[
                        Icon(
                          active ? Icons.check_circle : Icons.info_outline,
                          size: 14,
                          color: active ? scheme.primary : scheme.tertiary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          active
                              ? (isArabic ? 'مفعّل' : 'Enabled')
                              : (info.important
                                  ? (isArabic ? 'مهم للأذان' : 'Important for adhan')
                                  : (isArabic ? 'اختياري' : 'Optional')),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: active ? scheme.primary : scheme.tertiary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
