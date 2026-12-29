import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:awan/app.dart';
import 'package:awan/core/constants/app_typography.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/core/services/isar_service.dart';

/// Starts Flutter's first frame immediately, then opens the local services.
/// This keeps the branded splash visible while preferences and Isar initialize,
/// and converts bootstrap exceptions into a retry screen instead of a silent
/// exit before [runApp] can render anything.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _StartupBootstrap());
}

class _BootstrapDependencies {
  const _BootstrapDependencies({
    required this.preferences,
    required this.isar,
  });

  final SharedPreferences preferences;
  final IsarService isar;
}

class _StartupBootstrap extends StatefulWidget {
  const _StartupBootstrap({super.key});

  @override
  State<_StartupBootstrap> createState() => _StartupBootstrapState();
}

class _StartupBootstrapState extends State<_StartupBootstrap> {
  late Future<_BootstrapDependencies> _initialization;

  @override
  void initState() {
    super.initState();
    _initialization = _initialize();
  }

  Future<_BootstrapDependencies> _initialize() async {
    try {
      debugPrint('[Rafeeqak startup] loading shared preferences');
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();

      debugPrint('[Rafeeqak startup] opening local Isar database');
      final IsarService isar = await IsarService.open();

      debugPrint('[Rafeeqak startup] preloading bundled Arabic fonts');
      await AppTypography.preload();

      debugPrint('[Rafeeqak startup] initialization complete');
      return _BootstrapDependencies(
        preferences: preferences,
        isar: isar,
      );
    } catch (error, stackTrace) {
      debugPrint('[Rafeeqak startup] initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  void _retry() {
    setState(() {
      _initialization = _initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_BootstrapDependencies>(
      future: _initialization,
      builder: (BuildContext context, AsyncSnapshot<_BootstrapDependencies> snapshot) {
        final _BootstrapDependencies? dependencies = snapshot.data;
        if (dependencies != null) {
          return ProviderScope(
            overrides: <Override>[
              sharedPreferencesProvider.overrideWithValue(
                dependencies.preferences,
              ),
              isarServiceProvider.overrideWithValue(dependencies.isar),
            ],
            child: const AwanApp(),
          );
        }

        if (snapshot.hasError) {
          return _StartupMaterialApp(
            child: _StartupFailure(onRetry: _retry),
          );
        }

        return const _StartupMaterialApp(
          child: _StartupLoading(),
        );
      },
    );
  }
}

class _StartupMaterialApp extends StatelessWidget {
  const _StartupMaterialApp({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF20564C),
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F1E8),
      ),
      home: child,
    );
  }
}

class _StartupLoading extends StatelessWidget {
  const _StartupLoading();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Image.asset(
                'assets/images/logo_mark.png',
                width: 104,
                height: 104,
                errorBuilder: (
                  BuildContext context,
                  Object error,
                  StackTrace? stackTrace,
                ) =>
                    const Icon(
                  Icons.mosque_outlined,
                  size: 88,
                  color: Color(0xFF20564C),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'رفيقك',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF20564C),
                ),
              ),
              const SizedBox(height: 24),
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StartupFailure extends StatelessWidget {
  const _StartupFailure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Image.asset(
                  'assets/images/logo_mark.png',
                  width: 88,
                  height: 88,
                  errorBuilder: (
                    BuildContext context,
                    Object error,
                    StackTrace? stackTrace,
                  ) =>
                      const Icon(
                    Icons.mosque_outlined,
                    size: 72,
                    color: Color(0xFF20564C),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'تعذّر تشغيل رفيقك',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF20564C),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'حدث خطأ أثناء تحميل الإعدادات أو قاعدة البيانات المحلية. '
                  'أعد المحاولة. لم يتم حذف بياناتك.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.6),
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
