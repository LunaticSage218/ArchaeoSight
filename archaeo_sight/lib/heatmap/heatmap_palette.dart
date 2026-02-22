import 'package:flutter/material.dart';

/// Colors inspired by the risk matrix (low→high)
class HeatPalette {
  // Bin 1..5 (1 = low/green, 5 = high/red)
  static const Map<int, Color> binColor = {
    1: Color(0xFF56A64B), // green
    2: Color(0xFF8BC34A), // light green
    3: Color(0xFFFFEB3B), // yellow
    4: Color(0xFFFF9800), // orange
    5: Color(0xFFF44336), // red
  };

  /// Quantize probability [0..1] into 5 bins
  static int binFor(double p) {
    if (p < 0.00) return 1;
    if (p < 0.50) return 2;
    if (p < 0.75) return 3;
    if (p < 0.90) return 4;
    return 5;
  }

  /// Center color for probability
  static Color colorFor(double p) => binColor[binFor(p)]!;
}
