import 'dart:collection';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'heatmap_config.dart';

/// A measured (or inferred) hotspot reading.
/// x,y are integer grid coords in [0, gridSize).
/// p is probability/intensity on 0..config.maxValue (ex: 0..100).
@immutable
class SamplePoint {
  final int x;
  final int y;
  final double p;
  const SamplePoint(this.x, this.y, this.p);
}

/// Generate a heat grid and a parallel "locked" mask.
///
/// Returns a tuple-ish struct so we can reuse both.
@immutable
class HeatmapResult {
  /// heat[y][x] = double value 0..maxValue
  final List<List<double>> heat;

  /// locked[y][x] = true if explicitly stamped by a sample point (or within its stampRadius)
  /// These shouldn't get overwritten by lower propagated values.
  final List<List<bool>> locked;

  const HeatmapResult({
    required this.heat,
    required this.locked,
  });
}

class _CellState {
  final int x;
  final int y;
  final double v;
  const _CellState(this.x, this.y, this.v);
}

HeatmapResult generateHeatmap({
  required List<SamplePoint> samples,
  required HeatmapConfig config,
}) {
  final int n = config.gridSize;
  final heat = List<List<double>>.generate(
    n,
    (_) => List<double>.filled(n, 0.0),
  );
  final locked = List<List<bool>>.generate(
    n,
    (_) => List<bool>.filled(n, false),
  );

  final influenceCount = List<List<int>>.generate(
    n,
    (_) => List<int>.filled(n, 0),
  );

  // 1. stamp seeds (now updates influenceCount too)
  _stampSeeds(
    heat: heat,
    locked: locked,
    influenceCount: influenceCount,
    samples: samples,
    config: config,
  );

  // 2. propagate
  _propagate(
    heat: heat,
    locked: locked,
    influenceCount: influenceCount,
    config: config,
  );

  // 3. boost overlaps / normalize
  _applyOverlapBoost(
    heat: heat,
    influenceCount: influenceCount,
    maxValue: config.maxValue,
  );


  return HeatmapResult(heat: heat, locked: locked);
}

void _stampSeeds({
  required List<List<double>> heat,
  required List<List<bool>> locked,
  required List<List<int>> influenceCount,
  required List<SamplePoint> samples,
  required HeatmapConfig config,
}) {
  final int n = config.gridSize;
  final double r = config.stampRadius;
  final double rSq = r * r;

  for (final s in samples) {
    final int sx = s.x.clamp(0, n - 1);
    final int sy = s.y.clamp(0, n - 1);
    final double p = s.p.clamp(0.0, config.maxValue);

    // 1. HARD STAMP the exact coordinate with full value
    if (p > heat[sy][sx]) {
      heat[sy][sx] = p;
    } else {
      // even if it's not higher than what's there, we still consider this a source
      // for counting / boost
      // no change to heat in that case
    }
    locked[sy][sx] = true;
    influenceCount[sy][sx] += 1;

    // 2. Then stamp a soft radius blob around it (as before)
    final int minX = math.max(0, (sx - r).floor());
    final int maxX = math.min(n - 1, (sx + r).ceil());
    final int minY = math.max(0, (sy - r).floor());
    final int maxY = math.min(n - 1, (sy + r).ceil());

    for (int y = minY; y <= maxY; y++) {
      for (int x = minX; x <= maxX; x++) {
        final dx = (x - sx).toDouble();
        final dy = (y - sy).toDouble();
        final distSq = dx * dx + dy * dy;
        if (distSq <= rSq) {
          if (p > heat[y][x]) {
            heat[y][x] = p;
          }
          locked[y][x] = true;
          influenceCount[y][x] += 1;
        }
      }
    }
  }
}


/// Propagate values outward with decay until < cutoff.
/// Uses BFS-style multi-source expansion from *all* currently nonzero cells.
/// Stronger values win (we never overwrite with lower).
void _propagate({
  required List<List<double>> heat,
  required List<List<bool>> locked,
  required List<List<int>> influenceCount,
  required HeatmapConfig config,
}) {
  final int n = config.gridSize;

  // We'll do a queue of frontier cells, just like before,
  // but each queue item tracks the strength being *added* outward.
  final q = Queue<_CellState>();

  // Instead of seenMax (max strength seen), we track a "pending to spread" floor.
  // Basically: if we're about to push a contribution smaller than we've already tried
  // for that cell, there's no point re-spreading it.
  final spreadFloor = List<List<double>>.generate(
    n,
    (_) => List<double>.filled(n, 0.0),
  );

  // seed queue with all non-zero cells from stamping
  for (int y = 0; y < n; y++) {
    for (int x = 0; x < n; x++) {
      final v = heat[y][x];
      if (v > 0.0) {
        spreadFloor[y][x] = math.max(spreadFloor[y][x], v);
        q.add(_CellState(x, y, v));
      }
    }
  }

  final dirs = config.includeDiagonals
      ? const [
          [1, 0],
          [-1, 0],
          [0, 1],
          [0, -1],
          [1, 1],
          [1, -1],
          [-1, 1],
          [-1, -1],
        ]
      : const [
          [1, 0],
          [-1, 0],
          [0, 1],
          [0, -1],
        ];

  while (q.isNotEmpty) {
    final cur = q.removeFirst();

    for (final d in dirs) {
      final nx = cur.x + d[0];
      final ny = cur.y + d[1];
      if (nx < 0 || nx >= n || ny < 0 || ny >= n) continue;

      // this is the *new incremental contribution* that leaks into neighbor
      final contrib = cur.v * config.neighborFalloff;
      if (contrib < config.minPropagationCutoff) continue;

      if (locked[ny][nx]) {
        // Treat locked cells like accumulation reservoirs too.
        heat[ny][nx] += contrib;
        influenceCount[ny][nx] += 1;

        // Can this cell continue spreading outward at this contrib strength?
        if (contrib > spreadFloor[ny][nx]) {
          spreadFloor[ny][nx] = contrib;
          q.add(_CellState(nx, ny, contrib));
        }
        continue;
      }


      // UNLOCKED CELL:
      // We ADD the contribution to whatever is there.
      heat[ny][nx] += contrib;
      influenceCount[ny][nx] += 1;

      // If this contrib is "worth spreading" (i.e., stronger than what we've already propagated from here),
      // queue it to continue outward.
      if (contrib > spreadFloor[ny][nx]) {
        spreadFloor[ny][nx] = contrib;
        q.add(_CellState(nx, ny, contrib));
      }
    }
  }
}

void _applyOverlapBoost({
  required List<List<double>> heat,
  required List<List<int>> influenceCount,
  required double maxValue,
}) {
  final int n = heat.length;

  // 1. find max before boost
  double globalMax = 0.0;
  for (int y = 0; y < n; y++) {
    for (int x = 0; x < n; x++) {
      final v = heat[y][x];
      if (v > globalMax) globalMax = v;
    }
  }
  if (globalMax <= 0.0) return;

  // 2. normalize, apply a *mild* boost, then renormalize again
  //    This keeps the overall dynamic range sane so transects stay visible.
  double boostedMax = 0.0;

  final normGrid = List.generate(
    n,
    (y) => List<double>.generate(n, (x) {
      double norm = heat[y][x] / globalMax; // 0..1
      if (norm.isNaN || norm.isInfinite || norm < 0) norm = 0.0;

      final c = influenceCount[y][x];

      if (c > 1) {
        // gentler boost: instead of 1.0 + 0.25 * log(1+c)
        // do 1 + 0.15 * log(1+c), and cap total at 1.5x
        final overlapBoost = (1.0 + 0.15 * math.log(1 + c)).clamp(1.0, 1.5);
        norm *= overlapBoost;
      }

      if (norm > boostedMax) boostedMax = norm;
      return norm;
    }),
  );

  // avoid div0
  if (boostedMax <= 0.0) boostedMax = 1.0;

  // 3. final scale to maxValue (e.g. 0..100)
  for (int y = 0; y < n; y++) {
    for (int x = 0; x < n; x++) {
      double finalNorm = normGrid[y][x] / boostedMax; // re-normalize after boost
      if (finalNorm.isNaN || finalNorm.isInfinite || finalNorm < 0) {
        finalNorm = 0.0;
      } else if (finalNorm > 1.0) {
        finalNorm = 1.0;
      }

      heat[y][x] = finalNorm * maxValue;
    }
  }
}
