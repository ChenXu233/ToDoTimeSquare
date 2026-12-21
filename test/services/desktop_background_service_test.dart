import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_time_square/services/desktop_background_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DesktopBackgroundService', () {
    test('loads default enabled and persists toggle', () async {
      SharedPreferences.setMockInitialValues({});
      final service = DesktopBackgroundService(enableNative: false);
      await service.initialize();
      expect(service.loaded, isTrue);
      expect(service.isInitialized, isTrue);
      expect(service.enabled, isTrue);

      await service.setEnabled(false);
      expect(service.enabled, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('desktop_run_in_background'), isFalse);
      service.dispose();

      final restored = DesktopBackgroundService(enableNative: false);
      await restored.initialize();
      expect(restored.enabled, isFalse);
      await restored.setEnabled(true);
      expect(restored.enabled, isTrue);
      restored.dispose();
    });

    test('builds default menu entries and accepts a dynamic state builder', () async {
      SharedPreferences.setMockInitialValues({});
      final service = DesktopBackgroundService(enableNative: false);
      await service.initialize();
      var entries = service.debugBuildMenuEntries();
      expect(entries.length, 3);
      expect(entries[0].label, 'Show Window');
      expect(entries[0].isEnabled, isTrue);
      expect(entries[1].isSeparator, isTrue);
      expect(entries[2].label, 'Quit');

      var opened = 0;
      service.setTrayMenuBuilder(() => [
        const TrayMenuEntry.info('25:00 · 专注中'),
        const TrayMenuEntry.info('任务：写周报'),
        const TrayMenuEntry.separator(),
        TrayMenuEntry.action('打开主窗口', () => opened++),
      ]);
      entries = service.debugBuildMenuEntries();
      expect(entries[0].isEnabled, isFalse);
      expect(entries[1].label, '任务：写周报');
      expect(entries[2].isSeparator, isTrue);
      entries[3].onSelected!();
      expect(opened, 1);
      service.dispose();
    });

    test('no-op native operations are safe when native is disabled', () async {
      SharedPreferences.setMockInitialValues({'desktop_run_in_background': false});
      final service = DesktopBackgroundService(enableNative: false);
      await service.initialize();
      expect(service.enabled, isFalse);
      expect(service.trayAvailable, isFalse);
      expect(service.isWindowHidden, isFalse);
      service.updateLabels(showWindow: '显示主窗口', exitApp: '退出应用', tooltip: 'Tool');
      service.showWindow();
      service.bringToForeground();
      await service.hideToTray();
      await service.quitApplication();
      expect(service.isWindowHidden, isFalse);
      service.dispose();
    });
  });
}
