import 'package:flutter/foundation.dart';

/// All tunable knobs for heatmap generation and rendering.
/// You can expose these as sliders later if you want.
@immutable
class HeatmapConfig {
  /// Grid resolution (GRID_SIZE x GRID_SIZE cells).
  /// Each cell will later be painted as (mapSize / GRID_SIZE) pixels wide.
  final int gridSize;

  /// Highest allowed probability value. Usually 100.0.
  final double maxValue;

  /// Radius (in grid cells, not pixels) around each seed point that gets "full value"
  /// stamped in before propagation.
  final double stampRadius;

  /// Per-step decay factor during propagation.
  /// e.g. 0.8 means neighbor gets 80% of the parent's value.
  final double neighborFalloff;

  /// Minimum propagated value that we care about.
  /// If the decayed value would drop below this, we stop spreading.
  /// IMPORTANT: This is on the same 0..maxValue scale.
  final double minPropagationCutoff;

  /// Whether we consider diagonals as neighbors when propagating.
  final bool includeDiagonals;

  const HeatmapConfig({
    this.gridSize = 10000,
    this.maxValue = 100.0,
    this.stampRadius = 8.0,
    this.neighborFalloff = 0.75,
    this.minPropagationCutoff = 0.05,
    this.includeDiagonals = true,
  });

  HeatmapConfig copyWith({
    int? gridSize,
    double? maxValue,
    double? stampRadius,
    double? neighborFalloff,
    double? minPropagationCutoff,
    bool? includeDiagonals,
  }) {
    return HeatmapConfig(
      gridSize: gridSize ?? this.gridSize,
      maxValue: maxValue ?? this.maxValue,
      stampRadius: stampRadius ?? this.stampRadius,
      neighborFalloff: neighborFalloff ?? this.neighborFalloff,
      minPropagationCutoff:
          minPropagationCutoff ?? this.minPropagationCutoff,
      includeDiagonals: includeDiagonals ?? this.includeDiagonals,
    );
  }
}
