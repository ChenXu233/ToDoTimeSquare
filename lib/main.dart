import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:provider/provider.dart';
import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'routes/app_router.dart'; // 导入路由配置
import 'i18n/i18n.dart'; // 导入生成的国际化文件
import 'providers/theme_provider.dart';
import 'providers/pomodoro_provider.dart';
import 'providers/background_music_provider.dart';
import 'providers/todo_provider.dart';
import 'providers/habit_provider.dart';
import 'providers/statistics_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/tag_provider.dart';
import 'providers/sync_settings_provider.dart';
import 'providers/ai_settings_provider.dart';
import 'services/sync_service.dart';
import 'models/dtos/sync_settings.dart';
import 'services/auth_service.dart';
import 'services/focus_record_service.dart';
import 'widgets/window/window_title_bar.dart';
import 'services/notification_service.dart';
import 'services/desktop_background_service.dart';
import 'services/focus_floating_window_service.dart';
import 'windows/focus_floating_window_app.dart';
import 'widgets/focus_floating_card.dart';
import 'widgets/focus_floating_overlay.dart';
import 'widgets/forced_stop_prompt.dart';
import 'services/windows_message_pump.dart';
import 'models/database/database_initializer.dart'; // 导入数据库初始化

// Global key used to show SnackBars from main when services fail to initialize.
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

Future<void> main([List<String> args = const <String>[]]) async {
  WidgetsFlutterBinding.ensureInitialized();
  // 桌面端独立悬浮窗子引擎：只运行迷你专注悬浮窗，不启动主界面/数据库。
  if (!_isTestEnvironment() && await maybeRunFocusFloatingWindow()) {
    return;
  }
  JustAudioMediaKit.ensureInitialized();
  // Do NOT await NotificationService here — initialize it after the app
  // UI is up so failures don't prevent the app from starting.

  // 初始化数据库（包含数据迁移）
  final dbInitResult = await DatabaseInitializer().initialize();
  if (kDebugMode) {
    if (dbInitResult.success) {
      debugPrint('Database initialized successfully: ${dbInitResult.message}');
    } else {
      debugPrint('Database initialization failed: ${dbInitResult.message}');
    }
  }

  if (_isDesktopPlatform() && !_isTestEnvironment()) {
    doWhenWindowReady(() {
      final win = appWindow;
      const initialSize = Size(1280, 720);
      win.minSize = const Size(480, 800);
      win.size = initialSize;
      win.alignment = Alignment.center;
      win.title = "Todo Time Square";
      win.show();
      unawaited(() async {
        await DesktopBackgroundService.instance.initialize();
        await FocusFloatingWindowService.instance.initialize();
      }());
    });
  } else {
    await FocusFloatingWindowService.instance.initialize();
  }

  if (!kIsWeb && Platform.isAndroid) {
    try {
      await FlutterDisplayMode.setHighRefreshRate();
    } catch (e) {
      debugPrint('Error setting high refresh rate: $e');
    }
  }
  runApp(const MyApp());

  if (_isDesktopPlatform() && !_isTestEnvironment()) {
    // tray_manager 0.9（nativeapi）把托盘宿主窗口建在 Dart UI 线程上，该线程
    // 默认没有 Win32 消息循环；不抽送的话托盘左右键事件都不会到达。
    startWindowsUiThreadMessagePump();
  }

  // Initialize NotificationService after the first frame so that any
  // initialization failure doesn't block the app. If it fails, show a
  // SnackBar informing the user that the service is unavailable.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    () async {
      try {
        await NotificationService().init();
      } catch (e, st) {
        debugPrint('NotificationService init failed: $e\n$st');
        final i18n = APPi18n.of(scaffoldMessengerKey.currentContext!);
        scaffoldMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              i18n?.notificationServiceUnavailable ??
                  'Notification service unavailable',
            ),
          ),
        );
      }
    }();
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => StatisticsProvider()),
        ChangeNotifierProvider(create: (_) => TodoProvider()),
        ChangeNotifierProvider(create: (_) => HabitProvider()),
        Provider(create: (_) => AuthService()),
        ChangeNotifierProvider(
          create: (context) =>
              AuthProvider(authService: context.read<AuthService>()),
        ),
        ChangeNotifierProvider(create: (_) => BackgroundMusicProvider()),
        ChangeNotifierProvider(create: (_) => TagProvider()),
        ChangeNotifierProvider(create: (_) => SyncSettingsProvider()),
        ChangeNotifierProvider(create: (_) => AISettingsProvider()),
        ChangeNotifierProvider.value(
          value: DesktopBackgroundService.instance,
        ),
        ChangeNotifierProvider.value(
          value: FocusFloatingWindowService.instance,
        ),
        Provider(create: (_) => FocusRecordService()),
        ChangeNotifierProvider(
          create: (context) => SyncService(
            authService: context.read<AuthService>(),
            syncSettings: SyncSettings(
              baseUrl: context.read<SyncSettingsProvider>().serverUrl,
            ),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => PomodoroProvider(
            pauseBackgroundMusic: context
                .read<BackgroundMusicProvider>()
                .pauseBackgroundMusic,
            resumeBackgroundMusic: context
                .read<BackgroundMusicProvider>()
                .resumeBackgroundMusic,
            onFocusRecord: context.read<FocusRecordService>().addRecord,
          ),
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, child) {
          return MaterialApp.router(
            title: 'Todo Time Square',
            scaffoldMessengerKey: scaffoldMessengerKey,
            onGenerateTitle: (context) =>
                APPi18n.of(context)?.appTitle ?? 'Todo Time Square',
            locale: themeProvider.currentLocale,
            supportedLocales: const [
              Locale('zh', ''), // Chinese
              Locale('en', ''), // English
            ],
            localizationsDelegates: const [
              APPi18n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: ThemeData(
              useMaterial3: true,
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color.fromARGB(255, 25, 182, 221),
              ),
            ),
            darkTheme: ThemeData(
              useMaterial3: true,
              brightness: Brightness.dark,
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color.fromARGB(255, 25, 182, 221),
                brightness: Brightness.dark,
              ),
            ),
            themeMode: themeProvider.themeMode,
            routerConfig: appRouter, // 使用路由配置
            builder: (context, child) {
              final i18n = APPi18n.of(context);
              if (i18n != null) {
                DesktopBackgroundService.instance.updateLabels(
                  showWindow: i18n.trayShowWindow,
                  exitApp: i18n.trayExitApp,
                  tooltip: i18n.appTitle,
                );
              }
              final floatingService = FocusFloatingWindowService.instance;

              Future<void> toggleFocusTimer() async {
                final pomodoro = context.read<PomodoroProvider>();
                if (pomodoro.isRinging) {
                  pomodoro.stopAlarm();
                } else if (pomodoro.isRunning) {
                  pomodoro.pauseTimer();
                } else {
                  pomodoro.startTimer();
                }
              }

              floatingService.setActions(
                onToggleTimer: toggleFocusTimer,
                onOpenFocus: () async {
                  DesktopBackgroundService.instance.showWindow();
                  appRouter.go('/pomodoro');
                },
              );
              floatingService.setStateBuilder(() {
                final pomodoro = context.read<PomodoroProvider>();
                final data = FocusFloatingData.fromPomodoro(pomodoro);
                final locale = Localizations.maybeLocaleOf(context);
                return {
                  ...data.toMap(),
                  'languageCode': locale?.languageCode,
                  'isDark':
                      Theme.of(context).brightness == Brightness.dark,
                };
              });

              if (i18n != null) {
                // 托盘右键菜单：每次弹出前读取最新的计时/任务/悬浮窗状态。
                DesktopBackgroundService.instance.setTrayMenuBuilder(() {
                  final pomodoro = context.read<PomodoroProvider>();
                  final data = FocusFloatingData.fromPomodoro(pomodoro);
                  final floatingEnabled =
                      FocusFloatingWindowService.instance.enabled;
                  final taskTitle = data.taskTitle?.trim();
                  return <TrayMenuEntry>[
                    TrayMenuEntry.info(
                      '${formatFocusFloatingTime(data.remainingSeconds)} · '
                      '${focusFloatingStatusLabel(data, i18n)}',
                    ),
                    TrayMenuEntry.info(
                      taskTitle == null || taskTitle.isEmpty
                          ? i18n.focusFloatingNoTask
                          : i18n.trayTaskLabel(taskTitle),
                    ),
                    const TrayMenuEntry.separator(),
                    TrayMenuEntry.action(
                      i18n.trayOpenMainWindow,
                      () => DesktopBackgroundService.instance.showWindow(),
                    ),
                    TrayMenuEntry.action(
                      floatingEnabled
                          ? i18n.trayCloseFloatingWindow
                          : i18n.trayOpenFloatingWindow,
                      () => unawaited(
                        FocusFloatingWindowService.instance
                            .setEnabled(!floatingEnabled),
                      ),
                    ),
                    TrayMenuEntry.action(
                      focusFloatingToggleLabel(data, i18n),
                      () => unawaited(toggleFocusTimer()),
                    ),
                    const TrayMenuEntry.separator(),
                    TrayMenuEntry.action(
                      i18n.trayExitApp,
                      () => unawaited(
                        DesktopBackgroundService.instance.quitApplication(),
                      ),
                    ),
                  ];
                });
              }
              Widget content = child ?? const SizedBox.shrink();
              final isDesktop = _isDesktopPlatform();
              final isTestEnv = _isTestEnvironment();
              if (isDesktop && !isTestEnv) {
                final isDark = Theme.of(context).brightness == Brightness.dark;
                content = Scaffold(
                  body: Column(
                    children: [
                      WindowTitleBar(isDark: isDark),
                      Expanded(child: content),
                    ],
                  ),
                );
              }
              return ForcedStopPromptHost(
                child: FocusFloatingOverlayHost(
                  onOpenPomodoro: () => appRouter.go('/pomodoro'),
                  child: content,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

bool _isDesktopPlatform() {
  if (kIsWeb) return false;
  return Platform.isWindows || Platform.isLinux || Platform.isMacOS;
}

bool _isTestEnvironment() {
  if (_kIsTestEnvironmentFlag) {
    return true;
  }
  if (kIsWeb) return false;
  try {
    return Platform.environment['FLUTTER_TEST'] == 'true';
  } catch (_) {
    return false;
  }
}

const bool _kIsTestEnvironmentFlag = bool.fromEnvironment(
  'FLUTTER_TEST',
  defaultValue: false,
);
