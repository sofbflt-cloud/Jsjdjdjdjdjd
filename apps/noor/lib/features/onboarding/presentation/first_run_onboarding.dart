import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/features/adhkar/data/adhkar_reminders.dart';
import 'package:awan/features/shell/presentation/app_shell.dart';

/// A versioned completion key lets existing installs see this improved
/// first-run experience once, even if an older release used onboardingSeen.
const String _firstRunCompletedKey = 'first_run_experience_completed_v1';

class FirstRunGate extends ConsumerStatefulWidget {
  const FirstRunGate({super.key});

  @override
  ConsumerState<FirstRunGate> createState() => _FirstRunGateState();
}

class _FirstRunGateState extends ConsumerState<FirstRunGate> {
  bool? _completed;

  @override
  void initState() {
    super.initState();
    _loadCompletion();
  }

  Future<void> _loadCompletion() async {
    final bool completed = ref
            .read(sharedPreferencesProvider)
            .getBool(_firstRunCompletedKey) ??
        false;
    if (mounted) setState(() => _completed = completed);
  }

  Future<void> _complete() async {
    await ref.read(settingsControllerProvider.notifier).mutate(
          (current) => current.copyWith(onboardingSeen: true),
        );
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_firstRunCompletedKey, true);
    if (mounted) setState(() => _completed = true);
  }

  @override
  Widget build(BuildContext context) {
    final bool? completed = _completed;
    if (completed == null) {
      return const Scaffold(
        backgroundColor: Color(0xFFF6F3EA),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF20564C)),
        ),
      );
    }
    if (completed) return const AppShell();
    return FirstRunOnboarding(onCompleted: _complete);
  }
}

class FirstRunOnboarding extends ConsumerStatefulWidget {
  const FirstRunOnboarding({required this.onCompleted, super.key});

  final Future<void> Function() onCompleted;

  @override
  ConsumerState<FirstRunOnboarding> createState() =>
      _FirstRunOnboardingState();
}

class _FirstRunOnboardingState extends ConsumerState<FirstRunOnboarding>
    with WidgetsBindingObserver {
  static const Color _green = Color(0xFF20564C);
  static const Color _gold = Color(0xFFC59A4A);
  static const Color _paper = Color(0xFFF6F3EA);

  final PageController _pageController = PageController();
  int _page = 0;
  bool _busy = false;
  bool _notificationsGranted = false;
  bool _locationGranted = false;
  bool _locationEnabled = false;
  bool _exactAlarmGranted = false;
  bool _fullScreenGranted = false;
  bool _batteryExempt = false;
  int _alarmVolume = 1;
  int _alarmMaxVolume = 1;
  bool _dndActive = false;
  bool _dndAllowsAlarms = true;
  String? _statusMessage;

  static const int _introPages = 3;
  int get _pageCount => _introPages + 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshPermissions());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPermissions();
    }
  }

  Future<void> _refreshPermissions() async {
    if (!mounted) return;
    try {
      final location = ref.read(locationServiceProvider);
      final bool locationGranted = await Permission.locationWhenInUse.isGranted;
      final bool locationEnabled = await location.isServiceEnabled();

      bool notifications = false;
      bool exactAlarm = true;
      bool fullScreen = true;
      bool battery = true;
      if (Platform.isAndroid) {
        final status = await ref
            .read(notificationServiceProvider)
            .readAndroidPermissionStatus();
        notifications = status['notifications'] ?? false;
        exactAlarm = status['exactAlarm'] ?? false;
        fullScreen = status['fullScreen'] ?? false;
        battery = status['batteryExempt'] ?? false;
        final audioStatus = await ref
            .read(notificationServiceProvider)
            .readAdhanAudioStatus();
        _alarmVolume = (audioStatus['alarmVolume'] as num?)?.toInt() ?? 0;
        _alarmMaxVolume =
            (audioStatus['alarmMaxVolume'] as num?)?.toInt() ?? 0;
        _dndActive = audioStatus['dndActive'] == true;
        _dndAllowsAlarms = audioStatus['dndAllowsAlarms'] == true;
      } else {
        notifications = await Permission.notification.isGranted;
        exactAlarm = true;
        fullScreen = true;
        battery = true;
        _alarmVolume = 1;
        _alarmMaxVolume = 1;
        _dndActive = false;
        _dndAllowsAlarms = true;
      }

      if (!mounted) return;
      setState(() {
        _notificationsGranted = notifications;
        _locationGranted = locationGranted;
        _locationEnabled = locationEnabled;
        _exactAlarmGranted = exactAlarm;
        _fullScreenGranted = fullScreen;
        _batteryExempt = battery;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _statusMessage =
          'تعذّر قراءة حالة بعض الأذونات. افتح إعدادات التطبيق ثم أعد المحاولة.');
    }
  }

  Future<void> _runPermissionAction(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      await action();
      await _refreshPermissions();
    } catch (_) {
      if (mounted) {
        setState(() => _statusMessage =
            'لم يكتمل طلب الإذن. راجع إعدادات الجهاز ثم حاول مجددًا.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestNotifications() async {
    final bool granted =
        await ref.read(notificationServiceProvider).requestPermissions();
    if (!granted && mounted) {
      setState(() => _statusMessage =
          'فعّل الإشعارات من إعدادات التطبيق حتى تصلك تنبيهات الصلاة.');
    }
  }

  Future<void> _requestLocation() async {
    PermissionStatus status = await Permission.locationWhenInUse.status;
    if (!status.isGranted) {
      status = await Permission.locationWhenInUse.request();
    }
    if (status.isGranted) {
      final location = ref.read(locationServiceProvider);
      if (!await location.isServiceEnabled()) {
        await location.openLocationSettings();
        return;
      }
      await ref.read(locationActionProvider.notifier).detect();
      return;
    }
    if (status.isPermanentlyDenied || status.isRestricted) {
      await openAppSettings();
    } else if (mounted) {
      setState(() => _statusMessage =
          'يحتاج رفيقك إلى إذن الموقع أثناء الاستخدام لحساب مواقيت الصلاة لمكانك.');
    }
  }

  Future<void> _requestAdhanAccess() async {
    if (!Platform.isAndroid) return;
    await ref.read(notificationServiceProvider).requestAdhanBackgroundAccess();
  }

  Future<void> _openBatterySettings() async {
    await ref.read(notificationServiceProvider).openBatteryOptimizationSettings();
  }

  Future<void> _activateRequiredPermissions() async {
    await _runPermissionAction(() async {
      if (!_notificationsGranted) await _requestNotifications();
      if (!_locationGranted || !_locationEnabled) await _requestLocation();
      if (Platform.isAndroid &&
          (!_exactAlarmGranted || !_fullScreenGranted)) {
        await _requestAdhanAccess();
      }
      if (Platform.isAndroid && _alarmVolume <= 0) {
        await ref.read(notificationServiceProvider).openAdhanSoundSettings();
      }
      if (Platform.isAndroid && _dndActive && !_dndAllowsAlarms) {
        await ref.read(notificationServiceProvider).openAdhanDndSettings();
      }
    });
  }

  Future<void> _finish() async {
    await _refreshPermissions();
    if (!_notificationsGranted) {
      setState(() => _statusMessage =
          'الإشعارات مطلوبة لتفعيل تنبيهات الصلاة. فعّلها ثم تابع.');
      return;
    }
    if (!_locationGranted || !_locationEnabled) {
      setState(() => _statusMessage = !_locationGranted
          ? 'إذن الموقع مطلوب لضبط مواقيت الصلاة حسب موقعك.'
          : 'خدمة الموقع متوقفة. فعّلها من إعدادات الجهاز ثم تابع.');
      return;
    }
    if (Platform.isAndroid && (!_exactAlarmGranted || !_fullScreenGranted)) {
      setState(() => _statusMessage =
          'فعّل المنبّه الدقيق وملء الشاشة حتى يعمل الأذان بوقته وتظهر شاشة الأذان.');
      return;
    }
    if (Platform.isAndroid && _alarmVolume <= 0) {
      setState(() => _statusMessage =
          'صوت المنبّه مكتوم. ارفع مستوى صوت المنبّه من إعدادات الصوت ثم أعد المحاولة.');
      return;
    }
    if (Platform.isAndroid && _dndActive && !_dndAllowsAlarms) {
      setState(() => _statusMessage =
          'وضع عدم الإزعاج يمنع أصوات المنبّهات. اسمح بالمنبّهات من إعدادات عدم الإزعاج.');
      return;
    }

    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final notifications = ref.read(notificationServiceProvider);
      await notifications.enableCommunityReminders();
      await AdhkarReminders().enableDefaultsForFirstRun();
      await ref.read(settingsControllerProvider.notifier).mutate(
            (current) => current.copyWith(
              notificationsEnabled: true,
              salawatReminderEnabled: true,
            ),
          );
      await widget.onCompleted();
    } catch (_) {
      if (mounted) {
        setState(() => _statusMessage =
            'تم تفعيل الأذونات، لكن تعذّر حفظ إعدادات التنبيهات. أعد المحاولة.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _next() {
    if (_page >= _pageCount - 1) return;
    setState(() => _page++);
    _pageController.animateToPage(
      _page,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _back() {
    if (_page <= 0 || _busy) return;
    setState(() => _page--);
    _pageController.animateToPage(
      _page,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bool isPermissionsPage = _page == _pageCount - 1;
    return Scaffold(
      backgroundColor: _paper,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
              child: Row(
                children: <Widget>[
                  if (_page > 0)
                    IconButton(
                      tooltip: 'رجوع',
                      onPressed: _busy ? null : _back,
                      icon: const Icon(Icons.arrow_back_rounded),
                    )
                  else
                    const SizedBox(width: 48),
                  const Spacer(),
                  Text(
                    'رفيقك',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: _green,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${_page + 1} / $_pageCount',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: _green.withValues(alpha: 0.75),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  value: (_page + 1) / _pageCount,
                  minHeight: 5,
                  backgroundColor: _green.withValues(alpha: 0.10),
                  color: _gold,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: <Widget>[
                  _introPage(
                    icon: Icons.access_time_filled_rounded,
                    eyebrow: 'صلاتك في وقتها',
                    title: 'مواقيت دقيقة وتنبيهات موثوقة',
                    description:
                        'تابع أوقات الصلوات حسب موقعك، واعرف الصلاة القادمة، واضبط الأذان والتنبيهات بالطريقة التي تناسبك.',
                    points: const <String>[
                      'تحديد الموقع وحساب المواقيت تلقائيًا',
                      'تنبيهات للصلاة والتذكير قبل الأذان',
                      'اتجاه القبلة والجدول الشهري',
                    ],
                  ),
                  _introPage(
                    icon: Icons.menu_book_rounded,
                    eyebrow: 'رفيق قراءتك',
                    title: 'القرآن الكريم بين يديك',
                    description:
                        'اقرأ وتدبّر واحفظ موضع تقدمك، مع أدوات قراءة واضحة ومصحف ورش وصفحات مصوّرة.',
                    points: const <String>[
                      'متابعة آخر موضع وصلت إليه',
                      'اختيارات مريحة للخط ومظهر القراءة',
                      'الوصول إلى التفسير والمحتوى دون تعقيد',
                    ],
                  ),
                  _introPage(
                    icon: Icons.auto_awesome_rounded,
                    eyebrow: 'يومك بذكر الله',
                    title: 'أذكار وسبحة ومحتوى نافع',
                    description:
                        'اجعل الأذكار أقرب إلى يومك، وتابع التسبيح، واستفد من الأدوات الإسلامية في مكان واحد.',
                    points: const <String>[
                      'أذكار الصباح والمساء',
                      'سبحة إلكترونية وسجل للقراءة',
                      'تذكيرات تساعدك على الاستمرار',
                    ],
                  ),
                  _permissionsPage(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 22),
              child: isPermissionsPage
                  ? _permissionActions()
                  : Row(
                      children: <Widget>[
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: _green,
                              foregroundColor: Colors.white,
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: _next,
                            child: const Text(
                              'التالي',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _introPage({
    required IconData icon,
    required String eyebrow,
    required String title,
    required String description,
    required List<String> points,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 24, 26, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: 8),
          Container(
            height: 190,
            decoration: BoxDecoration(
              color: _green,
              borderRadius: BorderRadius.circular(30),
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: <Color>[Color(0xFF2D6B5D), Color(0xFF153E36)],
              ),
            ),
            child: Stack(
              children: <Widget>[
                Positioned(
                  top: -34,
                  left: -24,
                  child: Icon(
                    Icons.circle_outlined,
                    size: 180,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                ),
                Center(
                  child: Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.12),
                      border: Border.all(
                        color: _gold.withValues(alpha: 0.9),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(icon, size: 58, color: const Color(0xFFF0D49A)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Text(
            eyebrow,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _gold,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _green,
              fontSize: 25,
              height: 1.35,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF59645F),
              fontSize: 15,
              height: 1.8,
            ),
          ),
          const SizedBox(height: 22),
          ...points.map(
            (point) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.check_circle_rounded,
                      color: _green, size: 21),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      point,
                      style: const TextStyle(
                        color: Color(0xFF35423D),
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _permissionsPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 12),
      children: <Widget>[
        const Icon(Icons.shield_moon_rounded, size: 54, color: _green),
        const SizedBox(height: 12),
        const Text(
          'تجهيز الأذونات',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _green,
            fontSize: 25,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'هذه الخطوة أساسية قبل الدخول إلى التطبيق. فعّل الإشعارات والموقع وأذونات المنبّه، '
          'وتأكد من وجود صوت للمنبّه والسماح به أثناء عدم الإزعاج. '
          'سيُفعّل رفيقك تذكيرين يوميين بأذكار الصباح والمساء عند 06:00 و18:00.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(0xFF59645F),
            fontSize: 14,
            height: 1.7,
          ),
        ),
        const SizedBox(height: 18),
        _permissionTile(
          icon: Icons.notifications_active_outlined,
          title: 'الإشعارات وتنبيهات الصلاة',
          description: 'مطلوبة لوصول إشعارات الأذان والتذكيرات.',
          granted: _notificationsGranted,
          requiredPermission: true,
          onTap: () => _runPermissionAction(_requestNotifications),
        ),
        _permissionTile(
          icon: Icons.location_on_outlined,
          title: 'الموقع أثناء الاستخدام',
          description: 'لضبط مواقيت الصلاة والمدينة تلقائيًا.',
          granted: _locationGranted && _locationEnabled,
          requiredPermission: true,
          onTap: () => _runPermissionAction(_requestLocation),
        ),
        if (Platform.isAndroid) ...<Widget>[
          _permissionTile(
            icon: Icons.alarm_on_outlined,
            title: 'المنبّه الدقيق',
            description: 'مطلوب لجدولة الأذان كمنبّه يستيقظ في وقته حتى في وضع توفير الطاقة.',
            granted: _exactAlarmGranted,
            requiredPermission: true,
            onTap: () => _runPermissionAction(_requestAdhanAccess),
          ),
          _permissionTile(
            icon: Icons.fullscreen_rounded,
            title: 'عرض الأذان بملء الشاشة',
            description: 'مطلوب لعرض شاشة الأذان فوق شاشة القفل عند حلول الصلاة.',
            granted: _fullScreenGranted,
            requiredPermission: true,
            onTap: () => _runPermissionAction(_requestAdhanAccess),
          ),
          _permissionTile(
            icon: _alarmVolume > 0
                ? Icons.volume_up_rounded
                : Icons.volume_off_rounded,
            title: 'صوت المنبّه',
            description: _alarmMaxVolume > 0
                ? 'مستوى الصوت الحالي: $_alarmVolume من $_alarmMaxVolume. يجب ألا يكون صفراً.'
                : 'افتح إعدادات الصوت وتأكد من أن مستوى صوت المنبّه مسموع.',
            granted: _alarmVolume > 0,
            requiredPermission: true,
            onTap: () => _runPermissionAction(() async {
              await ref.read(notificationServiceProvider).openAdhanSoundSettings();
            }),
          ),
          if (_dndActive)
            _permissionTile(
              icon: Icons.do_not_disturb_on_outlined,
              title: 'السماح بالأذان أثناء عدم الإزعاج',
              description: _dndAllowsAlarms
                  ? 'إعدادات عدم الإزعاج تسمح بأصوات المنبّهات.'
                  : 'وضع عدم الإزعاج يمنع صوت المنبّه حالياً.',
              granted: _dndAllowsAlarms,
              requiredPermission: true,
              onTap: () => _runPermissionAction(() async {
                await ref.read(notificationServiceProvider).openAdhanDndSettings();
              }),
            ),
          _permissionTile(
            icon: Icons.battery_saver_outlined,
            title: 'استثناء تحسين البطارية (موصى به)',
            description: 'قد يساعد بعض الأجهزة على إبقاء التنبيهات دقيقة في الخلفية.',
            granted: _batteryExempt,
            onTap: () => _runPermissionAction(_openBatterySettings),
          ),
        ],
        const SizedBox(height: 8),
        const Text(
          'أذونات إضافية حسب الميزة',
          textAlign: TextAlign.right,
          style: TextStyle(
            color: _green,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        _onDemandPermissionInfo(
          Icons.mic_none_rounded,
          'الميكروفون',
          'يُطلب فقط عند تشغيل فحص التلاوة الصوتي.',
        ),
        _onDemandPermissionInfo(
          Icons.calendar_month_outlined,
          'التقويم',
          'يُطلب عند تفعيل إضافة أوقات الصلاة إلى تقويم الجهاز.',
        ),
        _onDemandPermissionInfo(
          Icons.do_not_disturb_on_outlined,
          'عدم الإزعاج',
          'يُطلب فقط عند تشغيل كتم الهاتف تلقائيًا وقت الصلاة.',
        ),
        _onDemandPermissionInfo(
          Icons.picture_in_picture_alt_outlined,
          'الظهور فوق التطبيقات',
          'يُطلب فقط عند تفعيل ميزة النافذة العائمة إن كانت متاحة.',
        ),
        if (_statusMessage != null) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            _statusMessage!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF9A3F35),
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }

  Widget _onDemandPermissionInfo(
    IconData icon,
    String title,
    String description,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, color: _green, size: 21),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFF243C34),
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    description,
                    style: const TextStyle(
                      color: Color(0xFF65716B),
                      fontSize: 10,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'عند الحاجة',
              style: TextStyle(
                color: _green,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _permissionTile({
    required IconData icon,
    required String title,
    required String description,
    required bool granted,
    required VoidCallback onTap,
    bool requiredPermission = false,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: granted
              ? _green.withValues(alpha: 0.28)
              : const Color(0xFFE7E2D7),
        ),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: _green.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: _green, size: 22),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF243C34),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: const TextStyle(
                    color: Color(0xFF65716B),
                    fontSize: 11,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            children: <Widget>[
              Icon(
                granted ? Icons.check_circle : Icons.circle_outlined,
                color: granted ? _green : const Color(0xFFAAA99F),
                size: 21,
              ),
              if (!granted) ...<Widget>[
                const SizedBox(height: 4),
                TextButton(
                  onPressed: _busy ? null : onTap,
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    requiredPermission ? 'تفعيل' : 'فتح',
                    style: const TextStyle(
                      color: _green,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _permissionActions() {
    final bool ready = _notificationsGranted &&
        _locationGranted &&
        _locationEnabled &&
        _exactAlarmGranted &&
        _fullScreenGranted &&
        _alarmVolume > 0 &&
        (!_dndActive || _dndAllowsAlarms);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OutlinedButton.icon(
          onPressed: _busy ? null : _activateRequiredPermissions,
          icon: const Icon(Icons.verified_user_outlined),
          label: const Text('تفعيل الأذونات المطلوبة'),
          style: OutlinedButton.styleFrom(
            foregroundColor: _green,
            minimumSize: const Size.fromHeight(48),
            side: const BorderSide(color: _green),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        const SizedBox(height: 9),
        FilledButton(
          onPressed: _busy || !ready ? null : _finish,
          style: FilledButton.styleFrom(
            backgroundColor: _green,
            foregroundColor: Colors.white,
            disabledBackgroundColor: _green.withValues(alpha: 0.25),
            minimumSize: const Size.fromHeight(54),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: _busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text(
                  'تم، ابدأ استخدام رفيقك',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
        ),
        TextButton.icon(
          onPressed: _busy ? null : () => openAppSettings(),
          icon: const Icon(Icons.settings_outlined, size: 18),
          label: const Text('فتح إعدادات التطبيق'),
          style: TextButton.styleFrom(foregroundColor: _green),
        ),
        const SizedBox(height: 2),
        Text(
          ready
              ? 'اكتملت الأذونات الأساسية.'
              : 'لا يمكن تجاوز هذه الخطوة؛ أكمل الإشعارات والموقع وصلاحيات الأذان وصوت المنبّه.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFF68736D),
            fontSize: 11,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}
