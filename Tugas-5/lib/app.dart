import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'data/services/supabase_service.dart';
import 'domain/ronda/models/ronda_models.dart';
import 'presentation/widgets/app_error_screen.dart';
import 'presentation/screens/auth/ronda_login_screen.dart';
import 'presentation/screens/ronda/admin_rt_dashboard.dart';
import 'presentation/screens/ronda/petugas_ronda_dashboard.dart';
import 'presentation/screens/ronda/warga_dashboard.dart';
import 'presentation/navigation/app_scroll_behavior.dart';
import 'providers/ronda_provider.dart';

/// Menyimpan kegagalan fatal yang tertangkap di zona aplikasi dan aksi pemulihan.
class AppRecovery {
  AppRecovery._();

  static final ValueNotifier<String?> failure = ValueNotifier(null);
  static VoidCallback? _retry;

  static void report(Object error, StackTrace stack) {
    failure.value = '$error\n$stack';
  }

  static void retry() => _retry?.call();
}

class RondaDigitalApp extends StatelessWidget {
  const RondaDigitalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ronda Digital - Siskamling Modern',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const AppScrollBehavior(),
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const _StartupGate(),
    );
  }
}

class _StartupGate extends StatefulWidget {
  const _StartupGate();

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  bool _loading = true;
  String? _startupError;
  int _appGeneration = 0;

  @override
  void initState() {
    super.initState();
    AppRecovery._retry = _retry;
    _initialize();
  }

  Future<void> _initialize() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _startupError = null;
      });
    }
    try {
      await initializeDateFormatting('id_ID');
      // SupabaseService handles missing configuration and cloud initialization
      // errors itself, allowing the app to continue in offline/demo mode.
      await SupabaseService.initialize();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _appGeneration++;
      });
    } catch (error, stack) {
      debugPrint('Application startup failed: $error\n$stack');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _startupError = error.toString();
      });
    }
  }

  void _retry() {
    AppRecovery.failure.value = null;
    _initialize();
  }

  @override
  void dispose() {
    if (AppRecovery._retry == _retry) AppRecovery._retry = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: AppRecovery.failure,
      builder: (context, fatalError, _) {
        if (fatalError != null) {
          return AppErrorScreen(
            title: 'Aplikasi mengalami kendala',
            message:
                'Terjadi kesalahan yang mengganggu aplikasi. Coba jalankan kembali.',
            details: fatalError,
            onRetry: _retry,
          );
        }
        if (_loading) return const _StartupLoadingScreen();
        if (_startupError case final error?) {
          return AppErrorScreen(
            title: 'Aplikasi belum bisa dijalankan',
            message:
                'Persiapan aplikasi gagal. Periksa perangkat lalu coba lagi.',
            details: error,
            onRetry: _retry,
          );
        }
        return _ReadyApp(key: ValueKey(_appGeneration));
      },
    );
  }
}

class _StartupLoadingScreen extends StatelessWidget {
  const _StartupLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Menyiapkan Ronda Digital...'),
          ],
        ),
      ),
    );
  }
}

class _ReadyApp extends StatelessWidget {
  const _ReadyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => RondaProvider(),
      child: const _RoleRouterGate(),
    );
  }
}

/// Gate Pengarah Antarmuka Berdasarkan Status Autentikasi dan Peran (RBAC)
class _RoleRouterGate extends StatelessWidget {
  const _RoleRouterGate();

  @override
  Widget build(BuildContext context) {
    final ronda = context.watch<RondaProvider>();
    final user = ronda.currentUser;

    // Keep MaterialApp/Navigator stable while the login screen is replaced.
    // This avoids tearing down the focused login subtree in the same frame as
    // provider notifications (notably while Android is dismissing the keyboard).
    final Widget screen;
    final Key screenKey;
    if (user == null) {
      screen = const RondaLoginScreen();
      screenKey = const ValueKey('ronda-login');
    } else {
      screenKey = ValueKey('ronda-${user.role.name}');
      switch (user.role) {
        case UserRole.adminRt:
          screen = const AdminRtDashboard();
        case UserRole.petugasRonda:
          screen = const PetugasRondaDashboard();
        case UserRole.warga:
          screen = const WargaDashboard();
      }
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: KeyedSubtree(key: screenKey, child: screen),
    );
  }
}
