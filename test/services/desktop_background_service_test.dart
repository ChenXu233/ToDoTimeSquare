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
