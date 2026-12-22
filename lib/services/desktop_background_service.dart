import 'dart:async';
import 'dart:io';
import 'dart:ui' show Brightness, PlatformDispatcher, Size;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'focus_floating_window_service.dart';
import 'tray_menu_platform.dart';
import 'tray_menu_protocol.dart';
import 'tray_menu_window_service.dart';

/// 托盘右键菜单里的一项：可点击的操作，或不可点击的信息行。
class TrayMenuEntry {
  final String label;
  final VoidCallback? onSelected;
  final bool isSeparator;

  const TrayMenuEntry._(this.label, this.onSelected, {this.isSeparator = false});

  /// 仅展示的信息（禁用项），例如当前时间与任务。
  const TrayMenuEntry.info(String label) : this._(label, null);

  /// 可点击的菜单操作。
  const TrayMenuEntry.action(String label, VoidCallback onSelected)
      : this._(label, onSelected);

  const TrayMenuEntry.separator() : this._('', null, isSeparator: true);

  bool get isEnabled => !isSeparator && onSelected != null;
}

/// 每次弹出托盘右键菜单时调用，用于读取最新的计时、任务与开关状态。
typedef TrayMenuBuilder = List<TrayMenuEntry> Function();

/// 桌面端后台运行服务：负责系统托盘、关闭窗口隐藏到托盘、恢复窗口和退出。
///
/// 仅在 Windows / macOS / Linux 上注册原生托盘与窗口事件；其他平台和单元测试
/// 中 [enableNative] 为 false 时只保留设置状态。
class DesktopBackgroundService extends ChangeNotifier {
  DesktopBackgroundService({
    bool enableNative = true,
    TrayMenuRenderer? trayMenuRenderer,
    TrayMenuPresenter? appMenuPresenter,
  })  : _nativeEnabled = enableNative,
        _trayMenuRendererOverride = trayMenuRenderer,
        _appMenuPresenter = appMenuPresenter;

  static final DesktopBackgroundService instance = DesktopBackgroundService();

  static const String _prefsKey = 'desktop_run_in_background';

  static bool get isDesktopPlatform {
    if (kIsWeb) return false;
    return Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  }

  bool get supportsBackground => isDesktopPlatform;

  final bool _nativeEnabled;
  SharedPreferences? _prefs;
  bool _initialized = false;
  bool _enabled = true;
  bool _loaded = false;
  bool _exiting = false;
  bool _windowHidden = false;
  TrayIcon? _trayIcon;
  Window? _window;
  ListenerId? _windowListenerId;
  String _showLabel = 'Show Window';
  String _exitLabel = 'Quit';
  String _tooltip = 'Todo Time Square';
  TrayMenuBuilder? _menuBuilder;
  TrayMenuAppearance Function()? _appearanceBuilder;
  final TrayMenuRenderer? _trayMenuRendererOverride;
  final TrayMenuPresenter? _appMenuPresenter;
  Menu? _contextMenu;
  List<MenuItem> _contextMenuItems = const <MenuItem>[];
  bool _contextMenuOpen = false;

  bool get enabled => _enabled;
  bool get loaded => _loaded;
  bool get isInitialized => _initialized;
  bool get isWindowHidden => _windowHidden;
  bool get trayAvailable => _trayIcon != null;

  TrayMenuRenderer get _trayMenuRenderer =>
      _trayMenuRendererOverride ?? currentTrayMenuRenderer;

  /// 读取后台运行设置，并在桌面端安装托盘与窗口关闭监听。
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    _prefs = await SharedPreferences.getInstance();
    _enabled = _prefs?.getBool(_prefsKey) ?? true;
    _loaded = true;
    notifyListeners();

    if (!isDesktopPlatform || !_nativeEnabled) return;
    try {
      // bitsdojo 刚显示窗口时窗口管理器可能尚未将本窗口标记为当前窗口，
      // 短暂重试以免托盘点击/关闭拦截缺少窗口句柄。
      Window? window;
      for (var attempt = 0; attempt < 30; attempt++) {
        window = WindowManager.instance.getCurrent();
        if (window != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      _window = window;
      if (_window != null) {
        _windowListenerId = _window!.addListener(_onWindowEvent);
      }
      await _syncTray();
    } catch (e) {
      debugPrint('DesktopBackgroundService initialize failed: $e');
    }
  }

  void _onWindowEvent(WindowEvent event) {
    if (event is! WindowCloseRequestedEvent) return;
    if (_exiting || !_enabled) return;
    final cancelled = event.request.cancel();
    if (cancelled) {
      unawaited(hideToTray());
    }
  }

  /// 设置托盘右键菜单的内容生成器；每次弹出前调用，读取最新状态。
  void setTrayMenuBuilder(TrayMenuBuilder? builder) {
    _menuBuilder = builder;
  }

  /// 设置自绘菜单所需的主题与语言读取器（主窗口构建时提供最新值）。
  void setTrayMenuAppearanceBuilder(
    TrayMenuAppearance Function()? builder,
  ) {
    _appearanceBuilder = builder;
  }

  /// 更新界面语言对应的兜底菜单文案。
  void updateLabels({
    required String showWindow,
    required String exitApp,
    String? tooltip,
  }) {
    final changed = _showLabel != showWindow ||
        _exitLabel != exitApp ||
        (tooltip != null && _tooltip != tooltip);
    if (!changed) return;
    _showLabel = showWindow;
    _exitLabel = exitApp;
    if (tooltip != null) _tooltip = tooltip;
    if (_trayIcon != null) {
      _trayIcon!.setTooltip(_tooltip);
    }
  }

  @visibleForTesting
  List<TrayMenuEntry> debugBuildMenuEntries() =>
      _menuBuilder?.call() ?? _defaultMenuEntries();

  /// 供集成验证直接触发与托盘右键相同的菜单流程。
  @visibleForTesting
  Future<void> debugShowContextMenu() => _showContextMenu();

  @visibleForTesting
  Menu? get debugContextMenu => _contextMenu;

  @visibleForTesting
  List<MenuItem> get debugContextMenuItems => _contextMenuItems;

  List<TrayMenuEntry> _defaultMenuEntries() => [
    TrayMenuEntry.action(_showLabel, showWindow),
    const TrayMenuEntry.separator(),
    TrayMenuEntry.action(
      _exitLabel,
      () => unawaited(quitApplication()),
    ),
  ];

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs?.setBool(_prefsKey, value);
    notifyListeners();
    if (isDesktopPlatform && _nativeEnabled) {
      await _syncTray();
      if (!value && _windowHidden) {
        showWindow();
      }
    }
  }

  Future<void> _syncTray() async {
    if (_enabled) {
      await _ensureTray();
    } else {
      await _destroyTray();
    }
  }

  Future<void> _ensureTray() async {
    if (!isDesktopPlatform || !_nativeEnabled) return;
    if (_trayIcon != null) return;
    try {
      final tray = TrayIcon.create();
      if (tray == null) return;
      _trayIcon = tray;
      final icon = ImageAsset.fromAsset('assets/icon.png');
      if (icon != null) {
        tray.icon = icon;
      }
      tray.iconSize = const Size(18, 18).toNative();
      tray.isIconTemplate = false;
      tray.setTooltip(_tooltip);
      // 不用系统的自动弹出：右键时在 Dart 侧按最新状态重建菜单，再主动弹出。
      tray.setContextMenuTrigger(ContextMenuTrigger.none);
      tray.addListener((event) {
        if (event is TrayIconRightClickedEvent) {
          unawaited(_showContextMenu());
        } else if (event is TrayIconClickedEvent ||
            event is TrayIconDoubleClickedEvent) {
          showWindow();
        }
      });
      tray.setVisible(true);
      notifyListeners();
    } catch (e) {
      debugPrint('Desktop tray initialization failed: $e');
      _trayIcon?.dispose();
      _trayIcon = null;
    }
  }

  /// 用当前状态构建并弹出托盘右键菜单。
  ///
  /// Windows / macOS / Linux X11 默认弹出应用自绘的统一 Flutter 菜单窗口；
  /// Linux Wayland（普通窗口无法定位到全局光标）或自绘窗口不可用时，回退到
  /// 系统原生菜单，其中 Linux 由桌面宿主导出 SNI DBusMenu。
  Future<void> _showContextMenu() async {
    final tray = _trayIcon;
    if (tray == null || _contextMenuOpen) return;
    final entries = _menuBuilder?.call() ?? _defaultMenuEntries();
    _contextMenuOpen = true;
    try {
      if (_trayMenuRenderer == TrayMenuRenderer.appWindow) {
        final appearance = _appearanceBuilder?.call() ??
            TrayMenuAppearance(
              isDark: PlatformDispatcher.instance.platformBrightness ==
                  Brightness.dark,
              languageCode: PlatformDispatcher.instance.locale.languageCode,
            );
        final request = TrayMenuShowRequest(
          items: <TrayMenuSpec>[
            for (final entry in entries)
              TrayMenuSpec(
                label: entry.label,
                enabled: entry.isEnabled,
                separator: entry.isSeparator,
              ),
          ],
          isDark: appearance.isDark,
          languageCode: appearance.languageCode,
        );
        int? selected;
        try {
          final presenter = _appMenuPresenter;
          selected = presenter != null
              ? await presenter(request)
              : await TrayMenuWindowService.instance.showMenu(request);
        } catch (e) {
          debugPrint(
            'App-drawn tray menu unavailable; falling back to native menu: $e',
          );
          selected = null;
        }
        if (selected != null) {
          if (selected >= 0 && selected < entries.length) {
            entries[selected].onSelected?.call();
          }
          return;
        }
      }
      await _showLegacyContextMenu(tray, entries);
    } finally {
      _contextMenuOpen = false;
    }
  }

  /// Linux Wayland 或自绘菜单不可用时的原生菜单兜底实现。
  Future<void> _showLegacyContextMenu(
    TrayIcon tray,
    List<TrayMenuEntry> entries,
  ) async {
    final menu = Menu.create();
    if (menu == null) return;
    final items = <MenuItem>[];
    try {
      for (final entry in entries) {
        if (entry.isSeparator) {
          menu.addSeparator();
          continue;
        }
        final item = MenuItem.createWithLabelAndType(
          entry.label,
          MenuItemType.normal,
        );
        if (item == null) continue;
        item.isEnabled = entry.isEnabled;
        final onSelected = entry.onSelected;
        if (onSelected != null) {
          item.addListener((event) {
            if (event is MenuItemClickedEvent) onSelected();
          });
        }
        menu.addItem(item);
        items.add(item);
      }
    } catch (e) {
      debugPrint('Desktop tray menu build failed: $e');
      return;
    }
    // 菜单与菜单项在点击回调送达前保持 Dart 侧引用，避免被 GC 提前释放。
    _contextMenu = menu;
    _contextMenuItems = items;
    try {
      tray.setContextMenu(menu);
      // 光标位于屏幕底部托盘区，菜单向上、向右对齐光标弹出（与系统托盘菜单一致）。
      final strategy = PositioningStrategy.cursorPosition();
      final opened = strategy != null && menu.open(strategy, Placement.topEnd);
      if (!opened) {
        tray.openContextMenu();
      }
    } catch (e) {
      debugPrint('Desktop tray menu show failed: $e');
    }
  }

  Future<void> _destroyTray() async {
    final tray = _trayIcon;
    _trayIcon = null;
    if (tray != null) {
      try {
        tray.setVisible(false);
        tray.dispose();
      } catch (e) {
        debugPrint('Desktop tray destroy failed: $e');
      }
    }
    notifyListeners();
  }

  /// 隐藏窗口到托盘；Dart 定时器仍在运行，后台继续计时与发送通知。
  Future<void> hideToTray() async {
    if (!isDesktopPlatform || !_nativeEnabled) return;
    if (!_enabled) return;
    final window = _window;
    if (window == null) return;
    window.hide();
    _windowHidden = true;
    notifyListeners();
  }

  /// 显示并聚焦主窗口（用于托盘点击、单实例唤醒与强制停止提示）。
  void showWindow() {
    if (!isDesktopPlatform || !_nativeEnabled) return;
    final window = _window;
    if (window == null) return;
    window.restore();
    window.show();
    window.focus();
    _windowHidden = false;
    notifyListeners();
  }

  /// 强制停止提示弹出时把应用带到前台。
  void bringToForeground() {
    if (!isDesktopPlatform || !_nativeEnabled) return;
    _window?.restore();
    _window?.show();
    _window?.focus();
    _windowHidden = false;
    notifyListeners();
  }

  /// 真正退出应用（托盘菜单退出按钮）。
  Future<void> quitApplication() async {
    if (!isDesktopPlatform || !_nativeEnabled) return;
    if (_exiting) return;
    _exiting = true;
    await _destroyTray();
    // 先销毁独立的菜单/悬浮窗子引擎；否则主窗口销毁后它们仍会留在屏幕上，
    // 直到进程退出才消失。退出过程中不修改悬浮窗的用户设置。
    try {
      await TrayMenuWindowService.instance
          .shutdown()
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('Tray menu shutdown failed: $e');
    }
    try {
      await FocusFloatingWindowService.instance
          .shutdownNativeWindow()
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('Floating window shutdown failed: $e');
    }
    final window = _window;
    if (window != null) {
      final listenerId = _windowListenerId;
      if (listenerId != null) {
        window.removeListener(listenerId);
        _windowListenerId = null;
      }
      // 若关闭流程因残留子窗口而未能及时结束进程，作为最后兜底强制退出。
      final forceExitTimer = Timer(
        const Duration(milliseconds: 500),
        () => exit(0),
      );
      final closed = window.close();
      if (!closed) {
        forceExitTimer.cancel();
        exit(0);
      }
    } else {
      exit(0);
    }
  }
}
