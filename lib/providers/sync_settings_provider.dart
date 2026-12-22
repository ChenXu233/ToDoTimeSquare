import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';

import '../models/dtos/sync_dto.dart';
import '../services/sync_service.dart';
import '../services/auth_service.dart';
import 'auth_provider.dart';
import 'habit_provider.dart';
import 'statistics_provider.dart';
import 'tag_provider.dart';
import 'todo_provider.dart';

// Web端下载数量阈值
const int _kWebDownloadThreshold = 1000;

class SyncSettingsProvider with ChangeNotifier {
  static const String _serverUrlKey = 'sync_server_url';
  static const String _autoSyncKey = 'sync_auto_sync';
  static const String _lastSyncTimestampKey = 'last_sync_timestamp';
  static const String _deviceIdKey = 'device_id';
  static const String _defaultServerUrl = String.fromEnvironment(
    'TODOTIME_API_BASE',
    defaultValue: 'http://localhost:8000',
  );

  final String defaultServerUrl = _defaultServerUrl;

  String _serverUrl = _defaultServerUrl;
  bool _autoSync = false;
  bool _isSyncing = false;
  String? _lastSyncResult;
  String? _errorMessage;
  int _lastSyncTimestamp = 0;
  int _conflictCount = 0;
  List<ConflictInfo> _conflicts = [];
  String? _deviceId;
  bool _showLargeDataWarning = false;

  // Getters
  String get serverUrl => _serverUrl;
  bool get autoSync => _autoSync;
  bool get isSyncing => _isSyncing;
  String? get lastSyncResult => _lastSyncResult;
  String? get errorMessage => _errorMessage;
  int get lastSyncTimestamp => _lastSyncTimestamp;
  int get conflictCount => _conflictCount;
  List<ConflictInfo> get conflicts => _conflicts;
  String? get deviceId => _deviceId;
  bool get showLargeDataWarning => _showLargeDataWarning;

  // 格式化后的最后同步时间
  String? get lastSyncTimeFormatted {
    if (_lastSyncTimestamp == 0) return null;
    final date = DateTime.fromMillisecondsSinceEpoch(_lastSyncTimestamp);
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  // 是否有未解决的冲突
  bool get hasConflicts => _conflictCount > 0;

  SyncSettingsProvider() {
    _loadSettings();
  }

  /// 加载保存的设置
  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_serverUrlKey);
      _serverUrl =
          (saved == null ? null : normalizeServerUrl(saved)) ??
          _defaultServerUrl;
      AuthServiceConfig.updateBaseUrl(_serverUrl);
      _autoSync = prefs.getBool(_autoSyncKey) ?? false;
      _lastSyncTimestamp = prefs.getInt(_lastSyncTimestampKey) ?? 0;
      _deviceId = prefs.getString(_deviceIdKey);
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading sync settings: $e');
    }
  }

  /// 校验并规范化服务器地址（http/https，去除末尾斜杠）；非法返回 null。
  static String? normalizeServerUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        !uri.hasAuthority ||
        uri.host.isEmpty) {
      return null;
    }
    return trimmed.replaceAll(RegExp(r'/+$'), '');
  }

  /// 更新服务器地址；只有校验通过才同时更新认证与同步共用的地址并持久化。
  Future<bool> setServerUrl(String url) async {
    final normalized = normalizeServerUrl(url);
    if (normalized == null) {
      _errorMessage = url.trim().isEmpty
          ? 'Server URL cannot be empty'
          : 'Please enter a valid URL (e.g., http://localhost:8000)';
      notifyListeners();
      return false;
    }

    _serverUrl = normalized;
    _errorMessage = null;
    AuthServiceConfig.updateBaseUrl(normalized);
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    // 连续输入时只让最后一次有效地址落盘，避免异步写回旧值。
    if (_serverUrl == normalized) {
      await prefs.setString(_serverUrlKey, normalized);
    }
    return true;
  }

  /// 设置同步中状态
  void setSyncing(bool syncing) {
    _isSyncing = syncing;
    if (!syncing) {
      _errorMessage = null;
    }
    notifyListeners();
  }

  /// 设置同步结果
  void setSyncResult(String result) {
    _lastSyncResult = result;
    _errorMessage = null;
    notifyListeners();
  }

  /// 设置同步错误
  void setSyncError(String error) {
    _errorMessage = error;
    _lastSyncResult = null;
    notifyListeners();
  }

  /// 设置最后同步时间戳
  Future<void> setLastSyncTimestamp(int timestamp) async {
    _lastSyncTimestamp = timestamp;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastSyncTimestampKey, timestamp);
    notifyListeners();
  }

  /// 获取设备ID
  Future<String> getDeviceId() async {
    if (_deviceId != null) return _deviceId!;

    final prefs = await SharedPreferences.getInstance();
    _deviceId = prefs.getString(_deviceIdKey);
    if (_deviceId == null) {
      _deviceId = DateTime.now().millisecondsSinceEpoch.toString();
      await prefs.setString(_deviceIdKey, _deviceId!);
    }
    return _deviceId!;
  }

  /// 设置冲突数量
  void setConflictCount(int count) {
    _conflictCount = count;
    notifyListeners();
  }

  /// 设置冲突列表
  void setConflicts(List<ConflictInfo> conflicts) {
    _conflicts = conflicts;
    _conflictCount = conflicts.length;
    notifyListeners();
  }

  /// 清除冲突列表
  void clearConflicts() {
    _conflicts = [];
    _conflictCount = 0;
    notifyListeners();
  }

  /// 设置大量数据警告（Web端专用）
  void setLargeDataWarning(bool show) {
    _showLargeDataWarning = show;
    notifyListeners();
  }

  /// 清除大量数据警告
  void clearLargeDataWarning() {
    _showLargeDataWarning = false;
    notifyListeners();
  }

  /// 恢复同步设置为默认
  Future<void> resetSyncSettings() async {
    _serverUrl = _defaultServerUrl;
    _autoSync = false;
    _errorMessage = null;
    _lastSyncResult = null;
    _conflicts = [];
    _conflictCount = 0;
    AuthServiceConfig.resetBaseUrl();

    // 保存默认设置
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_serverUrlKey, _defaultServerUrl);
    await prefs.setBool(_autoSyncKey, false);

    notifyListeners();
  }

  /// 设置自动同步
  Future<void> setAutoSync(bool value) async {
    _autoSync = value;

    // 保存到 SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoSyncKey, value);

    notifyListeners();
  }

  /// 清空错误消息
  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  /// 重置同步时间戳（用于全量同步）
  Future<void> resetSyncTimestamp() async {
    _lastSyncTimestamp = 0;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastSyncTimestampKey, 0);
    _lastSyncResult = '已重置，将执行全量同步';
    notifyListeners();
  }

  /// 获取完整的基础 URL
  String get baseUrl => _serverUrl;

  /// 开始同步（带进度显示）
  Future<void> startSync(BuildContext context) async {
    final syncService = context.read<SyncService>();
    final authProvider = context.read<AuthProvider>();

    if (!authProvider.isLoggedIn || authProvider.accessToken == null) {
      setSyncError('请先登录后再同步');
      return;
    }

    _isSyncing = true;
    _errorMessage = null;
    _lastSyncResult = null;
    _showLargeDataWarning = false;
    notifyListeners();

    // 预先取好刷新入口，避免 await 之后使用已销毁的 BuildContext。
    final todoProvider = context.read<TodoProvider>();
    final habitProvider = context.read<HabitProvider>();
    final tagProvider = context.read<TagProvider>();
    final statisticsProvider = context.read<StatisticsProvider>();

    try {
      final response = await syncService.sync(authProvider.accessToken!);

      if (response.success) {
        await setLastSyncTimestamp(response.serverTimestamp);
        await _refreshProvidersAfterSync(
          todoProvider: todoProvider,
          habitProvider: habitProvider,
          tagProvider: tagProvider,
          statisticsProvider: statisticsProvider,
        );

        // Web端检测大量数据警告
        if (kIsWeb && response.serverRecords.length > _kWebDownloadThreshold) {
          _showLargeDataWarning = true;
          notifyListeners();
        }

        if (response.conflicts.isEmpty) {
          setSyncResult('同步成功');
        } else {
          setConflicts(response.conflicts);
          setSyncResult('同步完成，${response.conflicts.length} 个冲突待解决');
        }
      } else {
        setSyncError(response.message ?? '同步失败');
      }
    } catch (e) {
      setSyncError(e.toString().replaceAll('SyncException: ', ''));
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// 同步直接写数据库，需要让各 Provider 的内存缓存与数据库重新对齐。
  Future<void> _refreshProvidersAfterSync({
    required TodoProvider todoProvider,
    required HabitProvider habitProvider,
    required TagProvider tagProvider,
    required StatisticsProvider statisticsProvider,
  }) async {
    final refreshers = <String, Future<void> Function()>{
      'todos': todoProvider.reload,
      'habits': habitProvider.reload,
      'tags': tagProvider.loadTags,
      'statistics': statisticsProvider.loadAllData,
    };
    for (final entry in refreshers.entries) {
      try {
        await entry.value();
      } catch (e) {
        debugPrint('同步后刷新 ${entry.key} 失败: $e');
      }
    }
  }
}
