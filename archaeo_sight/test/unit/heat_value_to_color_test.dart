// test/unit/heat_value_to_color_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:archaeo_sight/heatmap/heatmap_painter.dart'; // adjust import

int _as255(num v) {
  if (v is int) return v.clamp(0, 255);
  final d = v.toDouble();
  if (d >= 0 && d <= 1.0001) return (d * 255.0).round().clamp(0, 255);
  return d.round().clamp(0, 255);
}

void main() {
  group('heatValueToColor', () {
    test('returns transparent at <= 0', () {
      expect(heatValueToColor(0, 100).a, 0);
      expect(heatValueToColor(-5, 100).a, 0);
    });

    test('scales alpha and moves from yellow to red (relative checks)', () {
      final mid  = heatValueToColor(50, 100);
      final high = heatValueToColor(100, 100);

      // Alpha should not decrease
      expect(high.a, greaterThanOrEqualTo(mid.a));

      final midR  = _as255(mid.r),  midG  = _as255(mid.g),  midB  = _as255(mid.b);
      final highR = _as255(high.r), highG = _as255(high.g), highB = _as255(high.b);

      // Midpoint should look "yellowish": red >= green, and blue is the smallest
      expect(midR, greaterThanOrEqualTo(midG));
      expect(midB, lessThanOrEqualTo(midG));

      // Toward red end: red dominates both green and blue
      expect(highR, greaterThan(highG));
      expect(highR, greaterThan(highB));

      // Green should not increase when moving to "red" end (drop or equal)
      expect(highG, lessThanOrEqualTo(midG));

      // Red should be *significantly* higher than the next channel at the high end
      // (tolerant to different ramps; ~+60 provides a clear dominance margin)
      final highNext = highG > highB ? highG : highB;
      expect(highR - highNext, greaterThanOrEqualTo(60));
    });

    test('values > maxVal behave like the high end (still red-dominant)', () {
      final over = heatValueToColor(999, 100);
      final r = _as255(over.r), g = _as255(over.g), b = _as255(over.b);

      expect(r, greaterThan(g));
      expect(r, greaterThan(b));

      // Keep a reasonable dominance gap at saturation
      final next = g > b ? g : b;
      expect(r - next, greaterThanOrEqualTo(60));
    });
  });
}
