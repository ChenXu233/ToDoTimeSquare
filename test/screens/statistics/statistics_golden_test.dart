import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_time_square/screens/statistics/statistics.dart';
import 'stats_test_harness.dart';

/// 跨平台（Windows/Linux）Skia 文字抗锯齿与模糊存在极少量像素差异；
/// 允许不超过 2% 像素差异，同时仍能拦截布局/语义级别的视觉回归。
class _TolerantGoldenFileComparator extends LocalFileComparator {
  _TolerantGoldenFileComparator(super.testFile, {this.tolerance = 0.02});

  final double tolerance;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= tolerance) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}

void main() {
  setUpAll(() {
    final current = goldenFileComparator;
    if (current is LocalFileComparator) {
      goldenFileComparator = _TolerantGoldenFileComparator(
        Uri.parse('${current.basedir}statistics_golden_test.dart'),
      );
    }
  });

  final sizes = <String, Size>{
    'phone_390x844': const Size(390, 844),
    'tablet_800x900': const Size(800, 900),
    'desktop_1280x900': const Size(1280, 900),
  };

  for (final entry in sizes.entries) {
    testWidgets('statistics screen golden ${entry.key}', (tester) async {
      await pumpStatsScreen(tester, size: entry.value);
      await expectLater(
        find.byType(StatisticsScreen),
        matchesGoldenFile('goldens/stats_${entry.key}.png'),
      );
    });
  }
}
