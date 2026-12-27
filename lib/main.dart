import 'dart:async';
import 'dart:ui' show AppExitResponse;
import 'services/desktop_backup.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyEvent, KeyDownEvent;
import 'services/cloud/config_file.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/theme_mode_scope.dart';
import 'database/database_helper.dart';
import 'localization/app_localizations.dart';
import 'services/access/session_manager.dart';
import 'services/access/user_session_scope.dart';
import 'services/accounting/journal_backfill_service.dart';
import 'services/analytics/analytics_service.dart';
import 'services/app_diagnostics_service.dart';
import 'services/backup_service.dart';
import 'services/image_storage_service.dart';
import 'services/license_service.dart';
import 'sync/sync_service.dart';
import 'screens/splash_screen.dart';
import 'screens/main_shell.dart';
import 'theme.dart';
import 'widgets/app_snackbar.dart';
import 'desktop/desktop_density.dart';
import 'desktop/desktop_exit.dart';
import 'desktop/shell/editor_pop_scope.dart';
import 'desktop/widgets/panels.dart';
import 'localization/desktop_strings.dart';
import 'desktop/desktop_theme.dart';
import 'desktop/display_settings.dart';
import 'desktop/features/launch_file.dart';
import 'utils/quick_sale_settings.dart';

Future<void> main([List<String> args = const []]) async {
  // UX-2: a .waraq file opened with the app ("Open with" / double click).
  LaunchFile.capture(args);
  runZonedGuarded<Future<void>>(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      final previousFlutterOnError = FlutterError.onError;
      FlutterError.onError = (FlutterErrorDetails details) {
        (previousFlutterOnError ?? FlutterError.presentError)(details);
        developer.log(
          'FlutterError',
          error: details.exception,
          stackTrace: details.stack,
        );
        AnalyticsService.instance.recordError(
          details.exception,
          details.stack,
          'flutter_error',
        );
      };

      final previousPlatformOnError = PlatformDispatcher.instance.onError;
      PlatformDispatcher.instance.onError = (error, stack) {
        developer.log('PlatformDispatcher', error: error, stackTrace: stack);
        AnalyticsService.instance.recordError(
          error,
          stack,
          'platform_dispatcher',
        );
        if (previousPlatformOnError != null) {
          return previousPlatformOnError(error, stack);
        }
        return true;
      };

      try {
        await CloudConfigFile.load();
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;
        await databaseFactory.setDatabasesPath(
          (await getApplicationSupportDirectory()).path,
        );
        final prefs = await SharedPreferences.getInstance();
        final lastRecordedDbVersion = prefs.getInt('last_app_db_version');
        await DatabaseHelper.instance.database;
        if (lastRecordedDbVersion != null &&
            lastRecordedDbVersion < DatabaseHelper.dbVersion) {
          await AnalyticsService.recordMigrationResult(
            fromVersion: lastRecordedDbVersion,
            toVersion: DatabaseHelper.dbVersion,
            ok: true,
          );
        }
        await prefs.setInt('last_app_db_version', DatabaseHelper.dbVersion);

        await AppDiagnosticsService.instance.init();
        await SessionManager.instance.init();
        await QuickSaleSettings.instance.load(prefs);
        await DesktopDensity.load();
        await DisplaySettings.load();
        await ImageStorageService.init();
        // Device sync stays off until the owner links this PC (contract 11).
        unawaited(
          SyncService.instance.init().catchError((Object e) {
            developer.log('Sync init error ${e.runtimeType}');
          }),
        );
        final lang = prefs.getString('language') ?? 'ar';
        final themeMode = ThemeModeScope.decode(prefs.getString('theme_mode'));
        runApp(WarqatekApp(initialLanguage: lang, initialThemeMode: themeMode));
      } catch (error, stack) {
        // The native window is shown on the first frame. Without a frame
        // a failed database open leaves an invisible, single-instance app.
        developer.log(
          'Startup failed: ${error.runtimeType}',
          stackTrace: stack,
        );
        runApp(const _StartupFailure());
        return;
      }

      // Asynchronously trigger journal backfill in background after UI renders
      unawaited(
        JournalBackfillService.backfillIfNeeded().catchError((e, st) {
          developer.log('Startup backfill error', error: e, stackTrace: st);
          return 0;
        }),
      );
      unawaited(
        BackupService.cleanupTemporaryBackups().catchError((e, st) {
          developer.log(
            'Startup backup cleanup error',
            error: e,
            stackTrace: st,
          );
        }),
      );
    },
    (error, stack) {
      developer.log('Uncaught zone error', error: error, stackTrace: stack);
      AppDiagnosticsService.instance.recordError(
        error,
        stack,
        operation: 'unhandled_exception',
      );
      AnalyticsService.instance.recordError(error, stack, 'zoned_guarded');
    },
  );
}

class _StartupFailure extends StatelessWidget {
  const _StartupFailure();

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.lightTheme,
    home: Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.warning_amber_rounded, size: 40),
                SizedBox(height: 16),
                Text(
                  'تعذّر تشغيل ورقتك. تحقّق من المساحة المتاحة وصلاحية الكتابة، ثم أغلق النافذة وأعد فتح البرنامج. إذا استمرت المشكلة، تواصل مع الدعم قبل حذف أي ملفات.',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 16),
                Text(
                  'Waraqatak could not start. Check available disk space and write permissions, then close and reopen the app. If this continues, contact support before deleting any files.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class WarqatekApp extends StatefulWidget {
  final String initialLanguage;
  final ThemeMode initialThemeMode;
  const WarqatekApp({
    super.key,
    required this.initialLanguage,
    this.initialThemeMode = ThemeMode.light,
  });

  @override
  State<WarqatekApp> createState() => _WarqatekAppState();
}

class _WarqatekAppState extends State<WarqatekApp> with WidgetsBindingObserver {
  late String _langCode;
  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    _langCode = widget.initialLanguage;
    _themeMode = widget.initialThemeMode;
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_recordKey);
    if (defaultTargetPlatform == TargetPlatform.windows && !kIsWeb) {
      unawaited(DesktopBackup.run());
      _backupTimer = Timer.periodic(
        const Duration(minutes: 30),
        (_) => DesktopBackup.run(),
      );
    }
  }

  Timer? _backupTimer;

  final _exit = DesktopExit();
  bool _closing = false;

  void _notice(String message) {
    final ctx = SessionManager.navigatorKey.currentContext;
    if (ctx != null) {
      AppSnackBar.show(ctx, message, severity: AppSnackBarSeverity.warning);
    }
  }

  bool _busy() {
    final reason = EditorPopScope.blockReasonForExit;
    if (reason != null) {
      _notice(reason);
      return true;
    }
    if (DesktopBackup.restoring ||
        BackupService.restoreBusy ||
        BackupService.exportBusy ||
        JournalBackfillService.isRunning ||
        EditorPopScope.busy ||
        SyncService.instance.busyForExit) {
      _notice(AppLocalizations(_langCode).exitBusy);
      return true;
    }
    return false;
  }

  Future<bool> _confirmExit() async {
    final confirm = MainShell.confirmExit;
    if (confirm != null) return confirm();
    // Setup and recovery can run before the workspace exists.
    final editors = EditorPopScope.unsaved.toList();
    if (editors.isEmpty) return true;
    final ctx = SessionManager.navigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return false;
    final l = AppLocalizations(_langCode);
    return showConfirmDialog(
      ctx,
      title: l.exitUnsavedTitle,
      message: l.exitUnsavedMessage(
        editors.map((e) => '• ${e.title}').join('\n'),
      ),
      confirmLabel: l.exitWithoutSaving,
      cancelLabel: l.exitBackToWork,
    );
  }

  Future<bool> _backupOnExit() async {
    if (_backupTimer == null) return true;
    setState(() => _closing = true);
    final l = AppLocalizations(_langCode);
    try {
      await DesktopBackup.backupOnExit().timeout(const Duration(seconds: 45));
      if (!DesktopBackup.failed.value || !DesktopBackup.authorized) return true;
    } on TimeoutException {
      // The underlying write can still finish. Never remove its staging file.
    }
    if (!mounted) return false;
    final ctx = SessionManager.navigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return false;
    setState(() => _closing = false);
    final leave = await showConfirmDialog(
      ctx,
      title: l.exitBackupIncomplete,
      message: l.backupFailedToast,
      confirmLabel: l.exitWithoutBackup,
      cancelLabel: l.exitBackToWork,
    );
    if (mounted && leave) setState(() => _closing = true);
    return mounted && leave;
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    if (_exit.pending) return AppExitResponse.cancel;
    final result = await _exit.request(
      busy: _busy,
      confirm: _confirmExit,
      backup: _backupOnExit,
      shutdown: () async {
        try {
          await SyncService.instance.shutdown();
          await DatabaseHelper.instance.closeDatabase();
        } catch (_) {
          await SyncService.instance.resumeAfterFailedExit();
          rethrow;
        }
        _backupTimer?.cancel();
        SessionManager.instance.stopInactivityTimer();
      },
      onError: (error, stack) {
        developer.log('Close failed: ${error.runtimeType}', stackTrace: stack);
        _notice(AppLocalizations(_langCode).exitFailed);
      },
    );
    if (mounted && _closing && !result) {
      setState(() => _closing = false);
    }
    return result ? AppExitResponse.exit : AppExitResponse.cancel;
  }

  bool _recordKey(KeyEvent event) {
    if (event is KeyDownEvent) SessionManager.instance.recordActivity();
    return false;
  }

  @override
  void dispose() {
    _backupTimer?.cancel();
    HardwareKeyboard.instance.removeHandler(_recordKey);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Re-evaluates the entitlement when the app returns to the foreground, so
  /// an expiry that passed while it was in the background takes effect.
  DateTime? _pausedAt;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      if (_pausedAt != null) {
        final elapsed = DateTime.now().difference(_pausedAt!);
        final autoLockMinutes = SessionManager.instance.autoLockMinutes;
        if (autoLockMinutes > 0 && elapsed.inMinutes >= autoLockMinutes) {
          SessionManager.instance.lock();
        }
        _pausedAt = null;
      }
      _recheckLicense();
    }
  }

  Future<void> _recheckLicense() async {
    try {
      await LicenseService.instance.checkEntitlement(force: true);
    } catch (_) {}
  }

  Future<void> changeThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_mode', ThemeModeScope.encode(mode));
    setState(() => _themeMode = mode);
  }

  Future<void> changeLanguage(String lang) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language', lang);
    setState(() => _langCode = lang);
  }

  @override
  Widget build(BuildContext context) {
    return UserSessionScope(
      notifier: SessionManager.instance,
      child: LanguageProvider(
        langCode: _langCode,
        onChangeLanguage: changeLanguage,
        child: ThemeModeScope(
          themeMode: _themeMode,
          onChangeThemeMode: changeThemeMode,
          child: MaterialApp(
            navigatorKey: SessionManager.navigatorKey,
            debugShowCheckedModeBanner: false,
            onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: _themeMode,
            locale: Locale(_langCode),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) => DesktopFrame(
              child: UserSessionScope(
                notifier: SessionManager.instance,
                child: Listener(
                  onPointerDown: (_) =>
                      SessionManager.instance.recordActivity(),
                  behavior: HitTestBehavior.translucent,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ExcludeFocus(excluding: _closing, child: child!),
                      if (_closing) ...[
                        const ModalBarrier(
                          dismissible: false,
                          color: Colors.black26,
                        ),
                        Center(
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(
                                AppLocalizations(_langCode).exitProgress,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            home: const SplashScreen(),
          ),
        ),
      ),
    );
  }
}
