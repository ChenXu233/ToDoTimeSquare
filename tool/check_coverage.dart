import 'dart:io';

/// 检查 Flutter 测试覆盖率门槛（按可维护源码统计，排除生成文件）。
///
/// 用法：dart run tool/check_coverage.dart [thresholdPercent]
/// 默认阈值 50%。
void main(List<String> args) {
  final threshold = args.isEmpty ? 50.0 : double.parse(args.first);
  final lcovFile = File('coverage/lcov.info');
  if (!lcovFile.existsSync()) {
    stderr.writeln(
      'coverage/lcov.info not found. Run `flutter test --coverage` first.',
    );
    exitCode = 1;
    return;
  }

  var file = '';
  var lineFound = 0;
  var lineHit = 0;
  var excludedFound = 0;
  var excludedHit = 0;

  bool isGenerated(String path) {
    final normalized = path.split(RegExp(r'[\\/]')).join('/');
    return normalized.endsWith('.g.dart') ||
        normalized.endsWith('.freezed.dart') ||
        normalized.endsWith('.mocks.dart') ||
        normalized.contains('/i18n/i18n');
  }

  for (final rawLine in lcovFile.readAsLinesSync()) {
    final line = rawLine.trim();
    if (line.startsWith('SF:')) {
      file = line.substring(3);
    } else if (line.startsWith('LF:')) {
      final value = int.parse(line.substring(3));
      if (isGenerated(file)) {
        excludedFound += value;
      } else {
        lineFound += value;
      }
    } else if (line.startsWith('LH:')) {
      final value = int.parse(line.substring(3));
      if (isGenerated(file)) {
        excludedHit += value;
      } else {
        lineHit += value;
      }
    }
  }

  final percent = lineFound == 0 ? 0.0 : lineHit * 100.0 / lineFound;
  stdout.writeln(
    'Maintainable source coverage: $lineHit/$lineFound = '
    '${percent.toStringAsFixed(1)}% (threshold ${threshold.toStringAsFixed(1)}%)',
  );
  stdout.writeln('Excluded generated files: $excludedHit/$excludedFound lines');
  if (percent < threshold) {
    stderr.writeln(
      'Coverage ${percent.toStringAsFixed(1)}% is below the required ${threshold.toStringAsFixed(1)}%.',
    );
    exitCode = 1;
  }
}
