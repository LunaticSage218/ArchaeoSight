// test/golden/heatmap_legend_golden_test.dart
import 'package:flutter/material.dart';
import 'package:golden_toolkit/golden_toolkit.dart';

import 'package:archaeo_sight/heatmap/heatmap_legend.dart';

void main() {
  testGoldens('HeatmapLegend looks correct (light/dark)', (tester) async {
    await loadAppFonts();

    final widget = const HeatmapLegend();

    // Light
    await tester.pumpWidgetBuilder(
      widget,
      surfaceSize: const Size(400, 200),
      wrapper: materialAppWrapper(
        theme: ThemeData.light(),
        platform: TargetPlatform.macOS,
      ),
    );
    await screenMatchesGolden(tester, 'heatmap_legend_light');

    // Dark
    await tester.pumpWidgetBuilder(
      widget,
      surfaceSize: const Size(400, 200),
      wrapper: materialAppWrapper(
        theme: ThemeData.dark(),
        platform: TargetPlatform.macOS,
      ),
    );
    await screenMatchesGolden(tester, 'heatmap_legend_dark');
  });
}
