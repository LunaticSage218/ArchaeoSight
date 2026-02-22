// lib/pages/site_map_viewer.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:async';


import '../heatmap/heatmap_config.dart';
import '../heatmap/heatmap_generator.dart';
import '../heatmap/heatmap_painter.dart';

/// Minimal shape for a project. Swap to your real Project model as needed.
class ProjectRef {
  final String id;
  final String name;
  /// Optional slug/shortcode to name files predictably. Falls back to [name].
  final String? slug;
  const ProjectRef({required this.id, required this.name, this.slug});

  String get imageBasename {
    final base = (slug?.trim().isNotEmpty == true) ? slug!.trim() : name.trim();
    // Keep it filesystem-friendly.
    return base.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_\-]+'), '_');
  }
}

/// A page that lets you select a project and view its site map image in 2D,
/// with generated heatmap overlay based on that project's sample points.
class SiteMapViewerPage extends StatefulWidget {
  final List<ProjectRef> projects;
  final ProjectRef? initialProject;

  const SiteMapViewerPage({
    super.key,
    required this.projects,
    this.initialProject,
  });

  @override
  State<SiteMapViewerPage> createState() => _SiteMapViewerPageState();
}

class _SiteMapViewerPageState extends State<SiteMapViewerPage> {
  late ProjectRef _selected;
  Future<_ResolvedImage>? _imageFuture;
  final TransformationController _tc = TransformationController();
  double _rotationTurns = 0.0; // 0, 0.25, 0.5, 0.75
  static const _candidateExts = ['png', 'jpg', 'jpeg'];

  @override
  void initState() {
    super.initState();
    _selected = widget.initialProject ?? widget.projects.first;
    _imageFuture = _resolveImage(_selected);
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  void _onProjectChanged(ProjectRef p) {
    setState(() {
      _selected = p;
      _rotationTurns = 0.0;
      _tc.value = Matrix4.identity();
      _imageFuture = _resolveImage(_selected);
    });
  }

  void _resetView() {
    setState(() {
      _tc.value = Matrix4.identity();
      _rotationTurns = 0.0;
    });
  }

  void _fitToScreen() {
    // Fit is effectively identity because InteractiveViewer sizes image to its box.
    _resetView();
  }

  void _rotateQuarter() {
    setState(() {
      _rotationTurns = (_rotationTurns + 0.25) % 1.0;
    });
  }

  Future<_ResolvedImage> _resolveImage(ProjectRef p) async {
    final base = p.imageBasename;
    // 1) Check app-documents location
    final docs = await getApplicationDocumentsDirectory();
    final fileCandidates = <File>[];
    for (final ext in _candidateExts) {
      fileCandidates.add(File(
        '${docs.path}/projects/${p.id}/sitemaps/$base.$ext',
      ));
    }
    for (final f in fileCandidates) {
      if (await f.exists()) {
        return _ResolvedImage.file(f);
      }
    }

    // 2) Check bundled assets (declare them in pubspec)
    for (final ext in _candidateExts) {
      final assetPath = 'assets/sitemaps/$base.$ext';
      final exists = await _assetExists(assetPath);
      if (exists) return _ResolvedImage.asset(assetPath);
    }

    // 3) Not found: return a descriptive error state
    return _ResolvedImage.missing(
      triedFiles: fileCandidates.map((f) => f.path).toList(),
      triedAssets: _candidateExts
          .map((e) => 'assets/sitemaps/$base.$e')
          .toList(),
    );
  }

  /// Best-effort check that an asset is declared. Flutter doesn’t expose a direct
  /// asset-exists API; this attempts a load and traps errors without crashing UI.
  Future<bool> _assetExists(String assetPath) async {
    try {
      await DefaultAssetBundle.of(context).load(assetPath);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Site Map Viewer'),
        actions: [
          IconButton(
            tooltip: 'Reset view',
            onPressed: _resetView,
            icon: const Icon(Icons.restore),
          ),
          IconButton(
            tooltip: 'Fit to screen',
            onPressed: _fitToScreen,
            icon: const Icon(Icons.fit_screen),
          ),
          IconButton(
            tooltip: 'Rotate 90°',
            onPressed: _rotateQuarter,
            icon: const Icon(Icons.rotate_90_degrees_ccw),
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: _ProjectPicker(
              projects: widget.projects,
              selected: _selected,
              onChanged: _onProjectChanged,
            ),
          ),
        ),
      ),
      body: FutureBuilder<_ResolvedImage>(
        future: _imageFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return _ErrorPane(
              title: 'Failed to load site map',
              details: snap.error.toString(),
            );
          }

          final resolved = snap.data!;
          if (resolved.kind == _ImageKind.missing) {
            return _MissingPane(
              project: _selected,
              triedFiles: resolved.triedFiles,
              triedAssets: resolved.triedAssets,
            );
          }

          // We need the intrinsic size of the image so the heatmap overlay can scale.
          final ImageProvider provider = (resolved.kind == _ImageKind.file)
              ? FileImage(resolved.file!)
              : AssetImage(resolved.assetPath!) as ImageProvider;

          return FutureBuilder<Size>(
            future: _imageSizeFromProvider(provider),
            builder: (context, sizeSnap) {
              if (sizeSnap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final imgSize = sizeSnap.data ?? const Size(0, 0);
              if (imgSize.width == 0 || imgSize.height == 0) {
                return const Center(
                  child: Text('Could not read image size.'),
                );
              }

              // 1. Load sample points for this project
              //    (Replace this with real storage / CSV / database lookup.)
              final samplePoints = _loadSamplePointsForProject(_selected);

              // 2. Generate the heat grid from those points.
              final cfg = HeatmapConfig(
                gridSize: 100,
                maxValue: 100.0,
                stampRadius: 3.5,
                neighborFalloff: 0.8,
                minPropagationCutoff: 0.10,
                includeDiagonals: true,
              );
              final heatResult = generateHeatmap(
                samples: samplePoints,
                config: cfg,
              );

              // 3. Build the base site map image widget with fixed width/height
              final imgWidget = (resolved.kind == _ImageKind.file)
                  ? Image.file(
                      resolved.file!,
                      filterQuality: FilterQuality.medium,
                      width: imgSize.width,
                      height: imgSize.height,
                      fit: BoxFit.fill,
                    )
                  : Image.asset(
                      resolved.assetPath!,
                      filterQuality: FilterQuality.medium,
                      width: imgSize.width,
                      height: imgSize.height,
                      fit: BoxFit.fill,
                    );

              // 4. The heatmap overlay (CustomPaint) sized to match the image.
              // We assume square-ish interpretation of the grid. We'll stretch
              // it to the actual image size so cells become rectangles if needed.
              final heatOverlay = CustomPaint(
                painter: HeatmapPainter(
                  heat: heatResult.heat,
                  maxVal: cfg.maxValue,
                  debugGridLines: false,
                ),
                size: imgSize,
              );

              // 5. Stack them together with rotation and zoom/pan.
              final content = RotatedBox(
                quarterTurns: (_rotationTurns * 4).round() % 4,
                child: Center(
                  child: SizedBox(
                    width: imgSize.width,
                    height: imgSize.height,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        imgWidget,
                        IgnorePointer(child: heatOverlay),
                      ],
                    ),
                  ),
                ),
              );

              return Container(
                color: Theme.of(context).colorScheme.surface,
                child: Stack(
                  children: [
                    const _GridBackground(),
                    InteractiveViewer(
                      minScale: 0.25,
                      maxScale: 8.0,
                      boundaryMargin: const EdgeInsets.all(256),
                      transformationController: _tc,
                      child: content,
                    ),
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: _ScaleChip(controller: _tc),
                    ),
                    // You can bring back a legend here later if you want.
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// Reads the raw image's pixel dimensions from an ImageProvider.
  Future<Size> _imageSizeFromProvider(ImageProvider provider) async {
    final c = Completer<Size>();
    final stream = provider.resolve(const ImageConfiguration());
    late ImageStreamListener l;
    l = ImageStreamListener((ImageInfo info, bool _) {
      final w = info.image.width.toDouble();
      final h = info.image.height.toDouble();
      c.complete(Size(w, h));
      stream.removeListener(l);
    }, onError: (dynamic err, StackTrace? st) {
      if (!c.isCompleted) {
        c.completeError(err, st);
      }
      stream.removeListener(l);
    });
    stream.addListener(l);
    return c.future;
  }

  /// TEMP: create some fake SamplePoint data for the project.
  /// Replace this with your real point loader (from CSV pXRF/etc.).
  List<SamplePoint> _loadSamplePointsForProject(ProjectRef p) {
    // You can branch on p.id or p.slug if you want project-specific hotspots.
    // Coordinates must be 0..gridSize-1 in both x and y.
    return <SamplePoint>[
      const SamplePoint(10, 10, 50.0),
      const SamplePoint(40, 42, 80.0),
      const SamplePoint(75, 20, 30.0),
    ];
  }
}

class _ProjectPicker extends StatelessWidget {
  final List<ProjectRef> projects;
  final ProjectRef selected;
  final ValueChanged<ProjectRef> onChanged;

  const _ProjectPicker({
    required this.projects,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<ProjectRef>(
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Project',
        border: OutlineInputBorder(),
        contentPadding:
            EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      value: selected,
      items: projects
          .map(
            (p) => DropdownMenuItem<ProjectRef>(
              value: p,
              child: Text(p.name, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (p) {
        if (p != null) onChanged(p);
      },
    );
  }
}

enum _ImageKind { file, asset, missing }

class _ResolvedImage {
  final _ImageKind kind;
  final File? file;
  final String? assetPath;
  final List<String> triedFiles;
  final List<String> triedAssets;

  _ResolvedImage._(
    this.kind,
    this.file,
    this.assetPath,
    this.triedFiles,
    this.triedAssets,
  );

  factory _ResolvedImage.file(File f) =>
      _ResolvedImage._(_ImageKind.file, f, null, const [], const []);

  factory _ResolvedImage.asset(String a) =>
      _ResolvedImage._(_ImageKind.asset, null, a, const [], const []);

  factory _ResolvedImage.missing({
    required List<String> triedFiles,
    required List<String> triedAssets,
  }) =>
      _ResolvedImage._(
        _ImageKind.missing,
        null,
        null,
        triedFiles,
        triedAssets,
      );
}

class _MissingPane extends StatelessWidget {
  final ProjectRef project;
  final List<String> triedFiles;
  final List<String> triedAssets;

  const _MissingPane({
    required this.project,
    required this.triedFiles,
    required this.triedAssets,
  });

  @override
  Widget build(BuildContext context) {
    final base = project.imageBasename;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: ListView(
        children: [
          const SizedBox(height: 32),
          Icon(Icons.image_not_supported,
              size: 64, color: Colors.grey[600]),
          const SizedBox(height: 16),
          Text(
            'No site map image found for “${project.name}”.',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          Text(
            'Name your image after the project (slug):\n'
            '  • $base.png  • $base.jpg  • $base.jpeg',
          ),
          const SizedBox(height: 16),
          const Text('Looked in these locations:'),
          const SizedBox(height: 8),
          const Text(
            'Local files:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          ...triedFiles.map((p) => Text('  • $p')),
          const SizedBox(height: 8),
          const Text(
            'Assets:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          ...triedAssets.map((p) => Text('  • $p')),
          const SizedBox(height: 16),
          const Text(
            'Place one of these files in the listed folder, or include it under assets and rebuild.',
          ),
        ],
      ),
    );
  }
}

class _ErrorPane extends StatelessWidget {
  final String title;
  final String details;
  const _ErrorPane({required this.title, required this.details});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline,
                size: 56, color: Colors.redAccent),
            const SizedBox(height: 12),
            Text(title,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(details, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _GridBackground extends StatelessWidget {
  const _GridBackground();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _GridPainter(
        major: 200,
        minor: 50,
        lineColor:
            Theme.of(context).dividerColor.withValues(alpha: 0.35),
        thickColor:
            Theme.of(context).dividerColor.withValues(alpha: 0.7),
      ),
      size: Size.infinite,
    );
  }
}

class _GridPainter extends CustomPainter {
  final double major;
  final double minor;
  final Color lineColor;
  final Color thickColor;
  const _GridPainter({
    required this.major,
    required this.minor,
    required this.lineColor,
    required this.thickColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final minorPaint =
        Paint()..color = lineColor..strokeWidth = 1;
    final majorPaint =
        Paint()..color = thickColor..strokeWidth = 1.5;

    for (double x = 0; x <= size.width; x += minor) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        (x % major == 0) ? majorPaint : minorPaint,
      );
    }
    for (double y = 0; y <= size.height; y += minor) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        (y % major == 0) ? majorPaint : minorPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) =>
      oldDelegate.major != major ||
      oldDelegate.minor != minor ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.thickColor != thickColor;
}

class _ScaleChip extends StatefulWidget {
  final TransformationController controller;
  const _ScaleChip({required this.controller});

  @override
  State<_ScaleChip> createState() => _ScaleChipState();
}

class _ScaleChipState extends State<_ScaleChip> {
  late final VoidCallback _listener;
  double _scale = 1.0;

  @override
  void initState() {
    super.initState();
    _listener = () {
      final m = widget.controller.value;
      // Extract uniform scale from matrix (assumes no skew).
      setState(() => _scale = m.getMaxScaleOnAxis());
    };
    widget.controller.addListener(_listener);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text('${_scale.toStringAsFixed(2)}x'),
      avatar: const Icon(Icons.zoom_in_map),
    );
  }
}
